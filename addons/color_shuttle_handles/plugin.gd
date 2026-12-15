@tool
extends EditorPlugin
## Draggable A / B handles for the selected ColorShuttle.
## Snaps to the 8 px grid; hold Shift while dragging for single pixels.

const GRAB_RADIUS := 16.0     # screen px
const GRID := 8.0

var _shuttle: ColorShuttle
var _dragging := ""
var _grab_offset := Vector2.ZERO
var _old_position := Vector2.ZERO
var _old_point_b := Vector2.ZERO


func _handles(object: Object) -> bool:
	return object is ColorShuttle


func _edit(object: Object) -> void:
	_shuttle = object as ColorShuttle
	_dragging = ""
	update_overlays()


func _make_visible(visible: bool) -> void:
	if not visible:
		_shuttle = null
		_dragging = ""
	update_overlays()


## Parent space -> 2D editor screen.
func _to_screen() -> Transform2D:
	var parent := _shuttle.get_parent() as CanvasItem
	var parent_transform := parent.get_global_transform() if parent != null else Transform2D.IDENTITY
	return _shuttle.get_viewport_transform() * parent_transform


func _handle_point(which: String) -> Vector2:
	var corner := _shuttle.position + (_shuttle.point_b if which == "B" else Vector2.ZERO)
	return corner + _shuttle.size * 0.5


func _forward_canvas_draw_over_viewport(overlay: Control) -> void:
	if not is_instance_valid(_shuttle) or not _shuttle.is_inside_tree():
		return
	var font := ThemeDB.fallback_font
	for which: String in ["A", "B"]:
		var centre := _to_screen() * _handle_point(which)
		var tint := _shuttle.blue_tint if which == "B" else _shuttle.yellow_tint
		overlay.draw_circle(centre, 14.0, Color.WHITE if _dragging == which else Color.BLACK)
		overlay.draw_circle(centre, 12.0, tint)
		overlay.draw_string(font, centre + Vector2(-12, 6), which, HORIZONTAL_ALIGNMENT_CENTER, 24, 17, Color.BLACK)


func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if not is_instance_valid(_shuttle) or not _shuttle.is_inside_tree():
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			return _start_drag(event.position)
		if _dragging != "":
			_finish_drag()
			return true
	elif event is InputEventMouseMotion and _dragging != "":
		_drag_to(event.position, event.shift_pressed)
		return true
	return false


func _start_drag(mouse: Vector2) -> bool:
	for which: String in ["B", "A"]:
		var point := _handle_point(which)
		if (_to_screen() * point).distance_to(mouse) <= GRAB_RADIUS:
			_dragging = which
			_grab_offset = point - _to_screen().affine_inverse() * mouse
			_old_position = _shuttle.position
			_old_point_b = _shuttle.point_b
			update_overlays()
			return true
	return false


func _drag_to(mouse: Vector2, free: bool) -> void:
	var corner := _to_screen().affine_inverse() * mouse + _grab_offset - _shuttle.size * 0.5
	corner = corner.round() if free else corner.snapped(Vector2(GRID, GRID))
	if _dragging == "B":
		_shuttle.point_b = corner - _shuttle.position
	else:
		# Moving A leaves B where it is in the level.
		var b := _old_position + _old_point_b
		_shuttle.position = corner
		_shuttle.point_b = b - corner
	update_overlays()


func _finish_drag() -> void:
	var which := _dragging
	_dragging = ""
	update_overlays()
	if _shuttle.position == _old_position and _shuttle.point_b == _old_point_b:
		return
	var undo := get_undo_redo()
	undo.create_action("Move ColorShuttle " + which)
	undo.add_do_property(_shuttle, &"position", _shuttle.position)
	undo.add_do_property(_shuttle, &"point_b", _shuttle.point_b)
	undo.add_undo_property(_shuttle, &"position", _old_position)
	undo.add_undo_property(_shuttle, &"point_b", _old_point_b)
	undo.commit_action()
