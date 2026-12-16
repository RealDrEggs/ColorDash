class_name BlockMenu
extends CanvasLayer
## Shared look of the pause menu and the end screen.
##
## The choices are color blocks that follow the game's own rule: the chosen one is
## solid and the player stands on it, the others are only outlines. Choosing another
## one swaps the player's color, so they drop or jump through to it.
##
## `Art` draws on a 240x135 grid (8 screen pixels each). `Words` draws in screen pixels.

const PLAYER_ART := preload("res://UI/PauseMenu/Art/player.png")
const FONT := preload("res://UI/BoldPixels.ttf")
## Width of one frame in the recordings shown in the panels.
const FRAME_WIDTH := 132
const BLOCK_HEIGHT := 16
const GRAVITY := 560.0

const INK := Color("011424")
const DIM := Color(0.016, 0.024, 0.086, 0.66)
const YELLOW := {
	"top": Color("f2ab37"), "bottom": Color("cd5f2a"), "dot": Color("faf5d8"), "line": Color("c29e7a")
}
const BLUE := {
	"top": Color("72f8ff"), "bottom": Color("0098b9"), "dot": Color("d8ddfa"), "line": Color("859cb5")
}

## Each block has a name, x, y, w and color (0 yellow, 1 blue).
var _blocks: Array[Dictionary] = []
var _selected := 0
var _feet := 0.0
var _fall_speed := 0.0
var _opened_at := 0
var _last_tick := 0
var _held_axes := {}

@onready var _art: Node2D = $Art
@onready var _words: Node2D = $Words


## Moves the selection. Drops or jumps the player to the new block.
func _select(index: int) -> void:
	if index < 0 or index >= _blocks.size() or index == _selected:
		return
	_selected = index
	var rise: float = _feet - _blocks[index].y
	if rise > 0.0:
		_fall_speed = -sqrt(2.0 * GRAVITY * (rise + 6.0))
	else:
		_fall_speed = maxf(_fall_speed, 30.0)


## Real time, because a hitstop can leave the engine's own time at zero.
func _move_player() -> float:
	var now := Time.get_ticks_msec()
	var delta := minf((now - _last_tick) / 1000.0, 0.033)
	_last_tick = now
	_fall_speed += GRAVITY * delta
	_feet += _fall_speed * delta
	if _fall_speed > 0.0 and _feet >= _blocks[_selected].y:
		_feet = _blocks[_selected].y
		_fall_speed = 0.0
	return delta


func _block_at(screen_position: Vector2) -> int:
	var at := screen_position / _art.scale
	for i in _blocks.size():
		if Rect2(_blocks[i].x, _blocks[i].y, _blocks[i].w, BLOCK_HEIGHT).has_point(at):
			return i
	return -1


func _is_confirm(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey:
		return event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A


## One menu step from a key, the d-pad or the left stick.
func _step_from(event: InputEvent) -> Vector2i:
	if event is InputEventJoypadMotion:
		if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
			return Vector2i.ZERO
		if absf(event.axis_value) < 0.35:
			_held_axes[event.axis] = false
		elif absf(event.axis_value) > 0.6 and not _held_axes.get(event.axis, false):
			_held_axes[event.axis] = true
			var way := 1 if event.axis_value > 0.0 else -1
			return Vector2i(way, 0) if event.axis == JOY_AXIS_LEFT_X else Vector2i(0, way)
		return Vector2i.ZERO
	if event.is_action_pressed("DOWN"):
		return Vector2i.DOWN
	if event.is_action_pressed("UP"):
		return Vector2i.UP
	if event.is_action_pressed("LEFT"):
		return Vector2i.LEFT
	if event.is_action_pressed("RIGHT"):
		return Vector2i.RIGHT
	return Vector2i.ZERO


func _palette(block: Dictionary) -> Dictionary:
	return YELLOW if block.color == 0 else BLUE


func _draw_backdrop() -> void:
	_art.draw_rect(Rect2(0, 0, 240, 135), DIM)
	for y in range(0, 135, 3):
		for x in range(y % 2, 240, 3):
			if y / 135.0 + x / 900.0 > 0.45:
				_art.draw_rect(Rect2(x, y, 1, 1), Color(0.47, 0.59, 0.9, 0.1))


func _draw_outline(block: Dictionary) -> void:
	var line: Color = _palette(block).line
	var x: int = block.x
	var y: int = block.y
	var w: int = block.w
	var h := BLOCK_HEIGHT
	var top := x + w - 22
	var low := x + 10
	for piece in [
		Rect2(x, y + 1, 1, h - 2),
		Rect2(x + w - 1, y + 1, 1, h - 2),
		Rect2(x + 1, y, top - x, 1),
		Rect2(top, y - 1, 12, 1),
		Rect2(top + 11, y, 10, 1),
		Rect2(x + 1, y + h - 1, low - x, 1),
		Rect2(low, y + h, 9, 1),
		Rect2(low + 8, y + h - 1, w - 19, 1),
	]:
		_art.draw_rect(piece, line)


func _draw_solid(block: Dictionary) -> void:
	var colors := _palette(block)
	var x: int = block.x
	var y: int = block.y
	var w: int = block.w
	var h := BLOCK_HEIGHT
	_art.draw_rect(Rect2(x + 1, y, w - 2, h), INK)
	_art.draw_rect(Rect2(x, y + 1, w, h - 2), INK)
	_art.draw_rect(Rect2(x + w - 23, y - 2, 14, 3), INK)
	_art.draw_rect(Rect2(x + 9, y + h - 1, 11, 3), INK)
	for row in range(1, h - 1):
		var inset := 2 if row == 1 or row == h - 2 else 1
		var shade: Color = colors.top.lerp(colors.bottom, float(row) / (h - 2))
		_art.draw_rect(Rect2(x + inset, y + row, w - inset * 2, 1), shade)
	_art.draw_rect(Rect2(x + w - 22, y - 1, 12, 2), colors.top)
	_art.draw_rect(Rect2(x + 10, y + h - 2, 9, 2), colors.bottom)
	for row in range(3, h - 2, 2):
		for column in [3, 5, 7, w - 8, w - 6, w - 4]:
			_art.draw_rect(Rect2(x + column, y + row, 1, 1), Color(colors.dot, 0.28))


## Writes with `at` as the top left of a line exactly `size` pixels tall.
func _write(text: String, at: Vector2, size: int, color: Color) -> void:
	var spare := size - FONT.get_height(size)
	var baseline: Vector2 = at + Vector2(0, roundf(spare / 2.0 + FONT.get_ascent(size)))
	_words.draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Text with a thick pixel outline, for words on top of pictures.
func _write_outlined(text: String, at: Vector2, size: int, color: Color) -> void:
	for x in [-8, 0, 8]:
		for y in [-8, 0, 8]:
			if x != 0 or y != 0:
				_write(text, at + Vector2(x, y), size, INK)
	_write(text, at, size, color)


func _text_width(text: String, size: int) -> float:
	return FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _draw_player(center: int) -> void:
	var pose := 0
	if _fall_speed < -5.0:
		pose = 1
	elif _fall_speed > 5.0:
		pose = 2
	var cell: int = pose * 2 + _blocks[_selected].color
	_art.draw_texture_rect_region(
		PLAYER_ART, Rect2(center - 12, roundi(_feet) - 24, 24, 24), Rect2(cell * 24, 0, 24, 24)
	)


## How far a panel still is from its place while the screen opens.
func _panel_shift(index: int) -> int:
	var age := (Time.get_ticks_msec() - _opened_at) / 1000.0
	var arrival := clampf((age - index * 0.055) / 0.26, 0.0, 1.0)
	return roundi(pow(1.0 - arrival, 4.0) * (-140.0 if index % 2 else 140.0))


## A comic panel showing `art` from `source`. `left` and `right` are its slants.
## It is drawn one row at a time so the slanted sides stay pixel steps.
func _draw_panel(panel: Dictionary, art: Texture2D, source: Vector2, edge: Color, shift: int) -> void:
	for row: int in panel.h:
		var t: float = float(row) / (panel.h - 1)
		var left := roundi(panel.left * (1.0 - t))
		var right := roundi(panel.right * t)
		var width: int = panel.w - left - right
		var at := Vector2(panel.x + left, panel.y + row + shift)
		_art.draw_rect(Rect2(at - Vector2(1, 0), Vector2(width + 2, 1)), Color.BLACK)
		_art.draw_rect(Rect2(at, Vector2(width, 1)), edge)
		if row > 0 and row < panel.h - 1:
			_art.draw_texture_rect_region(
				art,
				Rect2(at + Vector2(1, 0), Vector2(width - 2, 1)),
				Rect2(source + Vector2(left + 1, row), Vector2(width - 2, 1))
			)


## The label in a panel's top left corner.
func _draw_tag(panel: Dictionary, text: String, back: Color, ink: Color) -> void:
	var at := Vector2(panel.x + panel.left + 1, panel.y + 1) * 8.0
	_words.draw_rect(Rect2(at, Vector2(_text_width(text, 64) + 32.0, 72)), back)
	_write(text, at + Vector2(16, 0), 64, ink)
