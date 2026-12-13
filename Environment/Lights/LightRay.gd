@tool
extends Node2D
class_name LightRay
## Shared base for GravityField and KillLight: a ray of light the player reacts
## to while their body centre is inside it. The ray shines along this node's
## local DOWN; rotate the node to aim it. Shape, reach and motion live here.

const GROUP := &"light_rays"

enum Shape { TRIANGLE, RECTANGLE }

@export var shape: Shape = Shape.TRIANGLE:
	set(value):
		shape = value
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

@export_group("Motion")
## Constant spin (degrees/s). 0 = no spin.
@export var spin_speed: float = 0.0
## Sweep back and forth this many degrees each side of the placed angle.
@export var sweep_degrees: float = 0.0
## Seconds for one full sweep (there and back).
@export var sweep_period: float = 3.0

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


func set_player_inside(inside: bool) -> void:
	_player_inside = inside


## Ray colour; subclasses override.
func _tint() -> Color:
	return Color.WHITE


## Ray fill alpha this frame; subclasses override.
func _fill_alpha() -> float:
	return 0.22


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
	var points := _ray_points()
	draw_colored_polygon(points, Color(tint, _fill_alpha()))
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(tint, 0.55), 1.0)
	# Lamp housing.
	draw_rect(Rect2(-5, -4, 10, 5), Color("1b2433"))
	draw_rect(Rect2(-4, 0, 8, 2), tint)
