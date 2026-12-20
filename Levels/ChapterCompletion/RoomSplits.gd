extends Node
## Times each room of a chapter and compares it with the best time for that room.
##
## A room's time runs from the moment the player starts leaving the room before it,
## so the camera pan counts toward the room being entered, until they start leaving
## it for a later room. The last room ends at the finish. Going back to an earlier
## room is not a time. It reads the chapter's own clock, so pausing is left out.
##
## Best times are kept per chapter scene and room name. ChapterFinish creates this.

const GROUP: StringName = &"room_splits"

## True once a room in this run had a best time to compare with.
var has_delta := false
## Milliseconds slower (plus) or faster (minus) than the best time of that room.
var delta_msec := 0

var _finish: Node
var _manager: RoomManager
var _records_path := ""
var _records := ConfigFile.new()
var _chapter := ""
var _room: Node
var _entered_at := 0.0
var _left_at := 0.0
var _finished := false


func setup(finish: Node, manager: RoomManager, records_path: String) -> void:
	_finish = finish
	_manager = manager
	_records_path = records_path


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var chapter: Node = _finish.owner if _finish.owner != null else _finish.get_parent()
	_chapter = chapter.scene_file_path
	_records.load(_records_path)
	_manager.transition_started.connect(_on_transition_started)
	_manager.room_entered.connect(_on_room_entered)


func _process(_delta: float) -> void:
	if _finished or not _finish.finished:
		return
	_finished = true
	if _room != null:
		_compare(_room, _finish.current_time - _entered_at)


func _on_transition_started() -> void:
	_left_at = _finish.current_time


func _on_room_entered(room: Node2D) -> void:
	var previous := _room
	_room = room
	if previous == null:
		# The first room. The chapter clock itself waits for the first move.
		_entered_at = _finish.current_time
		return
	# The game's own rule for clearing a room: only moving on to a later one counts.
	if room.get_index() > previous.get_index():
		_compare(previous, _left_at - _entered_at)
	_entered_at = _left_at


func _compare(room: Node, seconds: float) -> void:
	var key := String(room.name)
	var msec := maxi(0, roundi(seconds * 1000.0))
	var best := int(_records.get_value(_chapter, key, -1))
	has_delta = best >= 0
	delta_msec = msec - best if has_delta else 0
	if best >= 0 and msec >= best:
		return
	_records.set_value(_chapter, key, msec)
	var error := _records.save(_records_path)
	if error != OK:
		push_warning("Could not save room best time: " + error_string(error))
