extends BlockMenu
## Pause and options screen. Escape (or Options / Menu on a controller) opens and
## closes it. RunControls adds it to the game, so every level has it.
##
## The button bindings are comic panels that replay each move. Their icons are read
## from the Input Map.
##
## `Icons` draws on a 320x180 grid.

const MOVES := [
	{"name": "MOVE", "x": 102, "y": 8, "w": 63, "h": 37, "left": 0, "right": 4},
	{"name": "JUMP", "x": 163, "y": 8, "w": 69, "h": 37, "left": 4, "right": 0},
	{"name": "SWAP", "x": 102, "y": 48, "w": 130, "h": 38, "left": 0, "right": 0},
	{"name": "DASH", "x": 102, "y": 89, "w": 69, "h": 38, "left": 0, "right": 4},
	{"name": "GRAB", "x": 169, "y": 89, "w": 63, "h": 38, "left": 4, "right": 0},
]
## Where each recording is cropped, the frame shown at rest and the last frame played.
## `pan` moves the crop up and back down to follow a jump.
const CLIPS := [
	{"art": preload("Art/move.png"), "x": 22, "y": 28, "pan": 0, "rest": 12, "last": 23},
	{"art": preload("Art/jump.png"), "x": 30, "y": 24, "pan": 11, "rest": 6, "last": 17},
	{"art": preload("Art/swap.png"), "x": 1, "y": 20, "pan": 0, "rest": 4, "last": 35},
	{"art": preload("Art/dash.png"), "x": 28, "y": 27, "pan": 0, "rest": 10, "last": 17},
	{"art": preload("Art/grab.png"), "x": 30, "y": 17, "pan": 0, "rest": 8, "last": 11},
]
const PS_BUTTONS := preload("Art/ps_buttons.png")
const KEY_ICONS := preload("res://UI/Tutorial/KenneyPixel16/tilemap_packed.png")

const FRAME_TIME := 0.042
const PANEL_TIME := 1.5
const BLOCK_X := 14

enum { RESUME, RESTART, QUIT }

var _quit_armed := false
var _device := "KEYBOARD"
var _playing := 0
var _playing_since := 0

@onready var _icons: Node2D = $Icons


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_blocks = [
		{"name": "RESUME", "x": BLOCK_X, "y": 41, "w": 70, "color": 0},
		{"name": "RESTART", "x": BLOCK_X, "y": 72, "w": 76, "color": 1},
		{"name": "QUIT", "x": BLOCK_X, "y": 103, "w": 56, "color": 0},
	]
	hide()
	set_process(false)
	_art.draw.connect(_draw_art)
	_icons.draw.connect(_draw_icons)
	_words.draw.connect(_draw_words)


func open() -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	# A paused tree means a room change, the start prompt or the results are showing.
	if visible or tree.paused or scene == null or scene.is_in_group("main_menu"):
		return
	tree.paused = true
	_opened_at = Time.get_ticks_msec()
	_last_tick = _opened_at
	_selected = RESUME
	_quit_armed = false
	_feet = _blocks[RESUME].y - 30.0
	_fall_speed = 0.0
	_play_panel(0)
	show()
	set_process(true)
	_redraw()


func close() -> void:
	if not visible:
		return
	hide()
	set_process(false)
	# The button that closed the menu must not also make the player jump or dash.
	var player := PlayerLocator.get_player()
	if is_instance_valid(player):
		player.movement.player_input.consume_jump()
		player.movement.player_input.consume_dash()
	get_tree().call_group("chapter_finish", "skip_time", Time.get_ticks_msec() - _opened_at)
	get_tree().paused = false


func _input(event: InputEvent) -> void:
	_read_device(event)
	if _is_menu_button(event):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if event is InputEventMouseMotion:
		_point_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _point_at(event.position):
			_confirm()
	elif _is_confirm(event):
		_confirm()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		close()
	else:
		var step := _step_from(event).y
		if step != 0:
			_select(_selected + step)
		elif event.is_action_pressed("DASH"):
			_play_panel(3)
		elif event.is_action_pressed("SWAP"):
			_play_panel(2)
		elif event.is_action_pressed("GRAB"):
			_play_panel(4)
		elif event.is_action_pressed("LEFT") or event.is_action_pressed("RIGHT"):
			_play_panel(0)
	# R still restarts the run: RunControls reads that key directly.
	get_viewport().set_input_as_handled()


func _is_menu_button(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventKey:
		return event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START


func _read_device(event: InputEvent) -> void:
	var previous := _device
	if event is InputEventKey or event is InputEventMouseButton:
		_device = "KEYBOARD"
	elif (
		event is InputEventJoypadButton
		or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	):
		_device = "XBOX"
		var pad := Input.get_joy_name(event.device).to_lower()
		for word in ["sony", "dual", "playstation", "ps3", "ps4", "ps5"]:
			if word in pad:
				_device = "PS"
	if _device != previous:
		_icons.queue_redraw()


## Selects the block or plays the panel under the mouse. True when it is a block.
func _point_at(screen_position: Vector2) -> bool:
	var at := screen_position / _art.scale
	var block := _block_at(screen_position)
	if block >= 0:
		_select(block)
		return true
	for i in MOVES.size():
		var move: Dictionary = MOVES[i]
		if i != _playing and Rect2(move.x, move.y, move.w, move.h).has_point(at):
			_play_panel(i)
			break
	return false


func _select(index: int) -> void:
	var previous := _selected
	super(index)
	if _selected == previous:
		return
	_quit_armed = false
	_redraw()


func _confirm() -> void:
	match _selected:
		RESUME:
			close()
		RESTART:
			close()
			RunControls.restart_run()
		QUIT:
			if _quit_armed:
				get_tree().quit()
			_quit_armed = true
			_words.queue_redraw()


func _play_panel(index: int) -> void:
	_playing = index
	_playing_since = Time.get_ticks_msec()
	_words.queue_redraw()


func _process(_delta: float) -> void:
	_move_player()
	var now := Time.get_ticks_msec()
	if now - _playing_since > PANEL_TIME * 1000.0:
		_play_panel((_playing + 1) % MOVES.size())
	var settled := now - _opened_at > 420
	_icons.visible = settled
	_words.visible = settled
	_art.queue_redraw()


func _redraw() -> void:
	_art.queue_redraw()
	_icons.queue_redraw()
	_words.queue_redraw()


func _draw_art() -> void:
	_draw_backdrop()
	for i in _blocks.size():
		if i == _selected:
			_draw_solid(_blocks[i])
		else:
			_draw_outline(_blocks[i])
	_draw_player(BLOCK_X + 14)
	for i in MOVES.size():
		_draw_move(i)


func _draw_move(index: int) -> void:
	var clip: Dictionary = CLIPS[index]
	var edge := Color.WHITE
	var frame: int = clip.rest
	if index == _playing:
		edge = _palette(_blocks[_selected]).top
		var elapsed := (Time.get_ticks_msec() - _playing_since) / 1000.0
		frame = mini(clip.last, floori(elapsed / FRAME_TIME))
	var crop_y: int = clip.y - roundi(clip.pan * sin(PI * frame / 23.0))
	var source := Vector2(frame * FRAME_WIDTH + clip.x, crop_y)
	_draw_panel(MOVES[index], clip.art, source, edge, _panel_shift(index))


func _draw_words() -> void:
	_write("PAUSED", Vector2(112, 72), 128, Color.WHITE)
	for i in _blocks.size():
		var block: Dictionary = _blocks[i]
		var text: String = "SURE?" if i == QUIT and _quit_armed else block.name
		var ink: Color = INK if i == _selected else _palette(block).line
		_write(text, Vector2(256, block.y * 8 + 24), 80, ink)
	for i in MOVES.size():
		var move: Dictionary = MOVES[i]
		var playing := i == _playing
		var back: Color = _palette(_blocks[_selected]).top if playing else Color.BLACK
		_draw_tag(move, move.name, back, INK if playing else Color.WHITE)


func _draw_icons() -> void:
	for i in MOVES.size():
		var move: Dictionary = MOVES[i]
		var icons := _icons_for(move.name)
		# A small icon next to Enter sits in the empty corner of that tall key.
		var tucked := {}
		if icons.size() == 2 and icons[1].region.size.y > 16 and icons[0].region.size.x <= 16:
			tucked = icons.pop_front()
		var width := 0
		for icon in icons:
			width += int(icon.region.size.x) + 2
		var x := roundi((move.x + move.w - move.right) * 4.0 / 3.0) - width - 1
		var bottom := roundi((move.y + move.h) * 4.0 / 3.0) - 3
		if not tucked.is_empty():
			_icons.draw_texture_rect_region(
				tucked.art, Rect2(x - 1, bottom - 34, 16, 16), tucked.region
			)
		for icon in icons:
			var size: Vector2 = icon.region.size
			_icons.draw_texture_rect_region(
				icon.art, Rect2(Vector2(x, bottom - size.y), size), icon.region
			)
			x += int(size.x) + 2


func _icons_for(move: String) -> Array:
	var icons := []
	if move == "MOVE":
		if _device != "KEYBOARD":
			return [_tile(128, 96)]
		for action in ["UP", "LEFT", "DOWN", "RIGHT"]:
			icons.append_array(_action_icons(action).slice(0, 1))
		return icons
	return _action_icons(move).slice(0, 2)


func _action_icons(action: String) -> Array:
	var icons := []
	for event in InputMap.action_get_events(action):
		var icon := {}
		if _device == "KEYBOARD":
			if event is InputEventKey:
				icon = _key_icon(event)
			elif event is InputEventMouseButton:
				if event.button_index == MOUSE_BUTTON_LEFT:
					icon = _tile(144, 32)
				elif event.button_index == MOUSE_BUTTON_RIGHT:
					icon = _tile(160, 32)
		elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
			icon = _pad_icon(event)
		if not icon.is_empty():
			icons.append(icon)
	return icons


func _key_icon(event: InputEventKey) -> Dictionary:
	var key := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	match key:
		KEY_SPACE:
			return _tile(496, 96, 48)
		KEY_SHIFT:
			return _tile(272, 112, 32)
		KEY_CTRL:
			return _tile(272, 96, 32)
		KEY_ALT:
			return _tile(272, 80, 24)
		KEY_ENTER:
			return _tile(512, 32, 32, 32)
	var letter := OS.get_keycode_string(key)
	if letter.length() != 1:
		return {}
	var rows := {"QWERTYUIOP": Vector2i(272, 32), "ASDFGHJKL": Vector2i(288, 48), "ZXCVBNM": Vector2i(304, 64)}
	for letters: String in rows:
		var place := letters.find(letter)
		if place >= 0:
			return _tile(rows[letters].x + place * 16, rows[letters].y)
	return {}


func _pad_icon(event: InputEvent) -> Dictionary:
	var sony := _device == "PS"
	if event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_TRIGGER_LEFT:
			return _tile(336, 288) if sony else _tile(112, 256)
		if event.axis == JOY_AXIS_TRIGGER_RIGHT:
			return _tile(352, 288) if sony else _tile(128, 256)
		return {}
	match event.button_index:
		JOY_BUTTON_A:
			return {"art": PS_BUTTONS, "region": Rect2(0, 0, 16, 16)} if sony else _tile(64, 0)
		JOY_BUTTON_X:
			return {"art": PS_BUTTONS, "region": Rect2(16, 0, 16, 16)} if sony else _tile(96, 0)
		JOY_BUTTON_LEFT_SHOULDER:
			return _tile(304, 288) if sony else _tile(144, 256)
		JOY_BUTTON_RIGHT_SHOULDER:
			return _tile(320, 288) if sony else _tile(160, 256)
	return {}


func _tile(x: int, y: int, width := 16, height := 16) -> Dictionary:
	return {"art": KEY_ICONS, "region": Rect2(x, y, width, height)}
