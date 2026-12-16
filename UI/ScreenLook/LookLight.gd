@tool
extends Node2D
## A light you place by hand. Drop LookLight.tscn into a level, move it, and set
## its colour and reach. It never changes by itself.
##
## Use this instead of PointLight2D: most tiles ignore Godot's own lights. The
## ScreenLook autoload draws this one, so the glow only shows while playing; the
## editor shows where it starts (inner box) and ends (outer line).

const GROUP := &"look_lights"

@export var color := Color(1.0, 0.60, 0.22):
	set(value):
		color = value
		queue_redraw()
@export_range(0.0, 2.0, 0.05) var strength := 0.6
## How far the light reaches, measured from the edge of `size`.
@export_range(4.0, 200.0, 1.0, "suffix:art px") var reach := 48.0:
	set(value):
		reach = value
		queue_redraw()
## Zero is a round lamp. Set it to a window's or block's size to glow from that shape.
@export var size := Vector2.ZERO:
	set(value):
		size = value.max(Vector2.ZERO)
		queue_redraw()


func _enter_tree() -> void:
	add_to_group(GROUP)


func get_rect() -> Rect2:
	return Rect2(global_position - size * 0.5, size)


func _draw() -> void:
	if Engine.is_editor_hint():
		_draw_preview()


func _draw_preview() -> void:
	var lamp := Rect2(-size * 0.5, size)
	draw_rect(lamp.grow(2.0), Color(color, 0.8))
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = Color(color, 0.6)
	edge.set_border_width_all(1)
	edge.set_corner_radius_all(int(reach))
	draw_style_box(edge, lamp.grow(reach))
