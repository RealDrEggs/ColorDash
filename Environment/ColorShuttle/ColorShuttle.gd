@tool
extends StaticBody2D
class_name ColorShuttle
## ColorShuttle: a solid block that shoots between two points on a colour swap.
## Yellow player = point A, blue player = point B. It stays where it arrives.
##
## Placing it: drop ColorShuttle.tscn in a level and select it. Drag the round
## A and B handles in the 2D view (the color_shuttle_handles addon), or move the
## node itself to move both points together. The ghost shows the block at B.
##
## Motion: short wind-up shake, then it accelerates all the way and stops dead.
## Riders (standing on it or climbing its side) are carried, and jumping during
## the trip or within the player's LiftSpeedGraceTime after it adds the block's
## velocity (capped by LiftXCap / LiftYCap), so the end of the trip boosts most.
## A player squeezed between the block and something solid dies.
##
## It is a StaticBody2D on purpose: those move in the physics server at once,
## while kinematic bodies lag a frame and riders would lose the ground.

const GRID := 8.0
const YELLOW := Color("f2ab37")
const BLUE := Color("72f8ff")
## Longest move between player checks, so a fast block can't skip past them.
const MAX_STEP := 4
## Sideways nudge allowed before a squeeze counts as a death (px).
const SQUEEZE_FORGIVENESS := 4

## Block size in px. Kept on the 8 px grid.
@export var size := Vector2(32, 16):
	set(value):
		size = value.snapped(Vector2(GRID, GRID)).max(Vector2(GRID, GRID))
		_refresh_layout()
## Where B is, measured from A. Drag the B handle instead of typing this.
@export var point_b := Vector2(96, 0):
	set(value):
		point_b = value.round()
		queue_redraw()

@export_group("Motion")
## Shake before it leaves (s).
@export_range(0.0, 1.0, 0.01, "suffix:s") var windup_time: float = 0.1
## Time for a full A to B trip (s). Shorter = faster and a bigger boost.
@export_range(0.1, 3.0, 0.05, "suffix:s") var travel_time: float = 0.5

@export_group("Look")
## Any art works: it is stretched as a nine-patch and hue shifted to the tint.
## Draw it in colour; grey, black and white pixels keep their own look.
@export var texture: Texture2D:
	set(value):
		texture = value
		_refresh_layout()
## Nine-patch border of the art (px).
@export_range(0, 16) var texture_border: int = 4:
	set(value):
		texture_border = value
		_refresh_layout()
@export var yellow_tint := YELLOW:
	set(value):
		yellow_tint = value
		_refresh_tint()
@export var blue_tint := BLUE:
	set(value):
		blue_tint = value
		_refresh_tint()
@export var track_color := Color(0.0, 0.08, 0.14, 0.6):
	set(value):
		track_color = value
		queue_redraw()

var _home := Vector2.ZERO     # A, in the parent's space
var _at := 0.0                # where we are on the line: 0 = A, 1 = B
var _from := 0.0
var _to := 0.0
var _elapsed := 0.0
var _duration := 0.0          # > 0 while travelling
var _windup := 0.0
var _settle := 0.0

@onready var _collider: CollisionShape2D = $CollisionShape2D
@onready var _art: NinePatchRect = $Art
@onready var _track: Node2D = $Track


func _ready() -> void:
	_refresh_layout()
	_refresh_tint()
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint():
		return
	# Move before the player does, so they react to where the block now is.
	process_physics_priority = -100
	_home = position.round()
	position = _home
	_track.draw.connect(_draw_track)
	_track.queue_redraw()
	var system := ColorSystemRoot.instance
	if system == null or system.color_state == null:
		push_error("ColorShuttle: no ColorSystem found.")
		return
	system.color_state.color_changed.connect(_on_color_changed)
	system.color_state.initial_color_set.connect(_snap_to_color)
	_snap_to_color(system.color_state.current_color)


func is_moving() -> bool:
	return _duration > 0.0


func _target_for(color: int) -> float:
	return 1.0 if color == ColorState.PlayerColor.BLUE else 0.0


## Level start: be at the right point already, without a trip.
func _snap_to_color(color: int) -> void:
	_to = _target_for(color)
	_at = _to
	_duration = 0.0
	_windup = 0.0
	position = (_home + point_b * _at).round()
	force_update_transform()
	_track.position = _home - position
	_refresh_tint()


func _on_color_changed(_previous: int, current: int) -> void:
	_refresh_tint()
	_to = _target_for(current)
	if is_moving():
		_depart()          # turn around on the spot
	elif is_equal_approx(_at, _to):
		_windup = 0.0      # swapped back before it left
		_art.position = Vector2.ZERO
	else:
		_windup = maxf(windup_time, 0.001)


func _depart() -> void:
	_from = _at
	_elapsed = 0.0
	# Shorter trips keep the same acceleration (time grows with the root of distance).
	_duration = maxf(travel_time * sqrt(absf(_to - _from)), 0.001)


func _physics_process(delta: float) -> void:
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0:
			_depart()
	elif is_moving():
		_travel(delta)
	_shake(delta)


func _travel(delta: float) -> void:
	var before := _at
	_elapsed += delta
	var progress := clampf(_elapsed / _duration, 0.0, 1.0)
	if progress > 0.999:
		progress = 1.0
	_at = lerpf(_from, _to, 1.0 - cos(progress * PI * 0.5))
	_move_to((_home + point_b * _at).round(), point_b * (_at - before) / delta)
	if progress >= 1.0:
		_at = _to
		_duration = 0.0
		_settle = 0.1


func _move_to(goal: Vector2, velocity: Vector2) -> void:
	var player := PlayerLocator.get_player()
	if player != null:
		var bridge := player.get_ejection_bridge()
		if player.get_death().is_dead or player.movement == null or (
			bridge != null and bridge.is_color_transaction_active
		):
			player = null
	var rides := player != null and _is_rider(player)
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		while not is_equal_approx(position[axis], goal[axis]):
			var step := Vector2.ZERO
			step[axis] = clampf(goal[axis] - position[axis], -MAX_STEP, MAX_STEP)
			position += step
			force_update_transform()
			if player == null:
				continue
			if rides:
				player.movement.player_collision.carry_motion(step, self)
			_push_out(player, axis, signf(step[axis]))
			if player.get_death().is_dead:
				player = null
	_track.position = _home - position
	if rides and player != null:
		# We did the carrying; hand the player only the velocity for their jump.
		player.movement.player_platform.support_transform = global_transform
		player.movement.player_platform.remember_velocity(velocity)


func _is_rider(player: PlayerRoot) -> bool:
	var state := player.movement.movement_state
	if player.movement.player_platform.support != self:
		return false
	return (
		(state.onGround and state.Speed.y >= 0.0)
		or state.StateMachineState == player.StClimb
	)


func _player_rect(player: PlayerRoot) -> Rect2:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	return collider.global_transform * collider.shape.get_rect()


## Shove an overlapped player out ahead of the block; squeezed = dead.
func _push_out(player: PlayerRoot, axis: int, direction: float) -> void:
	var block := Rect2(global_position, size).grow(-0.05)
	var body := _player_rect(player)
	if not block.intersects(body):
		return
	var push := Vector2.ZERO
	if direction > 0.0:
		push[axis] = global_position[axis] + size[axis] - body.position[axis]
	else:
		push[axis] = global_position[axis] - body.end[axis]
	var collision := player.movement.player_collision
	collision.carry_motion(push, self)
	if player.get_death().is_dead or not block.intersects(_player_rect(player)):
		return
	for distance in range(1, SQUEEZE_FORGIVENESS + 1):
		for side: float in [1.0, -1.0]:
			var nudge := Vector2.ZERO
			nudge[1 - axis] = distance * side
			if not collision.solid_at(nudge):
				player.global_position += nudge
				return
	player.get_death().die()


func _shake(delta: float) -> void:
	_settle = maxf(0.0, _settle - delta)
	if _windup > 0.0 or _settle > 0.0:
		_art.position = Vector2(randi_range(-1, 1), randi_range(-1, 1))
	elif _art.position != Vector2.ZERO:
		_art.position = Vector2.ZERO


func _refresh_layout() -> void:
	if not is_node_ready():
		return
	var shape := RectangleShape2D.new()
	shape.size = size
	_collider.shape = shape
	_collider.position = size * 0.5
	_art.texture = texture
	_art.size = size
	_art.patch_margin_left = texture_border
	_art.patch_margin_top = texture_border
	_art.patch_margin_right = texture_border
	_art.patch_margin_bottom = texture_border
	queue_redraw()


func _refresh_tint() -> void:
	if not is_node_ready():
		return
	var tint := yellow_tint
	if not Engine.is_editor_hint() and ColorSystemRoot.instance != null:
		if ColorSystemRoot.instance.color_state.current_color == ColorState.PlayerColor.BLUE:
			tint = blue_tint
	# As a Vector4: a Color would be converted to linear and shift the hue.
	_art.set_instance_shader_parameter(&"tint_color", Vector4(tint.r, tint.g, tint.b, tint.a))
	queue_redraw()


## In-game rail between the two stops.
func _draw_track() -> void:
	_draw_rail(_track)


func _draw_rail(canvas: CanvasItem) -> void:
	var a := size * 0.5
	var b := a + point_b
	canvas.draw_line(a, b, track_color, 2.0)
	for stop: Vector2 in [a, b]:
		canvas.draw_rect(Rect2(stop - Vector2(3, 3), Vector2(6, 6)), track_color)


## Editor preview: rail, ghost at B and the letters.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	_draw_rail(self)
	draw_rect(Rect2(point_b, size), Color(blue_tint, 0.3))
	draw_rect(Rect2(point_b, size), blue_tint, false, 1.0)
	var font := ThemeDB.fallback_font
	for stop: Array in [["A", Vector2.ZERO, yellow_tint], ["B", point_b, blue_tint]]:
		var centre: Vector2 = stop[1] + size * 0.5
		draw_circle(centre, 5.0, Color(0.0, 0.08, 0.14))
		draw_circle(centre, 4.0, stop[2])
		draw_string(font, centre + Vector2(-4, 2.5), stop[0], HORIZONTAL_ALIGNMENT_CENTER, 8, 7, Color(0.0, 0.08, 0.14))
