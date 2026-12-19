@tool
extends CanvasLayer
## Comic-book frame drawn over the whole game screen: a solid border with a
## thin line on its inner edge. Autoloaded as `ScreenFrame`, so every level
## gets it with no per-level setup.
##
## Widths are in ART pixels (the pixel-art grid), not screen pixels.
## Keep `pixel_size` equal to the camera zoom so the frame lines up with the art.
## `frame_width` is the whole frame; the line is drawn on top of its inner edge
## (frame 8, line 1 -> 7 border pixels + 1 line pixel).
##
## Tweak it by opening res://UI/ScreenFrame/ScreenFrame.tscn (it previews in
## the editor; the autoload itself only shows at runtime). From code: `ScreenFrame.visible = false` hides it.
## It is an overlay: the outer frame_width * pixel_size screen pixels of the
## game view are covered.

@export_range(1.0, 12.0, 0.5, "suffix:x") var pixel_size: float = 6.0:
	set(value):
		pixel_size = value
		_apply()
@export_range(0.0, 40.0, 1.0, "suffix:art px") var frame_width: float = 8.0:
	set(value):
		frame_width = value
		_apply()
@export_range(0.0, 8.0, 1.0, "suffix:art px") var line_width: float = 1.0:
	set(value):
		line_width = value
		_apply()
@export_range(0.0, 16.0, 1.0, "suffix:art px") var corner_radius: float = 0.0:
	set(value):
		corner_radius = value
		_apply()
@export var border_color: Color = Color.BLACK:
	set(value):
		border_color = value
		_apply()
@export var line_color: Color = Color.WHITE:
	set(value):
		line_color = value
		_apply()

# Four strips instead of one full-screen sheet: the clear middle costs nothing.
@onready var _strips: Array[ColorRect] = [$Frame, $FrameBottom, $FrameLeft, $FrameRight]


func _ready() -> void:
	# @tool is only for previewing ScreenFrame.tscn. Godot also runs @tool
	# autoloads inside the editor, where this layer would draw over the whole
	# editor UI (inspector included), so the autoloaded copy stays hidden there.
	if Engine.is_editor_hint() and get_tree().edited_scene_root != self:
		visible = false
		return
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	# The game always renders at the project's viewport size (stretch mode
	# "viewport"), so the frame is laid out in those fixed game pixels.
	var screen_size := Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height")
	)
	var edge := minf((frame_width + corner_radius + 1.0) * pixel_size, screen_size.y * 0.5)
	var middle := screen_size.y - edge * 2.0
	var areas: Array[Rect2] = [
		Rect2(0.0, 0.0, screen_size.x, edge),
		Rect2(0.0, screen_size.y - edge, screen_size.x, edge),
		Rect2(0.0, edge, edge, middle),
		Rect2(screen_size.x - edge, edge, edge, middle),
	]
	for i in _strips.size():
		_strips[i].position = areas[i].position
		_strips[i].size = areas[i].size
	var frame_material := _strips[0].material as ShaderMaterial
	frame_material.set_shader_parameter("screen_size", screen_size)
	frame_material.set_shader_parameter("pixel_size", pixel_size)
	frame_material.set_shader_parameter("frame_width", frame_width)
	frame_material.set_shader_parameter("line_width", line_width)
	frame_material.set_shader_parameter("corner_radius", corner_radius)
	frame_material.set_shader_parameter("border_color", border_color)
	frame_material.set_shader_parameter("line_color", line_color)
