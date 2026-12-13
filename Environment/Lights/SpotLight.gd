@tool
extends Node2D
class_name SpotLight
## A spot light the player reacts to while their body centre is inside its ray.
## The ray shines along this node's local DOWN; rotate the node to aim it.
##
## Modes:
## - BEAM: gravity stops affecting the player. YELLOW is drawn toward the lamp
##   (UFO beam), BLUE is pushed away from it. invert_beam swaps that.
## - KILL: standing in a light that is NOT your colour builds exposure; after
##   kill_delay seconds of exposure you die. Step out (or swap to the light's
##   colour) and exposure drains back down. Your colour = you blend in, safe.
##
## Leaving the ray always gives normal movement back immediately.

const GROUP := &"spot_lights"

enum Shape { TRIANGLE, RECTANGLE }
enum Mode { BEAM, KILL }

const YELLOW := Color("ffd54a")
const BLUE := Color("4aa8ff")
const BEAM_TINT := Color("eaf6ff")

@export var shape: Shape = Shape.TRIANGLE:
	set(value):
		shape = value
		queue_redraw()
@export var mode: Mode = Mode.BEAM:
	set(value):
		mode = value
		queue_redraw()
## How far the ray reaches (px).
@export var length: float = 120.0:
	set(value):
		length = maxf(1.0, value)
		queue_redraw()
## TRIANGLE: full opening angle of the cone (degrees).
@export_range(2.0, 170.0, 1.0) var cone_angle: float = 40.0:
	set(value):
		cone_angle = value
		queue_redraw()
## RECTANGLE: width of the ray (px).
@export var width: float = 32.0:
	set(value):
		width = maxf(1.0, value)
		queue_redraw()

@export_group("Beam")
## Speed the beam moves the player along it (px/s).
@export var beam_speed: float = 70.0
## How quickly the player's speed is steered to beam_speed (px/s per second).
@export var beam_accel: float = 500.0
## Off: yellow pulled in, blue pushed out. On: the reverse.
@export var invert_beam: bool = false

@export_group("Kill")
## The light's colour. You are safe in it while you are this colour.
@export_enum("YELLOW", "BLUE") var light_color: int = ColorState.Affiliation.RED:
	set(value):
		light_color = value
		queue_redraw()
## Seconds of exposure before death.
@export var kill_delay: float = 0.6
## How fast exposure drains once you are safe again (x real time).
@export var exposure_recovery: float = 2.0

@export_group("Motion")
## Constant spin (degrees/s). 0 = no spin.
@export var spin_speed: float = 0.0
## Sweep back and forth this many degrees each side of the placed angle.
@export var sweep_degrees: float = 0.0
## Seconds for one full sweep (there and back).
@export var sweep_period: float = 3.0

var exposure := 0.0   # seconds, KILL mode
var _base_rotation := 0.0
var _time := 0.0
var _player_inside := false


func _ready() -> void:
	add_to_group(GROUP)
	_base_rotation = rotation


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	if spin_speed != 0.0:
		_base_rotation += deg_to_rad(spin_speed) * delta
	var sweep := 0.0
	if sweep_degrees != 0.0 and sweep_period > 0.0:
		sweep = deg_to_rad(sweep_degrees) * sin(TAU * _time / sweep_period)
	rotation = _base_rotation + sweep
	queue_redraw()


## Lamp position in world space.
func origin() -> Vector2:
	return global_position


## Unit direction the ray shines in, world space.
func ray_direction() -> Vector2:
	return global_transform.basis_xform(Vector2.DOWN).normalized()


func contains_point(world_point: Vector2) -> bool:
	var p := global_transform.affine_inverse() * world_point
	if p.y < 0.0 or p.y > length:
		return false
	if shape == Shape.RECTANGLE:
		return absf(p.x) <= width * 0.5
	return absf(p.x) <= p.y * tan(deg_to_rad(cone_angle) * 0.5)


## BEAM: direction the player should be carried for their colour.
func beam_direction(world_point: Vector2, player_color: int) -> Vector2:
	var pull := player_color == ColorState.PlayerColor.RED
	if invert_beam:
		pull = not pull
	var away: Vector2
	if shape == Shape.TRIANGLE:
		away = world_point - origin()   # radial: straight at / away from the lamp
		if away.length() < 0.5:
			away = ray_direction()
		away = away.normalized()
	else:
		away = ray_direction()          # rectangle: along the ray
	return -away if pull else away


## KILL: does this light hurt a player of this colour?
func harms(player_color: int) -> bool:
	if light_color == ColorState.Affiliation.BLUE:
		return player_color != ColorState.PlayerColor.BLUE
	return player_color != ColorState.PlayerColor.RED


## KILL: advance exposure. Returns true when it should kill now.
func tick_exposure(exposed: bool, delta: float) -> bool:
	_player_inside = exposed
	if exposed:
		exposure += delta
		if exposure >= kill_delay:
			exposure = 0.0
			return true
	else:
		exposure = maxf(0.0, exposure - delta * exposure_recovery)
	return false


func exposure_ratio() -> float:
	return clampf(exposure / maxf(kill_delay, 0.001), 0.0, 1.0)


func set_player_inside(inside: bool) -> void:
	_player_inside = inside


func _tint() -> Color:
	if mode == Mode.BEAM:
		return BEAM_TINT
	return BLUE if light_color == ColorState.Affiliation.BLUE else YELLOW


func _ray_points() -> PackedVector2Array:
	if shape == Shape.RECTANGLE:
		var h := width * 0.5
		return PackedVector2Array([
			Vector2(-h, 0), Vector2(h, 0), Vector2(h, length), Vector2(-h, length)
		])
	var spread := length * tan(deg_to_rad(cone_angle) * 0.5)
	return PackedVector2Array([Vector2.ZERO, Vector2(spread, length), Vector2(-spread, length)])


func _draw() -> void:
	var tint := _tint()
	var alpha := 0.22
	if mode == Mode.KILL:
		# Flickers harder and brightens as exposure builds.
		var r := exposure_ratio()
		alpha = 0.22 + 0.45 * r * (0.6 + 0.4 * sin(_time * (10.0 + 30.0 * r)))
	elif _player_inside:
		alpha = 0.32 + 0.06 * sin(_time * 8.0)
	var points := _ray_points()
	draw_colored_polygon(points, Color(tint, alpha))
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(tint, 0.55), 1.0)
	# Lamp housing.
	draw_rect(Rect2(-5, -4, 10, 5), Color("1b2433"))
	draw_rect(Rect2(-4, 0, 8, 2), tint)
