extends Node2D
class_name RoomManager

signal transition_started
signal transition_finished
## Fired after a room is fully active. Room-local hazards can start here instead
## of incorrectly running from the moment their chapter is loaded.
signal room_entered(room: Node2D)

const ROOM_MANAGER_GROUP: StringName = &"room_manager"
const CAMERA_FOLLOW_GROUP: StringName = &"camera_follow"

enum TransitionVelocityMode { PRESERVE, CLEAR }

@export_group("References")

@export var player: PlayerRoot

@export_group("Starting Room")

@export var starting_spawn_id: StringName = &"default"

@export_group("Room Transition")

@export var pre_transition_freeze_time: float = 0.04

@export var post_transition_freeze_time: float = 0.02

@export var pan_time: float = 0.45

## Camera zoom for this chapter. 0 uses the zoom set in Camera.tscn.
@export_range(0.0, 12.0, 0.5, "suffix:x") var camera_zoom: float = 0.0

@export var velocity_mode: TransitionVelocityMode = TransitionVelocityMode.PRESERVE

@export_group("Debug")

@export var print_debug: bool = false

var _transitioning: bool = false

var _current_room: Node = null
var _previous_pause := false
var _transition_camera: CameraFollow
var _camera_process_mode: int
var _pan_from: Vector2
var _pan_to: Vector2
var _player_from: Vector2
var _player_to: Vector2


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for room in get_children():
		room.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(ROOM_MANAGER_GROUP)

	call_deferred("_place_player_at_start")


func transition_to_room(
	room_scene: PackedScene,
	spawn_id: StringName,
	preserve_height: bool = false,
	completion_mode: int = 0
) -> void:
	if room_scene == null:
		push_error("RoomManager: Destination room missing.")
		return
	var room := _find_loaded_room(room_scene)
	if room == null:
		push_error("RoomManager: Loaded destination room not found: " + room_scene.resource_path)
		return
	transition_to_room_node(room, spawn_id, preserve_height, completion_mode)


func transition_to_room_node(
	destination_room: Node2D,
	spawn_id: StringName,
	preserve_height: bool = false,
	completion_mode: int = 0,
	destination_marker: Node2D = null,
	entry_position: Vector2 = Vector2(INF, INF)
) -> void:
	if _transitioning or destination_room == null or player == null:
		return
	# Do not transition to the room that is
	# already active.
	if destination_room == _current_room:
		if print_debug:
			print("ROOM MANAGER -> ALREADY IN ROOM: ", destination_room.name)

		return

	var destination_bounds: CameraBounds = _find_camera_bounds(destination_room)

	if destination_bounds == null:
		push_error("RoomManager: Destination CameraBounds missing.")

		return

	var destination_spawn := destination_marker
	if destination_spawn != null and not destination_room.is_ancestor_of(destination_spawn):
		push_error("RoomManager: Destination marker belongs to another room.")
		return
	if destination_spawn == null:
		destination_spawn = _find_spawn(destination_room, spawn_id)

	if destination_spawn == null:
		push_error("RoomManager: Destination spawn not found: " + String(spawn_id))

		return

	var camera_follow: CameraFollow = (
		get_tree().get_first_node_in_group(CAMERA_FOLLOW_GROUP) as CameraFollow
	)

	if camera_follow == null:
		push_error("RoomManager: CameraFollow not found.")

		return

	var source_room := _current_room
	var doorway := destination_spawn.get_parent() as RoomGateway
	if doorway != null:
		doorway.suppress_arrival(player)
	_transitioning = true
	var saved_velocity := player.movement.movement_state.Speed
	_previous_pause = get_tree().paused
	_transition_camera = camera_follow
	_camera_process_mode = camera_follow.process_mode
	camera_follow.process_mode = Node.PROCESS_MODE_ALWAYS
	camera_follow.lock_for_room_transition()
	_pan_from = camera_follow._follow_position
	_player_from = player.global_position
	_player_to = entry_position if entry_position.is_finite() else destination_spawn.get_spawn_position()
	if (
		preserve_height
		and destination_bounds.get_global_rect().has_point(Vector2(_player_to.x, _player_from.y))
	):
		_player_to.y = _player_from.y
	# Frame the entry position, not the player's old position in the previous room.
	player.global_position = _player_to
	_pan_to = camera_follow._get_position_for_bounds(destination_bounds)
	player.global_position = _player_from
	get_tree().paused = true
	transition_started.emit()
	if pre_transition_freeze_time > 0.0:
		await get_tree().create_timer(pre_transition_freeze_time, true).timeout
	var pan := create_tween()
	pan.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pan.tween_method(_pan_progress, 0.0, 1.0, maxf(pan_time, 0.001))
	await pan.finished
	_current_room = destination_room
	player.global_position = _player_to
	player.respawn_point = destination_spawn
	room_entered.emit(destination_room)
	camera_follow.current_bounds = destination_bounds
	camera_follow._initialize_follow()
	camera_follow._room_transition_locked = true
	if post_transition_freeze_time > 0.0:
		await get_tree().create_timer(post_transition_freeze_time, true).timeout
	player.velocity = (
		saved_velocity if velocity_mode == TransitionVelocityMode.PRESERVE else Vector2.ZERO
	)
	player.movement.movement_state.Speed = player.velocity
	player.movement.player_dash.RefillDash()
	player.movement.movement_state.dashCooldownTimer = 0.0
	player.movement.player_input.consume_jump()
	player.movement.player_input.consume_dash()
	camera_follow._room_transition_locked = false
	camera_follow.process_mode = _camera_process_mode
	# Bank only after the destination and checkpoint are established and the
	# entire pan/settle succeeded. Return doors do not complete a level.
	var completes_level := completion_mode == 1
	if completion_mode == 0 and is_instance_valid(source_room):
		completes_level = destination_room.get_index() > source_room.get_index()
	if completes_level:
		var progress := get_node_or_null("/root/StrawberryProgress")
		if progress != null:
			progress.call(&"complete_level", player, source_room)
	get_tree().paused = _previous_pause
	_transitioning = false
	transition_finished.emit()


func _pan_progress(amount: float) -> void:
	var eased := amount * amount * (3.0 - 2.0 * amount)
	player.global_position = _player_from.lerp(_player_to, eased)
	_transition_camera._follow_position = _pan_from.lerp(_pan_to, eased)
	_transition_camera._apply_camera_position()


func _exit_tree() -> void:
	if _transitioning and get_tree() != null:
		get_tree().paused = _previous_pause
		if is_instance_valid(_transition_camera):
			_transition_camera.process_mode = _camera_process_mode
			_transition_camera._room_transition_locked = false


func _place_player_at_start() -> void:
	var current_room: Node = _get_starting_room()

	if current_room == null:
		push_error("RoomManager: Starting room missing.")

		return

	var spawn: Node2D = _find_spawn(current_room, starting_spawn_id)
	if spawn == null:
		spawn = _find_spawn(current_room, &"default")
	if spawn == null:
		spawn = _find_spawn(current_room, &"")

	if spawn == null:
		push_error("RoomManager: Spawn not found: " + String(starting_spawn_id))

		return

	if not is_instance_valid(player):
		player = spawn.ensure_player(get_parent())
	if player == null:
		return

	_current_room = (current_room)

	player.global_position = (spawn.get_spawn_position())

	player.respawn_point = spawn
	room_entered.emit(current_room)
	var doorway := spawn.get_parent() as RoomGateway
	if doorway != null:
		doorway.suppress_arrival(player)
	get_tree().call_group(CAMERA_FOLLOW_GROUP, "set_chapter_zoom", camera_zoom)
	get_tree().call_group(CAMERA_FOLLOW_GROUP, "snap_to_player")

	if print_debug:
		print("ROOM MANAGER -> STARTING ROOM: ", _current_room.name)

		print(
			"ROOM MANAGER -> PLAYER SPAWNED AT: ", starting_spawn_id, " | ", spawn.get_spawn_position()
		)


func get_current_room() -> Node:
	return _current_room


func _get_starting_room() -> Node:
	for child: Node in get_children():
		return child

	return null


func _find_loaded_room(room_scene: PackedScene) -> Node2D:
	var target_path: String = room_scene.resource_path

	for child: Node in get_children():
		if child.scene_file_path == target_path:
			return child as Node2D

	return null


func _find_spawn(node: Node, target_spawn_id: StringName) -> Node2D:
	if node is RespawnMarker or node is RoomSpawn:
		if target_spawn_id.is_empty() or node.get("spawn_id") == target_spawn_id:
			return node as Node2D
	for child in node.get_children():
		var found := _find_spawn(child, target_spawn_id)
		if found != null:
			return found
	return null


func _find_camera_bounds(node: Node) -> CameraBounds:
	if node is CameraBounds:
		return node as CameraBounds

	for child: Node in node.get_children():
		var found_bounds: CameraBounds = _find_camera_bounds(child)

		if found_bounds != null:
			return found_bounds

	return null


func get_active_bounds() -> CameraBounds:
	if not is_instance_valid(_current_room):
		return null
	return _find_camera_bounds(_current_room)
