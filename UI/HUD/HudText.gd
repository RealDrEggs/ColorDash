@tool
extends Control
## One line of pixel-font text. Its box always hugs the text, so just move it.

const FONT := preload("res://UI/BoldPixels.ttf")

@export var text: String = "TIME"
@export_range(8, 160, 8, "suffix:px") var font_size: int = 32
## Size of the part from the dot on, as in 01:23.456. 0 keeps the whole text one size.
@export_range(0, 160, 8, "suffix:px") var small_font_size: int = 0
@export var color: Color = Color.WHITE


func _process(_delta: float) -> void:
	var parts := _parts()
	var wanted := Vector2(
		_width(parts[0], font_size) + _width(parts[1], small_font_size), font_size
	)
	if not size.is_equal_approx(wanted):
		size = wanted
	queue_redraw()


func _draw() -> void:
	var parts := _parts()
	var spare := font_size - FONT.get_height(font_size)
	var baseline := roundf(spare / 2.0 + FONT.get_ascent(font_size))
	draw_string(
		FONT, Vector2(0, baseline), parts[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color
	)
	if not parts[1].is_empty():
		# The smaller part sits on the same baseline.
		draw_string(
			FONT,
			Vector2(_width(parts[0], font_size), baseline),
			parts[1],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			small_font_size,
			color
		)


## The text before the dot, and the smaller text from the dot on.
func _parts() -> PackedStringArray:
	var dot := text.find(".")
	if small_font_size <= 0 or dot < 0:
		return PackedStringArray([text, ""])
	return PackedStringArray([text.left(dot), text.substr(dot)])


func _width(line: String, line_size: int) -> float:
	if line.is_empty():
		return 0.0
	return FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, line_size).x
