extends Node2D
## The best line through the room the player is in, drawn as a dotted path.
##
## Every try at a room is recorded: from arriving in it, or from respawning in it,
## until leaving for a later room. A try that ends in a death is dropped, so a line
## is always one clean route. The fastest try from each spawn point is saved, and
## its route is drawn in the colour the player had at each spot.
##
## ChapterFinish adds this to every chapter. Open RoomGhost.tscn to change the look.
## F12 forgets every saved line (see RunControls).
##
## While practice flags are up (see PracticeRun), nothing is saved and this line is
## hidden: the practice run draws its own line, from flag to flag.

const GhostRun := preload("res://Player/Ghost/GhostRun.gd")
const GROUP: StringName = &"room_best_lines"

## A jump further than this between two moments is a respawn, not a move (pixels).
const LONGEST_STEP := 32

@export var show_path := true
@export_range(0.0, 1.0, 0.05) var path_opacity := 0.25
## Empty pixels between two dots of the path. 0 draws a solid line.
@export_range(0, 8) var path_gap := 2
## From the player's feet to the middle of the body, where the path is drawn.
@export var path_offset := Vector2(0, -6)

var _finish: Node
var _manager: RoomManager
var _splits: Node
var _folder := ""
var _room: Node2D
## The spawn point the current try started from, and when on the chapter clock.
var _spawn := ""
var _since := 0.0
## The current try. Null when it does not count.
var _recording: GhostRun
## The line being shown.
var _best: GhostRun
var _loaded := {}
var _was_dead := false


func setup(finish: Node, manager: RoomManager, splits: Node, folder: String) -> void:
	_finish = finish
	_manager = manager
	_splits = splits
	_folder = folder


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Rooms share one world space. This follows the room, not the node it is under.
	top_level = true
	_splits.room_started.connect(_on_room_started)
	_splits.room_left.connect(_on_room_left)


func _process(_delta: float) -> void:
	var player := _manager.player
	if _room == null or not is_instance_valid(player) or _finish.finished:
		return
	# A paused tree outside a room change is the pause menu or the start prompt. The
	# chapter clock is put right after those, so nothing is recorded in them.
	if get_tree().paused and not _manager._transitioning:
		return
	var dead := player.get_death().is_dead
	if dead != _was_dead:
		_was_dead = dead
		if dead:
			_recording = null
		else:
			_begin(player, true)
	_record(player)


## Forgets the lines of every room. The files are already gone (see delete_saved).
## The try being recorded goes on, so it can become the new best line.
func forget_all() -> void:
	_loaded.clear()
	_best = null
	queue_redraw()


## Drops the try being recorded and shows the room's line again. The practice flags
## call this when they are removed: that try may have started at a flag.
func skip_try() -> void:
	_recording = null
	queue_redraw()


## Deletes every saved line under a folder: only the line files, then the folders
## they leave empty.
static func delete_saved(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for inner in dir.get_directories():
		delete_saved(folder.path_join(inner))
	for file in dir.get_files():
		if file.get_extension() == "ghost":
			dir.remove(file)
	# Does nothing while anything else is left in it.
	DirAccess.remove_absolute(folder)


func _on_room_started(room: Node2D, onward: bool) -> void:
	_room = room
	global_position = room.global_position
	_best = null
	# Coming back into a room starts at its far end, which is not a try at it.
	if is_instance_valid(_manager.player):
		_begin(_manager.player, onward)
	queue_redraw()


func _on_room_left(room: Node2D) -> void:
	if room != _room or _recording == null:
		return
	var run := _recording
	_recording = null
	if _finish.practice_on:
		return
	run.end(roundi((_splits.left_at - _since) * 1000.0))
	var saved := _saved(room, _spawn)
	if run.size() == 0 or (saved != null and saved.msec <= run.msec):
		return
	var file := _file(room, _spawn)
	var error := run.save(file)
	if error != OK:
		push_warning("Could not save the room's best line: " + error_string(error))
		return
	_loaded[file] = run


## Starts a try from where the player is now.
func _begin(player: PlayerRoot, counts: bool) -> void:
	var spawn := player.respawn_point
	_spawn = ""
	if is_instance_valid(spawn) and _room.is_ancestor_of(spawn):
		_spawn = String(_room.get_path_to(spawn))
	_since = _finish.current_time
	_recording = GhostRun.new() if counts else null
	# A spawn point with no line yet keeps the line the room was already showing.
	var line := _saved(_room, _spawn)
	if line != null and line != _best:
		_best = line
		queue_redraw()


func _record(player: PlayerRoot) -> void:
	if _recording != null:
		add_moment(_recording, player, _finish.current_time - _since, _room.global_position)


## Adds where the player is now, and in which colour, to a recording.
static func add_moment(
	recording: GhostRun, player: PlayerRoot, seconds: float, origin: Vector2
) -> void:
	var art := player.player_visual
	if art == null:
		return
	var dress := art.material as ShaderMaterial
	var color := art.color
	# Inside a colour block the player is drawn in the block's colour.
	if dress != null and dress.get_shader_parameter("block_tint_enabled") == true:
		color = dress.get_shader_parameter("block_tint_color")
	recording.add(
		roundi(seconds * 1000.0),
		player.global_position - origin,
		0 if art.is_visible_in_tree() else GhostRun.HIDDEN,
		color
	)


func _draw() -> void:
	if _best == null or not show_path or _finish.practice_on:
		return
	draw_route(self, _best, path_offset, path_opacity, path_gap)


## Draws a recorded try on `canvas` as a dotted line, in the colours the player had.
## The practice run draws its own line with this too.
static func draw_route(
	canvas: CanvasItem, route: GhostRun, offset: Vector2, opacity: float, gap: int
) -> void:
	var pixels := {}
	var last := Vector2i.ZERO
	var joined := false
	# Pixels walked along the route, to space the dots evenly.
	var walked := 0
	for index in route.size():
		if route.looks[index] & GhostRun.HIDDEN:
			joined = false
			continue
		var here := Vector2i((route.points[index] + offset).floor())
		var color := route.color_at(index)
		color.a = opacity
		if joined and (here - last).length_squared() > LONGEST_STEP * LONGEST_STEP:
			joined = false
		if not joined:
			walked = 0
		# A joined stretch starts on the pixel the stretch before it ended on.
		var line := _line(last if joined else here, here)
		for step in range(1 if joined else 0, line.size()):
			if walked % (gap + 1) == 0:
				pixels[line[step]] = color
			walked += 1
		last = here
		joined = true
	for pixel: Vector2i in pixels:
		canvas.draw_rect(Rect2(pixel, Vector2.ONE), pixels[pixel])


## Every whole pixel on the straight line between two pixels.
static func _line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var pixels: Array[Vector2i] = []
	var distance := (to - from).abs()
	var step := (to - from).sign()
	var error := distance.x - distance.y
	var at := from
	while true:
		pixels.append(at)
		if at == to:
			break
		var doubled := error * 2
		if doubled > -distance.y:
			error -= distance.y
			at.x += step.x
		if doubled < distance.x:
			error += distance.x
			at.y += step.y
	return pixels


func _saved(room: Node, spawn: String) -> GhostRun:
	var file := _file(room, spawn)
	if not _loaded.has(file):
		_loaded[file] = GhostRun.load_from(file)
	return _loaded[file]


## One file for each spawn point of each room.
func _file(room: Node, spawn: String) -> String:
	var chapter: String = _splits.chapter
	var folder := "%s-%s" % [chapter.get_file().get_basename(), chapter.md5_text().left(8)]
	var file := "%s@%s" % [room.name, spawn]
	return _folder.path_join(folder.validate_filename()).path_join(
		file.validate_filename() + ".ghost"
	)
