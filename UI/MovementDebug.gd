extends CanvasLayer
## Numpad 9 toggles a screen-space movement readout in every level.

var _label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	_label = Label.new()
	screen.add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_label.offset_left = -560.0
	_label.offset_top = 24.0
	_label.offset_right = -24.0
	_label.offset_bottom = 392.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 32)
	_label.add_theme_color_override("font_color", Color("faf5d8"))
	_label.add_theme_color_override("font_outline_color", Color("011424"))
	_label.add_theme_constant_override("outline_size", 6)
	visible = false
	set_process(false)

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_KP_9 and event.physical_keycode != KEY_KP_9:
		return
	visible = not visible
	set_process(visible)
	if visible:
		_refresh()
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	var player := PlayerLocator.get_player()
	if player == null:
		_label.text = "STATE: NO PLAYER\nH SPEED: 0\nV SPEED: 0"
		return
	var state := player.movement.movement_state
	var state_name := str(state.movement_phase).replace("_", " ")
	if player.get_death().is_dead:
		state_name = "DEAD"
	elif player.get_ejection_bridge().is_color_transaction_active:
		state_name = "COLOR EJECTION"
	elif state.StateMachineState == player.StClimb:
		state_name = "CLIMB"
	elif state.StateMachineState == player.StDash:
		state_name = "DASH"
	elif state.StateMachineState == player.StSwim:
		state_name = "SWIM"
	elif state.StateMachineState == player.StTether:
		state_name = "TETHER"
	var text := "STATE: %s\nH SPEED: %d\nV SPEED: %d" % [
		state_name, roundi(state.Speed.x), roundi(state.Speed.y)
	]
	# Coyote time left (frames at 60fps): >0 while airborne means a jump can still fire.
	text += "\n%s  COYOTE: %d" % [
		"GROUND" if state.onGround else "AIR",
		ceili(maxf(0.0, state.jumpGraceTimer) * 60.0),
	]
	var tether := player.movement.player_tether
	if state.StateMachineState == player.StTether and tether != null:
		# Speed along the circle (what the orbit is driven by) + turn rate.
		text += "\nSWING: %d px/s  %d°/s %s" % [
			roundi(tether.get_swing_speed()),
			roundi(absf(tether.get_rotation_speed_deg())),
			"CW" if tether.get_rotation_speed_deg() >= 0.0 else "CCW",
		]
		# What letting go right now would give (NORMAL / FAST / ZOOM).
		text += "\nRELEASE: %s" % tether.get_release_tier()
	var light := player.movement.player_light
	if light != null and light.field != null:
		text += "\nGRAVITY FIELD (NO GRAVITY)"
	if light != null and light.danger > 0.0:
		text += "\nKILL LIGHT: %d%%" % roundi(light.danger * 100.0)
	_label.text = text
