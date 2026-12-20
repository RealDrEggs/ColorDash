@tool
extends Control
## A comic panel box whose slanted sides step one art pixel at a time, like the
## panels of the pause menu.
##
## Move and resize it like any Control. It draws on the art-pixel grid (one art
## pixel is `pixel_size` screen pixels), so it lines up with the screen frame.
##
## The steps follow the box's row inside its parent, not the box itself. Boxes with
## the same `lean` under one parent therefore have matching steps, and one can sit
## exactly against the slanted side of another.

@export_range(1.0, 12.0, 0.5, "suffix:x") var pixel_size: float = 6.0
## Rows for each one-pixel step of the slanted sides. Smaller leans more, 0 is
## upright and a negative number leans the other way.
@export_range(-16, 16, 1, "suffix:rows") var lean: int = 4
@export var lean_left: bool = true
@export var lean_right: bool = true
@export_range(0, 4, 1, "suffix:art px") var outline_width: int = 1
@export_range(0, 4, 1, "suffix:art px") var edge_width: int = 1
@export var outline_color: Color = Color.BLACK
@export var edge_color: Color = Color.WHITE
@export var fill_color: Color = Color("011424")


func _process(_delta: float) -> void:
	# Cheap to draw, and it keeps Inspector changes visible straight away.
	queue_redraw()


## Drawn one row at a time so the slanted sides stay pixel steps.
func _draw() -> void:
	var corner := (global_position / pixel_size).round() * pixel_size
	draw_set_transform(corner - global_position)
	var columns := maxi(1, roundi(size.x / pixel_size))
	var rows := maxi(1, roundi(size.y / pixel_size))
	var top := roundi(position.y / pixel_size)
	var widest := maxi(_push(top, 0, rows), _push(top, rows - 1, rows))
	for row in range(-outline_width, rows + outline_width):
		var push := _push(top, row, rows)
		var left := push if lean_left else 0
		var right := columns - (widest - push if lean_right else 0)
		if row < 0 or row >= rows:
			_draw_run(row, left - outline_width, right + outline_width, outline_color)
			continue
		_draw_run(row, left - outline_width, left, outline_color)
		_draw_run(row, right, right + outline_width, outline_color)
		if row < edge_width or row >= rows - edge_width:
			_draw_run(row, left, right, edge_color)
		else:
			_draw_run(row, left, left + edge_width, edge_color)
			_draw_run(row, left + edge_width, right - edge_width, fill_color)
			_draw_run(row, right - edge_width, right, edge_color)


## How many art pixels this row is pushed to the right by the lean.
func _push(top: int, row: int, rows: int) -> int:
	if lean == 0:
		return 0
	var step := float(absi(lean))
	# Half a step of head start: a box at the top of its parent gets a half step at
	# both ends instead of a full step at one.
	var here := floori((top + row) / step + 0.5)
	if lean > 0:
		return floori((top + rows - 1) / step + 0.5) - here
	return here - floori(top / step + 0.5)


func _draw_run(row: int, from: int, to: int, color: Color) -> void:
	if to > from:
		draw_rect(Rect2(Vector2(from, row) * pixel_size, Vector2(to - from, 1) * pixel_size), color)
