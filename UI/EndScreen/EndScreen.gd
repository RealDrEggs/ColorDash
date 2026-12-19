class_name EndScreen
extends BlockMenu
## Results of a finished run, in the same style as the pause menu.
##
## When the next level is open it is the big block on top. When the run was too slow
## there is no such block, only Replay and Quit, and the big panel shows the time to beat.
## ChapterFinish creates this screen and fills it in with `open()`.

signal replay_chosen
signal next_chosen

const LAVA := preload("Art/lava.png")
const LAVA_LOCKED := preload("Art/lava_locked.png")
const DEATH := preload("Art/death.png")
const BERRY := preload("Art/berry.png")
const SKY := preload("res://UI/PauseMenu/Art/dash.png")
## An empty piece of sky in that recording.
const SKY_AT := Vector2(330, 0)

const PREVIEW := {"x": 102, "y": 8, "w": 130, "h": 72, "left": 0, "right": 0}
const DEATHS := {"x": 102, "y": 83, "w": 67, "h": 44, "left": 0, "right": 5}
const BERRIES := {"x": 166, "y": 83, "w": 66, "h": 44, "left": 5, "right": 0}
## Used when the chapter has no strawberries.
const DEATHS_WIDE := {"x": 102, "y": 83, "w": 130, "h": 44, "left": 0, "right": 0}

const FRAME_MSEC := 60
const TEXT_AT := 420
const COUNT_FROM := 450
const COUNT_MSEC := 1100
## Presses this soon after the screen changes are left over from the run.
const IGNORE_MSEC := 400

enum { REPLAY, NEXT, QUIT }

var _results := {}
var _center := 0.0
var _counted_at := -1
var _leaving := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	set_process_input(false)
	_art.draw.connect(_draw_art)
	_words.draw.connect(_draw_words)


## Expects title, format (turns seconds into text), time, best, new_best, good, worst, deaths, berries, total_berries,
## tag, locked, beat and next (the next level's name, or "" when it is not open).
func open(results: Dictionary) -> void:
	_results = results
	if results.next.is_empty():
		_blocks = [
			{"name": "REPLAY", "does": REPLAY, "x": 14, "y": 78, "w": 70, "color": 0},
			{"name": "QUIT", "does": QUIT, "x": 14, "y": 108, "w": 54, "color": 1},
		]
	else:
		_blocks = [
			{"name": results.next, "does": NEXT, "x": 14, "y": 78, "w": 86, "color": 1},
			{"name": "REPLAY", "does": REPLAY, "x": 14, "y": 108, "w": 49, "color": 0},
			{"name": "QUIT", "does": QUIT, "x": 66, "y": 108, "w": 34, "color": 1},
		]
	_selected = 0
	_leaving = ""
	_counted_at = -1
	_center = _blocks[0].x + 14
	_opened_at = Time.get_ticks_msec()
	_last_tick = _opened_at
	show()
	set_process(true)
	set_process_input(true)


func _input(event: InputEvent) -> void:
	# First, because choosing Replay takes this screen out of the tree.
	# R still restarts the run: RunControls reads that key directly.
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		if _counted_at >= 0:
			_select(_block_at(event.position))
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _counted_at < 0:
				_press()
			elif _block_at(event.position) >= 0:
				_select(_block_at(event.position))
				_press()
	elif _is_confirm(event):
		_press()
	else:
		_move(_step_from(event))


func _move(step: Vector2i) -> void:
	if step == Vector2i.ZERO or _counted_at < 0:
		return
	var below: bool = _selected > 0
	if step.y < 0 and below:
		_select(0)
	elif step.y > 0 and not below:
		_select(1)
	elif step.x != 0 and below and _blocks.size() > 2:
		_select(2 if step.x > 0 else 1)


func _select(index: int) -> void:
	if not _leaving.is_empty() or index < 0 or index == _selected:
		return
	var same_row: bool = _blocks[index].y == _blocks[_selected].y
	super(index)
	if same_row:
		_fall_speed = -110.0
	_words.queue_redraw()


func _press() -> void:
	var now := Time.get_ticks_msec()
	if not _leaving.is_empty():
		return
	if _counted_at < 0:
		if now - _opened_at > TEXT_AT + IGNORE_MSEC:
			_finish_count()
		return
	if now - _counted_at < IGNORE_MSEC:
		return
	match _blocks[_selected].does:
		REPLAY:
			replay_chosen.emit()
		NEXT:
			_leave("GO!", next_chosen.emit)
		QUIT:
			_leave("BYE!", get_tree().quit)


func _leave(word: String, then: Callable) -> void:
	_leaving = word
	_words.queue_redraw()
	await get_tree().create_timer(0.45, true, false, true).timeout
	then.call()


func _finish_count() -> void:
	_counted_at = Time.get_ticks_msec()
	_feet = _blocks[0].y - 9.0
	_fall_speed = 0.0


func _process(_delta: float) -> void:
	var delta := _move_player()
	if _counted_at < 0:
		if Time.get_ticks_msec() - _opened_at > COUNT_FROM + COUNT_MSEC:
			_finish_count()
	else:
		var goal: float = _blocks[_selected].x + 14
		_center += (goal - _center) * minf(1.0, delta * 12.0)
	_art.queue_redraw()
	_words.queue_redraw()


func _open_level() -> bool:
	return not _results.locked and _counted_at >= 0


func _draw_art() -> void:
	if _results.is_empty():
		return
	var now := Time.get_ticks_msec()
	_draw_backdrop()
	for i in _blocks.size():
		if i == _selected and _counted_at >= 0:
			_draw_solid(_blocks[i])
		else:
			_draw_outline(_blocks[i])
	if _counted_at >= 0:
		_draw_player(roundi(_center))
	if _open_level():
		var lava := Vector2(_frame(now - _counted_at, 2, 28) * FRAME_WIDTH + 1, 0)
		_draw_panel(PREVIEW, LAVA, lava, YELLOW.top, _panel_shift(0))
	else:
		_draw_panel(PREVIEW, LAVA_LOCKED, Vector2(1, 0), BLUE.line, _panel_shift(0))
	var death := _frame(now - _opened_at, 4, 21) * FRAME_WIDTH
	if _results.total_berries == 0:
		_draw_panel(DEATHS_WIDE, DEATH, Vector2(death + 1, 0), Color.WHITE, _panel_shift(1))
		return
	_draw_panel(DEATHS, DEATH, Vector2(death + 38, 0), Color.WHITE, _panel_shift(1))
	_draw_panel(BERRIES, SKY, SKY_AT, Color.WHITE, _panel_shift(2))
	var berry := Vector2(BERRIES.x + 14, BERRIES.y + 17 + roundi(sin(now / 300.0)) + _panel_shift(2))
	_art.draw_texture_rect_region(
		BERRY, Rect2(berry, Vector2(18, 16)), Rect2(floori(now / 90.0) % 12 * 18, 0, 18, 16)
	)


## Plays first to last, then rests on the last frame for a moment.
func _frame(msec: int, first: int, last: int) -> int:
	return mini(last, first + floori(float(msec) / FRAME_MSEC) % (last - first + 9))


func _draw_words() -> void:
	var now := Time.get_ticks_msec()
	if _results.is_empty() or now - _opened_at < TEXT_AT:
		return
	var counted := _counted_at >= 0
	if counted:
		_draw_title((now - _counted_at) / 220.0)
	var part := 1.0 if counted else clampf(float(now - _opened_at - COUNT_FROM) / COUNT_MSEC, 0.0, 1.0)
	var time_color: Color = BLUE.top if _results.good else YELLOW.top
	_write(
		_results.format.call(_results.time * part),
		Vector2(112, 212),
		96,
		time_color if counted else Color.WHITE
	)
	if counted:
		var best: String = "BEST " + _results.format.call(_results.best)
		if _results.new_best:
			best += " NEW!"
		_write(best, Vector2(112, 324), 48, BLUE.top if _results.new_best else Color("e8ecf6"))
		_write("WORST " + _results.worst, Vector2(112, 384), 48, Color("9fb0d6"))
	for i in _blocks.size():
		var block: Dictionary = _blocks[i]
		var chosen := i == _selected and counted
		var text: String = _leaving if chosen and not _leaving.is_empty() else block.name
		var left: float = block.x * 8 + roundf((block.w * 8 - _text_width(text, 80)) / 2.0)
		_write(text, Vector2(left, block.y * 8 + 24), 80, INK if chosen else _palette(block).line)
	_draw_panel_words()


## The title lands like a stamp, in five steps.
func _draw_title(age: float) -> void:
	var step := minf(1.0, floorf(age * 5.0) / 5.0)
	var grow := lerpf(1.7, 1.0, step)
	_words.draw_set_transform(Vector2(112, 136) * (1.0 - grow), 0.0, Vector2(grow, grow))
	_write(_results.title, Vector2(112, 72), 128, Color(Color.WHITE, lerpf(0.2, 1.0, step)))
	_words.draw_set_transform(Vector2.ZERO)


func _draw_panel_words() -> void:
	var open_now := _open_level()
	_draw_tag(
		PREVIEW, _results.tag, YELLOW.top if open_now else Color.BLACK, INK if open_now else Color.WHITE
	)
	if _results.locked:
		var middle: float = (PREVIEW.x + PREVIEW.w / 2.0) * 8.0
		var left := middle - roundf(_text_width(_results.beat, 128) / 2.0)
		_write_outlined(_results.beat, Vector2(left, 310), 128, Color.WHITE)
	_draw_tag(DEATHS, "DEATHS", Color.BLACK, Color.WHITE)
	var deaths := DEATHS_WIDE if _results.total_berries == 0 else DEATHS
	_draw_count(deaths, str(_results.deaths))
	if _results.total_berries > 0:
		_draw_tag(BERRIES, "BERRIES", Color.BLACK, Color.WHITE)
		_draw_count(BERRIES, "%d/%d" % [_results.berries, _results.total_berries])


func _draw_count(panel: Dictionary, text: String) -> void:
	var right: float = (panel.x + panel.w - panel.right) * 8.0 - 24.0
	_write_outlined(text, Vector2(right - _text_width(text, 128), 888), 128, Color.WHITE)
