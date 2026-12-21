extends Node
## Times each room of a chapter and compares it with the best time for that room.
##
## A room's time runs from the moment the player starts leaving the room before it,
## so the camera pan counts toward the room being entered, until they start leaving
## it for a later room. The last room ends at the finish. It reads the chapter's own
## clock, so pausing is left out.
##
## Only a room entered from an earlier room is timed. Stepping back into a room and
## out again is not a crossing of it.
##
## Best times are kept per chapter scene and room name. ChapterFinish creates this.

## The player has arrived in a room. `onward` is false when they came back into it
## from a later room.
signal room_started(room: Node2D, onward: bool)
## The player left a room for a later one, or finished the chapter in it.
signal room_left(room: Node2D)

const GROUP: StringName = &"room_splits"

## True once a room in this run had a best time to compare with.
var has_delta := false
## Milliseconds slower (plus) or faster (minus) than the best time of that room.
var delta_msec := 0
## The chapter scene these rooms belong to.
var chapter := ""
## What the chapter clock read when the current room's clock started.
var room_started_at := 0.0
## What the chapter clock read when the player last started leaving a room.
var left_at := 0.0

var _finish: Node
var _manager: RoomManager
var _records_path := ""
var _records := ConfigFile.new()
var _room: Node2D
var _timed := false
var _finished := false


func setup(finish: Node, manager: RoomManager, records_path: String) -> void:
	_finish = finish
	_manager = manager
	_records_path = records_path


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var scene: Node = _finish.owner if _finish.owner != null else _finish.get_parent()
	chapter = scene.scene_file_path
	_records.load(_records_path)
	_manager.transition_started.connect(_on_transition_started)
	_manager.room_entered.connect(_on_room_entered)


func _process(_delta: float) -> void:
	if _finished or not _finish.finished:
		return
	_finished = true
	if _room != null:
		left_at = _finish.current_time
		_leave(_room)


## Seconds on the current room's clock.
func room_time() -> float:
	return _finish.current_time - room_started_at


func _on_transition_started() -> void:
	left_at = _finish.current_time


func _on_room_entered(room: Node2D) -> void:
	var previous := _room
	_room = room
	# The game's own rule for clearing a room: only moving on to a later one counts.
	var onward := previous == null or room.get_index() > previous.get_index()
	if previous != null and onward:
		_leave(previous)
	# The first room: the chapter clock itself waits for the first move.
	room_started_at = _finish.current_time if previous == null else left_at
	_timed = onward
	room_started.emit(room, onward)


## The room the player is in no longer counts as a timed crossing. The practice
## flags call this when they are removed: the player may have skipped part of it.
func skip_room() -> void:
	_timed = false


func _leave(room: Node2D) -> void:
	if _timed:
		_compare(room, left_at - room_started_at)
	room_left.emit(room)


func _compare(room: Node, seconds: float) -> void:
	# With practice flags up the player can respawn anywhere, so room times do not count.
	if _finish.practice_on:
		return
	var key := String(room.name)
	var msec := maxi(0, roundi(seconds * 1000.0))
	var best := int(_records.get_value(chapter, key, -1))
	has_delta = best >= 0
	delta_msec = msec - best if has_delta else 0
	if best >= 0 and msec >= best:
		return
	_records.set_value(chapter, key, msec)
	var error := _records.save(_records_path)
	if error != OK:
		push_warning("Could not save room best time: " + error_string(error))
