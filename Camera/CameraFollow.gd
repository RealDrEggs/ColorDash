extends Node2D
class_name CameraFollow
signal room_transition_finished
const CAMERA_BOUNDS_GROUP: StringName = &"camera_bounds"
const CAMERA_FOLLOW_GROUP: StringName = &"camera_follow"
@export var camera: Camera2D
@export_group("Normal Follow")
## Celeste: remaining fraction of target distance after one second. Smaller follows faster.
@export_range(0.0001, 0.99, 0.0001) var follow_retention: float = 0.01
@export var framing_offset := Vector2.ZERO
@export_group("Vertical Framing")
## Screen position measured down from the top. 0.30 is 70 percent up.
@export_range(0.1, 0.9, 0.01) var vertical_screen_fraction: float = 0.30
@export var vertical_soft_zone: float = 6.0
## World pixels below the midpoint while following. Zero restores the baseline.
@export_storage var vertical_margin: float = 12.0
## Applies symmetrically when rising and falling; name retained for saved settings.
@export_storage var upward_anticipation: float = 0.2
@export_storage var max_upward_anticipation: float = 32.0
@export_storage var vertical_wiggle_room: float = 6.0
## Seconds to soften the change between rising and falling framing.
@export_storage var vertical_turn_ease_time: float = 0.18
## Gentle extra follow as a falling character enters the lower part of the frame.
@export_storage var fall_catchup_strength: float = 1.5
@export_group("Tether")
## While swinging, frame the tether instead of the player, so the view holds still.
@export var hold_on_tether := true
@export_group("Color Block Travel")
## Upward view lead during forced ejection, in world pixels (Celeste red dash uses 48).
@export var block_travel_lookahead: float = 48.0
@export var block_camera_enter_speed: float = 12.0
@export var block_camera_release_speed: float = 4.0
@export_range(0.0001, 0.99, 0.0001) var block_follow_retention: float = 0.001
@export_group("Room Transition")
@export var room_transition_time: float = 0.6
@export_range(1.0, 6.0, 0.1) var room_transition_ease_power: float = 2.0
@export_group("Rendering")
@export var pixel_snap: bool = true
@export_group("Debug")
@export var print_debug: bool = false
var player: PlayerRoot
var current_bounds: CameraBounds
var _follow_position := Vector2.ZERO
var _block_camera_offset: float = 0.0
var _vertical_direction: float = -1.0
var _vertical_framing_blend: float = -1.0
var _initialized := false
var _room_transition_locked := false
var _room_transitioning := false
var _room_transition_start := Vector2.ZERO
var _room_transition_target := Vector2.ZERO
var _room_transition_elapsed := 0.0
var _room_transition_bounds: CameraBounds
var _destination_bounds_hold := false
var _default_zoom := Vector2.ONE


func _ready() -> void:
	# Read the completed player movement, then let Camera2D sample this position.
	process_physics_priority = 100
	add_to_group(CAMERA_FOLLOW_GROUP)

	if camera == null:
		camera = _find_camera()

	if camera == null:
		push_error("CameraFollow: Camera2D child missing.")

		return

	_default_zoom = camera.zoom
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	camera.process_physics_priority = 101
	camera.set_as_top_level(false)

	camera.position = Vector2.ZERO

	camera.position_smoothing_enabled = false

	camera.enabled = true

	camera.make_current()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

	if print_debug:
		print("CAMERA FOLLOW READY")

	call_deferred("_refresh_world_references")


func _physics_process(delta: float) -> void:
	_update_follow_targets(delta)
	_advance_follow(delta)


func _update_follow_targets(_delta: float) -> void:
	if camera == null or _room_transition_locked or _room_transitioning:
		return
	if not is_instance_valid(player):
		player = _find_player()
	if player == null:
		return
	if _destination_bounds_hold:
		if current_bounds != null and current_bounds.contains_global_point(player.global_position):
			_destination_bounds_hold = false
		else:
			return
	var bounds := _find_bounds_for_player()
	if bounds != current_bounds:
		current_bounds = bounds
		_initialized = false
	if current_bounds != null and not _initialized:
		_initialize_follow()


func _advance_follow(delta: float) -> void:
	if _room_transitioning:
		_update_room_transition(delta)
		return
	if (
		_room_transition_locked
		or _destination_bounds_hold
		or not _initialized
		or not is_instance_valid(player)
		or not is_instance_valid(current_bounds)
	):
		return
	var bridge := player.get_ejection_bridge()
	var travelling := bridge != null and bridge.is_travel_camera_active()
	var desired_offset := -maxf(0.0, block_travel_lookahead) if travelling else 0.0
	var response_speed := block_camera_enter_speed if travelling else block_camera_release_speed
	_block_camera_offset = lerpf(_block_camera_offset, desired_offset, 1.0 - exp(-maxf(0.0,response_speed)*delta))
	if absf(_block_camera_offset) < 0.01 and not travelling:
		_block_camera_offset = 0.0
	var aim := _normal_target() + Vector2(0,_block_camera_offset)
	var target := _clamp_to_bounds(aim)
	if vertical_soft_zone > 0.0:
		var response := smoothstep(0.0, vertical_soft_zone, absf(target.y - _follow_position.y))
		target.y = lerpf(_follow_position.y, target.y, response)
	var retention := block_follow_retention if travelling else follow_retention
	var weight := 1.0 - pow(clampf(retention, 0.0001, 0.99), delta)
	_follow_position = _follow_position.lerp(target, weight)
	_apply_camera_position()


func _get_position_for_bounds(bounds_node: CameraBounds) -> Vector2:
	var previous := current_bounds
	current_bounds = bounds_node
	var result := _clamp_to_bounds(_normal_target())
	current_bounds = previous
	return result


func _initialize_follow() -> void:
	if not is_instance_valid(player) or not is_instance_valid(current_bounds):
		return
	_vertical_framing_blend = _vertical_direction
	_block_camera_offset = 0.0
	_follow_position = _clamp_to_bounds(_normal_target())
	_initialized = true
	_apply_camera_position()


func lock_for_room_transition() -> void:
	_room_transition_locked = true

	_destination_bounds_hold = false

	if print_debug:
		print("CAMERA FOLLOW -> ROOM TRANSITION LOCKED")


func start_room_transition(destination_bounds: CameraBounds) -> void:
	if destination_bounds == null:
		push_error("CameraFollow: Destination CameraBounds missing.")

		return

	_room_transition_bounds = (destination_bounds)

	_room_transition_start = (_follow_position)

	_room_transition_target = (_get_position_for_bounds(destination_bounds))

	_room_transition_elapsed = 0.0

	_room_transitioning = true
	_room_transition_locked = true

	if print_debug:
		print("CAMERA TRANSITION -> ", _room_transition_start, " -> ", _room_transition_target)


func _update_room_transition(delta: float) -> void:
	var duration: float = maxf(0.001, room_transition_time)

	_room_transition_elapsed = minf(duration, _room_transition_elapsed + delta)

	var t: float = _room_transition_elapsed / duration

	t = clampf(t, 0.0, 1.0)

	var eased_t: float = _ease_room_transition(t)

	_follow_position = (_room_transition_start.lerp(_room_transition_target, eased_t))

	_apply_camera_position()

	if t < 1.0:
		return

	_finish_room_transition()


func _ease_room_transition(t: float) -> float:
	var power: float = maxf(1.0, room_transition_ease_power)

	if t < 0.5:
		return 0.5 * pow(t * 2.0, power)

	return 1.0 - 0.5 * pow((1.0 - t) * 2.0, power)


func _finish_room_transition() -> void:
	_follow_position = (_room_transition_target)

	current_bounds = (_room_transition_bounds)

	_initialized = true

	_room_transitioning = false
	_room_transition_locked = false

	_room_transition_bounds = null

	_destination_bounds_hold = true

	_apply_camera_position()

	if print_debug:
		print("CAMERA FOLLOW -> ROOM TRANSITION FINISHED")

		print("CAMERA FOLLOW -> DESTINATION BOUNDS HELD")

	room_transition_finished.emit()


func _clamp_to_bounds(target: Vector2) -> Vector2:
	if current_bounds == null:
		return target

	var bounds: Rect2 = current_bounds.get_global_rect()

	var view_size: Vector2 = _get_world_view_size()

	var half_view: Vector2 = view_size * 0.5

	var result: Vector2 = target

	if bounds.size.x <= view_size.x:
		result.x = (bounds.position.x + bounds.size.x * 0.5)

	else:
		result.x = clampf(target.x, bounds.position.x + half_view.x, bounds.end.x - half_view.x)

	if bounds.size.y <= view_size.y:
		result.y = (bounds.position.y + bounds.size.y * 0.5)

	else:
		result.y = clampf(target.y, bounds.position.y + half_view.y, bounds.end.y - half_view.y)

	return result


func _get_world_view_size() -> Vector2:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size

	var safe_zoom: Vector2 = Vector2(maxf(0.001, camera.zoom.x), maxf(0.001, camera.zoom.y))

	return Vector2(viewport_size.x / safe_zoom.x, viewport_size.y / safe_zoom.y)


func _apply_camera_position() -> void:
	if pixel_snap:
		global_position = CameraPixelGrid.snap_position(_follow_position, camera.zoom)

	else:
		global_position = (_follow_position)
	# Update the rendered viewport immediately, including before a startup pause.
	if is_instance_valid(camera):
		camera.force_update_scroll()


func _refresh_world_references() -> void:
	player = _find_player()

	if player == null:
		if print_debug:
			print("CAMERA FOLLOW: PlayerRoot not found.")

		return

	current_bounds = (_find_bounds_for_player())

	if current_bounds == null:
		if print_debug:
			print("CAMERA FOLLOW: CameraBounds not found.")

		return

	_initialize_follow()


func _find_camera() -> Camera2D:
	for child: Node in get_children():
		if child is Camera2D:
			return child as Camera2D

	return null


func _find_player() -> PlayerRoot:
	return PlayerLocator.get_player()


## A chapter can ask for its own zoom. 0 goes back to the one in Camera.tscn.
func set_chapter_zoom(zoom: float) -> void:
	camera.zoom = Vector2(zoom, zoom) if zoom > 0.0 else _default_zoom


func snap_to_player() -> void:
	_room_transition_locked = false
	_room_transitioning = false
	_destination_bounds_hold = false
	_room_transition_bounds = null
	_initialized = false
	_refresh_world_references()


func _find_bounds_for_player() -> CameraBounds:
	if player == null:
		return null
	# The chapter manager owns the active room. Nearby/overlapping bounds must
	# not select a different room before its transition has completed.
	for manager in get_tree().get_nodes_in_group("room_manager"):
		if manager is RoomManager and manager.player == player:
			var active: CameraBounds = manager.get_active_bounds()
			if is_instance_valid(active):
				return active

	if (
		current_bounds != null
		and is_instance_valid(current_bounds)
		and current_bounds.contains_global_point(player.global_position)
	):
		return current_bounds

	var nodes: Array[Node] = get_tree().get_nodes_in_group(CAMERA_BOUNDS_GROUP)

	var only_bounds: CameraBounds = null
	var bounds_count: int = 0

	for node: Node in nodes:
		if not node is CameraBounds:
			continue

		var bounds: CameraBounds = node as CameraBounds

		bounds_count += 1
		only_bounds = bounds

		if bounds.contains_global_point(player.global_position):
			return bounds

	if bounds_count == 1:
		return only_bounds

	return null


func _on_viewport_size_changed() -> void:
	if not _room_transition_locked and not _room_transitioning:
		_initialized = false


func _vertical_subject_y() -> float:
	if vertical_screen_fraction == 0.5 and vertical_soft_zone == 0.0 and vertical_margin == 0.0:
		return player.global_position.y
	var visual := player.player_visual as Sprite2D
	if visual != null and visual.texture != null:
		var bounds: Rect2 = visual.global_transform * visual.get_rect()
		return bounds.position.y
	return player.global_position.y

func _normal_target() -> Vector2:
	var target := player.global_position + framing_offset
	if player.player_visual != null:
		target.x += player.player_visual.exact_offset.x   # y already follows the art
	target.y = _vertical_subject_y() + framing_offset.y + (0.5 - vertical_screen_fraction) * _get_world_view_size().y - vertical_margin
	if hold_on_tether and player.movement != null and player.movement.player_tether != null:
		# The swing is centred on the anchor, so let the anchor stand in for the player.
		target += player.movement.player_tether.get_anchor_offset()
	return target
