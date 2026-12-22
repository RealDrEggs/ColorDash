extends Node2D
## Chapter-owned finish using the authored Area2D and its collision shape.
@export var rooms_path: NodePath = NodePath("../Rooms")
@export var finish_area_path: NodePath = NodePath("Area2D")
@export var records_path := "user://chapter_records.cfg"
## Best time of each room. The HUD shows whether a room was faster or slower.
@export var room_records_path := "user://room_records.cfg"
## The fastest try at each room, drawn in the room as a dotted best line.
@export var room_ghosts_path := "user://room_ghosts"
@export_file("*.tscn") var replay_scene_path := ""
@export_file("*.tscn") var alternate_scene_path := ""
@export var alternate_button_text := ""
@export var worst_score_text := "5 HOURS (PATRICK)"
## Best time needed to open the alternate scene (minutes). 0 = always open.
## Beating it once keeps it open, because the saved best time counts.
@export_range(0.0, 120.0, 0.5, "suffix:min") var alternate_time_limit := 0.0
var total_deaths := 0
var strawberries_collected := 0
var total_strawberries := 0
var current_time := 0.0
var best_time := -1.0
var finished := false
## True once practice flags were used in this run (see PracticeRun). Such a run can
## respawn anywhere, so the chapter's best time is not saved. A restart (hold R)
## clears it.
var practice_used := false
## True while practice flags are up. Room times and best lines are not saved then,
## and the room's best line makes way for the practice line. Removing the flags
## (F4) ends it, and rooms count again from the next room on.
var practice_on := false
var _started_msec := -1
var _manager: Node
var _last_room: Node2D
var _area: Area2D
var _screen: EndScreen
var _course_key := ""
var _start_prompt: CanvasLayer
var _play_accepted := false


func _ready() -> void:
	add_to_group("chapter_finish")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_manager = get_node_or_null(rooms_path)
	if not _manager is RoomManager:
		_manager = null
		for candidate in get_tree().get_nodes_in_group("room_manager"):
			if candidate is RoomManager and get_parent().is_ancestor_of(candidate):
				_manager = candidate
				break
	if _manager == null:
		push_error(
			"ChapterFinish: Add a Rooms node with BoundaryRoomManager under the chapter root."
		)
		set_process(false)
		set_physics_process(false)
		return
	total_strawberries = _count_strawberries(_manager)
	_area = get_node_or_null(finish_area_path) as Area2D
	if _area == null:
		pass  # Gateways finish chapters without a separate finish area.
	else:
		_area.collision_layer = 0
		_area.collision_mask = 1
		_area.monitoring = true
		_area.body_entered.connect(_try_finish)
	PlayerEvents.player_died.connect(_on_death)
	var splits := preload("res://Levels/ChapterCompletion/RoomSplits.gd").new()
	splits.name = "RoomSplits"
	splits.setup(self, _manager, room_records_path)
	add_child(splits)
	var best_line := preload("res://Player/Ghost/RoomGhost.tscn").instantiate()
	best_line.setup(self, _manager, splits, room_ghosts_path)
	add_child(best_line)
	var practice := preload("res://Levels/Practice/PracticeRun.gd").new()
	practice.name = "PracticeRun"
	practice.setup(self, _manager, best_line)
	add_child(practice)
	_build_screen()
	_build_start_prompt()
	_sync_finish()
	call_deferred("_wait_for_play")


func _wait_for_play() -> void:
	while not is_instance_valid(_manager.player):
		await get_tree().process_frame
	# Establish the first room's viewport before pausing the scene tree.
	get_tree().call_group("camera_follow", "snap_to_player")
	get_tree().paused = true
	_refresh_start_hint()
	_start_prompt.show()
	_start_prompt.get_node("Shade/Center/Content/Play").grab_focus()


## Start on a controller begins the run too. A presses the Play button itself.
func _input(event: InputEvent) -> void:
	if _start_prompt == null or not _start_prompt.visible or _play_accepted:
		return
	if (
		event is InputEventJoypadButton
		and event.pressed
		and event.button_index == JOY_BUTTON_START
	):
		get_viewport().set_input_as_handled()
		_accept_play()


func _accept_play() -> void:
	_play_accepted = true
	_start_prompt.hide()
	_manager.player.movement.player_input.consume_jump()
	_manager.player.movement.player_input.consume_dash()
	get_tree().paused = false


func _build_start_prompt() -> void:
	_start_prompt = CanvasLayer.new()
	_start_prompt.name = "StartPrompt"
	_start_prompt.layer = 95
	add_child(_start_prompt)
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.02, 0.03, 0.06, 0.65)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_prompt.add_child(shade)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.custom_minimum_size = Vector2(560, 0)
	content.add_theme_constant_override("separation", 24)
	center.add_child(content)
	var title := Label.new()
	title.text = "READY?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	content.add_child(title)
	var play := Button.new()
	play.name = "Play"
	play.text = "Play"
	play.custom_minimum_size.y = 80
	play.add_theme_font_size_override("font_size", 34)
	play.pressed.connect(_accept_play)
	content.add_child(play)
	var hint := Label.new()
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 26)
	content.add_child(hint)
	_start_prompt.hide()


func _refresh_start_hint() -> void:
	var text := "Your timer starts when you move.\nHold R for 0.5 seconds to restart."
	if _has_time_limit():
		if is_alternate_unlocked():
			text += "\n\nThe %s is unlocked!" % alternate_button_text
		else:
			text += (
				"\n\nFinish in %s or less to unlock the %s."
				% [_limit_text(), alternate_button_text]
			)
	_start_prompt.get_node("Shade/Center/Content/Hint").text = text


func _has_time_limit() -> bool:
	return alternate_time_limit > 0.0 and not alternate_scene_path.is_empty()


func is_alternate_unlocked() -> bool:
	if not _has_time_limit():
		return true
	# Compare what the screen shows, so a displayed 15:00.000 always counts.
	return best_time >= 0.0 and _to_msec(best_time) <= _to_msec(alternate_time_limit * 60.0)


func _limit_text() -> String:
	return format_time(alternate_time_limit * 60.0).get_slice(".", 0)


func _sync_finish() -> void:
	var ordered := _manager.get_children()
	if ordered.is_empty():
		return
	var room := ordered.back() as Node2D
	if room == null:
		return
	if room != _last_room:
		_last_room = room
		# Records for different chapter layouts are separate fair comparisons.
		var layout := ""
		for child in ordered:
			layout += str(child.name) + ":" + child.scene_file_path + ";"
		_course_key = layout.sha256_text()
		best_time = -1.0
		var records := ConfigFile.new()
		if records.load(records_path) == OK:
			best_time = float(records.get_value(_course_key, "best_time", -1.0))


## The pause menu calls this, so time spent paused does not count in the run.
func skip_time(msec: int) -> void:
	if _started_msec >= 0:
		_started_msec += msec


func _process(_delta: float) -> void:
	if finished:
		return
	if _started_msec < 0 and _has_started_moving():
		_started_msec = Time.get_ticks_msec()
	if _started_msec >= 0:
		current_time = float(Time.get_ticks_msec() - _started_msec) / 1000.0


func _has_started_moving() -> bool:
	if not _play_accepted:
		return false
	if get_tree().paused or not is_instance_valid(_manager.player):
		return false
	var player = _manager.player
	if player.get_death().is_dead:
		return false
	var speed: Vector2 = player.movement.movement_state.Speed
	var horizontal := not is_zero_approx(Input.get_axis("LEFT", "RIGHT")) and absf(speed.x) > 0.01
	var vertical := not is_zero_approx(Input.get_axis("UP", "DOWN")) and absf(speed.y) > 0.01
	var action: bool = (
		(Input.is_action_pressed("JUMP") and speed.y < -0.01)
		or (
			Input.is_action_pressed("DASH")
			and player.movement.movement_state.StateMachineState == player.StDash
		)
	)
	return horizontal or vertical or (action and speed.length_squared() > 0.01)


func _physics_process(_delta: float) -> void:
	if finished or get_tree().paused:
		return
	_sync_finish()
	if _area != null:
		for body in _area.get_overlapping_bodies():
			_try_finish(body)


func _on_death(player: PlayerRoot) -> void:
	if not finished and player == _manager.player:
		total_deaths += 1


func _count_strawberries(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	var script = node.get_script()
	if script != null and script.resource_path == "res://Collectibles/Strawberry/Strawberry.gd":
		count = 1
	for child in node.get_children():
		count += _count_strawberries(child)
	return count


func _try_finish(body: Node2D) -> void:
	if finished or _started_msec < 0 or get_tree().paused:
		return
	if body != _manager.player or _manager._transitioning:
		return
	if _manager._current_room != _last_room or body.get_death().is_dead:
		return
	if body.get_ejection_bridge().is_color_transaction_active:
		return
	finish_run()


func finish_run() -> void:
	if finished:
		return
	if _started_msec < 0:
		_started_msec = Time.get_ticks_msec()
	current_time = float(Time.get_ticks_msec() - _started_msec) / 1000.0
	finished = true
	var progress := get_node_or_null("/root/StrawberryProgress")
	if progress != null:
		progress.call("complete_level", _manager.player, _manager._current_room)
		strawberries_collected = progress.earned_count
	var new_best := not practice_used and (best_time < 0.0 or current_time < best_time)
	if new_best:
		best_time = current_time
		var records := ConfigFile.new()
		records.load(records_path)
		records.set_value(_course_key, "best_time", best_time)
		var error := records.save(records_path)
		if error != OK:
			push_warning("Could not save chapter best time: " + error_string(error))
	get_tree().paused = true
	_show_results(new_best)


func _show_results(new_best: bool) -> void:
	var has_next := not alternate_scene_path.is_empty() and not alternate_button_text.is_empty()
	var next := alternate_button_text.to_upper()
	var locked := has_next and not is_alternate_unlocked()
	# Beating the time once keeps the next level open, so a slow run can still be fine.
	var in_time := not _has_time_limit() or _to_msec(current_time) <= _to_msec(alternate_time_limit * 60.0)
	var title := "MADE IT!" if in_time else "FINISHED"
	var tag := "CLEARED"
	if _has_time_limit():
		tag = next + (" LOCKED" if locked else " UNLOCKED")
	if locked:
		title = "TOO SLOW"
	var limit := roundi(alternate_time_limit * 60.0)
	_screen.open({
		"title": title,
		"format": format_time,
		"time": current_time,
		"best": best_time,
		"new_best": new_best,
		"good": in_time,
		"worst": worst_score_text,
		"deaths": total_deaths,
		"berries": strawberries_collected,
		"total_berries": total_strawberries,
		"tag": tag,
		"locked": locked,
		"beat": "BEAT %d:%02d" % [floori(limit / 60.0), limit % 60],
		"next": next if has_next and not locked else "",
	})


static func _to_msec(seconds: float) -> int:
	return maxi(0, roundi(seconds * 1000.0))


static func format_time(seconds: float) -> String:
	var msec := _to_msec(seconds)
	return (
		"%02d:%02d.%03d"
		% [floori(float(msec) / 60000.0), floori(float(msec) / 1000.0) % 60, msec % 1000]
	)


func _build_screen() -> void:
	_screen = preload("res://UI/EndScreen/EndScreen.tscn").instantiate()
	add_child(_screen)
	_screen.replay_chosen.connect(_replay)
	_screen.next_chosen.connect(_open_alternate)


func _replay() -> void:
	get_tree().paused = false
	if replay_scene_path.is_empty():
		get_tree().reload_current_scene()
		return
	var error := get_tree().change_scene_to_file(replay_scene_path)
	if error != OK:
		push_error("Could not replay chapter: " + error_string(error))


func _open_alternate() -> void:
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(alternate_scene_path)
	if error != OK:
		push_error("Could not open alternate chapter: " + error_string(error))


func _exit_tree() -> void:
	if finished or not _play_accepted:
		get_tree().paused = false
