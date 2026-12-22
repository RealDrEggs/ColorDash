extends Node2D
## Practise one stretch of a level over and over, with its own clock.
##
##   F1  put the start flag where the player stands. The clock is at zero and starts
##       when the player moves.
##   F2  put the finish flag where the player stands. Pressed during a run, the run
##       ends right there, so the first walk from flag to flag already sets a time.
##   F3  try again: the player dies and comes back at the start flag, with the clock
##       at zero. The best time stays.
##   F4  take both flags away. The big timer is the chapter's clock again.
##
## While the start flag stands, the big timer shows this clock. Touching the finish
## flag stops it, and the small number shows how much faster or slower that was than
## the best try. The best try is drawn as a dotted line from flag to flag.
##
## The start flag is the spawn point of its room, so dying there starts a new try
## too. In a later room a death costs time, as in the real run, and F3 walks the
## camera back.
##
## Moving a flag is a new stretch, so the best time and the line start again.
##
## While flags are up, no room time or best line is saved (ChapterFinish.practice_on).
## After F4 rooms count again from the next room on, but the chapter's own best time
## stays off for this run (ChapterFinish.practice_used), because the run skipped
## around. Hold R for a clean run.
##
## ChapterFinish adds this to every chapter. RunControls reads the keys. To change
## how the flags look, open PracticeFlag.tscn.

const GROUP: StringName = &"practice_run"
const FLAG_SCENE := "res://Levels/Practice/PracticeFlag.tscn"
## How close the player has to come to the finish flag: a box standing on the spot
## where the flag was put (pixels).
const FINISH_REACH := Vector2(12, 16)
const BestLines := preload("res://Player/Ghost/RoomGhost.gd")
const GhostRun := BestLines.GhostRun

enum { IDLE, READY, RUNNING, DONE }

## True while a start flag stands. The HUD shows this clock instead of the chapter's.
var active := false
## Seconds on the practice clock.
var time := 0.0
## The best try from flag to flag, in milliseconds. -1 before there is one.
var best_msec := -1
## True once a try could be compared with an earlier best.
var has_delta := false
## Milliseconds slower (plus) or faster (minus) than the best try before it.
var delta_msec := 0

var _finish: Node
var _manager: RoomManager
var _lines: Node
var _start: Node2D
var _end: Node2D
var _state := IDLE
## What the chapter clock read when this try started.
var _since := 0.0
var _recording: GhostRun
var _best_line: GhostRun
var _was_dead := false
## A retry that is walking back from a later room.
var _returning := false
## The spawn point the start flag took over from, to give back when the flags go.
var _room_spawn: Node2D


func setup(finish: Node, manager: RoomManager, lines: Node) -> void:
	_finish = finish
	_manager = manager
	_lines = lines


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Rooms share one world space, and a stretch can cross rooms.
	top_level = true
	z_index = 9


## F1.
func set_start() -> void:
	var player := _free_player()
	if player == null:
		return
	_start = _place(_start, false, player)
	active = true
	_finish.practice_used = true
	if not _finish.practice_on:
		_finish.practice_on = true
		# The room's own best line steps aside for the practice line.
		get_tree().call_group(BestLines.GROUP, "queue_redraw")
	_forget_best()
	_get_ready()
	_say("Start flag set")


## F2.
func set_finish() -> void:
	var player := _free_player()
	if player == null:
		return
	var running := _state == RUNNING
	_end = _place(_end, true, player)
	_forget_best()
	if running:
		_complete()
		_say("Finish flag set")
	else:
		_say("Finish flag set" if _start != null else "Finish flag set. F1 sets the start")


## F3.
func retry() -> void:
	if not is_instance_valid(_start):
		_say("Set a start flag first (F1)")
		return
	var player := _manager.player
	if not is_instance_valid(player) or _finish.finished or _returning:
		return
	if get_tree().paused or _manager._transitioning or player.get_death().is_dead:
		return
	var room := _room_of(_start)
	if _manager.get_current_room() == room:
		# The game's own death and respawn. The start flag is this room's spawn point,
		# and coming back to life there starts the new try (see _process).
		if player.respawn_point != _start:
			_room_spawn = player.respawn_point
			player.respawn_point = _start
		player.get_death().die()
		return
	# From a later room: the game's own walk back, straight to the flag.
	_returning = true
	_state = IDLE
	_recording = null
	_manager.transition_to_room_node(room, &"", false, 2, _start)
	if _manager._transitioning:
		await _manager.transition_finished
	_returning = false
	if is_instance_valid(_start) and is_instance_valid(player):
		# A new try starts standing still, whatever speed the walk back carried.
		player.velocity = Vector2.ZERO
		player.movement.movement_state.Speed = Vector2.ZERO
		_get_ready()


## F4.
func clear_flags() -> void:
	if not is_instance_valid(_start) and not is_instance_valid(_end):
		_say("No flags to remove")
		return
	if _returning or _manager._transitioning or get_tree().paused:
		return
	var player := _manager.player
	if is_instance_valid(player) and player.respawn_point == _start:
		# The room gets its own spawn point back: the one the flag took over from.
		var room := _manager.get_current_room()
		if is_instance_valid(_room_spawn) and room.is_ancestor_of(_room_spawn):
			player.respawn_point = _room_spawn
		else:
			player.respawn_point = _manager._find_spawn(room, &"")
	for flag: Node2D in [_start, _end]:
		if is_instance_valid(flag):
			flag.queue_free()
	_start = null
	_end = null
	active = false
	_state = IDLE
	time = 0.0
	_recording = null
	_forget_best()
	if _finish.practice_on:
		_finish.practice_on = false
		# This room may have been half skipped, so it is not timed. The next one is.
		get_tree().call_group(&"room_splits", "skip_room")
		get_tree().call_group(BestLines.GROUP, "skip_try")
	_say("Flags removed")


func _process(_delta: float) -> void:
	if not active or not is_instance_valid(_start):
		active = false
		return
	var player := _manager.player
	if not is_instance_valid(player) or _finish.finished:
		return
	# Nothing moves in the pause menu. A room change is paused too, but it is part
	# of the run.
	if get_tree().paused and not _manager._transitioning:
		return
	var in_start_room := _manager.get_current_room() == _room_of(_start)
	var dead := player.get_death().is_dead
	if in_start_room and not _manager._transitioning and not dead:
		# Stays the spawn point even after the player touches a checkpoint.
		if player.respawn_point != _start:
			_room_spawn = player.respawn_point
			player.respawn_point = _start
	if dead != _was_dead:
		_was_dead = dead
		if not dead and in_start_room:
			# Back to life at the start flag: a new try.
			_get_ready()
	if _state == READY and _finish._has_started_moving():
		_state = RUNNING
		_since = _finish.current_time
		_recording = GhostRun.new()
	if _state != RUNNING:
		return
	time = _finish.current_time - _since
	if not dead:
		BestLines.add_moment(_recording, player, time, Vector2.ZERO)
	if is_instance_valid(_end) and not dead and _touches(player, _end):
		_complete()


func _draw() -> void:
	if _best_line == null or not active or not _lines.show_path:
		return
	BestLines.draw_route(
		self, _best_line, _lines.path_offset, _lines.path_opacity, _lines.path_gap
	)


## The player, when a flag can be put down next to them.
func _free_player() -> PlayerRoot:
	var player := _manager.player
	if not is_instance_valid(player) or _finish.finished or not _finish._play_accepted:
		return null
	if get_tree().paused or _manager._transitioning or _returning:
		return null
	if player.get_death().is_dead or _manager.get_current_room() == null:
		return null
	return player


## Puts a flag at the player's feet, in the room they are in.
func _place(flag: Node2D, is_finish: bool, player: PlayerRoot) -> Node2D:
	var room := _manager.get_current_room()
	if not is_instance_valid(flag):
		# Loaded when first needed, so the chapter does not depend on the flag art.
		flag = (load(FLAG_SCENE) as PackedScene).instantiate()
		flag.name = "PracticeFinish" if is_finish else "PracticeStart"
		flag.is_finish = is_finish
		room.add_child(flag)
	elif flag.get_parent() != room:
		flag.reparent(room)
	flag.global_position = player.global_position.round()
	return flag


func _room_of(flag: Node2D) -> Node2D:
	return flag.get_parent() as Node2D


## At the start flag with the clock at zero, waiting for the first move.
func _get_ready() -> void:
	_state = READY
	time = 0.0
	_recording = null


## The stretch changed, so earlier tries no longer compare.
func _forget_best() -> void:
	best_msec = -1
	has_delta = false
	delta_msec = 0
	_best_line = null
	queue_redraw()


func _touches(player: PlayerRoot, flag: Node2D) -> bool:
	var body := Rect2(player.global_position - Vector2(4, 11), Vector2(8, 11))
	var gate := Rect2(
		flag.global_position - Vector2(FINISH_REACH.x * 0.5, FINISH_REACH.y), FINISH_REACH
	)
	return body.intersects(gate)


## The player reached the finish flag.
func _complete() -> void:
	_state = DONE
	var msec := maxi(0, roundi(time * 1000.0))
	has_delta = best_msec >= 0
	delta_msec = msec - best_msec if has_delta else 0
	if best_msec < 0 or msec < best_msec:
		best_msec = msec
		if _recording != null:
			_recording.end(msec)
			_best_line = _recording
		queue_redraw()
	_recording = null


func _say(text: String) -> void:
	var controls := get_node_or_null("/root/RunControls")
	if controls != null:
		controls.say(text, 1500)
