extends RefCounted
## One recorded try at a room: where the player was, and in which colour.
##
## Each entry is a moment the player moved or changed colour. Positions are relative
## to the room, and times are milliseconds since the try started. RoomGhost records
## these and draws the fastest one as the room's best line.

## 3: only what the line needs. 2 also kept the player's pose for a moving copy of
## the player. That copy is gone, but those files still load.
const VERSION := 3

## Bit of an entry in `looks`: the player was not on screen, so the line breaks here.
const HIDDEN := 2

## How long this try took in milliseconds. -1 while it is being recorded.
var msec := -1
var times := PackedInt32Array()
var points := PackedVector2Array()
var looks := PackedByteArray()
var colors := PackedInt32Array()


func size() -> int:
	return times.size()


## Adds a moment. One that looks the same as the moment before it is left out.
func add(time: int, point: Vector2, look: int, color: Color) -> void:
	# Red, green and blue only. The line has its own opacity.
	var rgb := color.to_rgba32() >> 8
	var last := times.size() - 1
	if last >= 0:
		time = maxi(time, times[last])
		if points[last] == point and looks[last] == look and colors[last] == rgb:
			return
	times.append(time)
	points.append(point)
	looks.append(look)
	colors.append(rgb)


## Ends the recording at this time. Later moments belong to the next room.
func end(at_msec: int) -> void:
	msec = at_msec
	var keep := times.bsearch(at_msec, false)
	times.resize(keep)
	points.resize(keep)
	looks.resize(keep)
	colors.resize(keep)


func color_at(index: int) -> Color:
	return Color.hex((colors[index] << 8) | 0xFF)


func save(path: String) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({
		"version": VERSION,
		"msec": msec,
		"times": times,
		"points": points,
		"looks": looks,
		"colors": colors,
	})
	return OK


## Reads a saved try. Null when there is none, or it cannot be used.
static func load_from(path: String) -> RefCounted:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var data: Variant = file.get_var()
	if not data is Dictionary or not data.get("version") in [2, VERSION]:
		return null
	if (
		not data.get("msec") is int
		or not data.get("times") is PackedInt32Array
		or not data.get("points") is PackedVector2Array
		or not data.get("looks") is PackedByteArray
		or not data.get("colors") is PackedInt32Array
	):
		return null
	var run: RefCounted = new()
	run.msec = data.msec
	run.times = data.times
	run.points = data.points
	run.looks = data.looks
	run.colors = data.colors
	var count: int = run.times.size()
	for list: Variant in [run.points, run.looks, run.colors]:
		if list.size() != count:
			return null
	return run if count > 0 else null
