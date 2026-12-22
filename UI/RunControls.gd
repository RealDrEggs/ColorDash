extends Node
## Uses real elapsed time so hitstop cannot interrupt a held restart.
##
## Keys for testing, read straight from the keyboard so no menu can swallow them:
##   hold R    restart the run
##   F1 F2 F3  practice flags: start flag, finish flag, try again (see PracticeRun)
##   F4        take the practice flags away
##   F12       forget the best path of every room
##   hold F11  forget every best time and best path, then start the game again,
##             like the first time it is opened. For handing it to a playtester.
const BestLines := preload("res://Player/Ghost/RoomGhost.gd")
const NOTE_FONT := preload("res://UI/BoldPixels.ttf")
## Used when no chapter is open. A chapter can keep its files elsewhere.
const TIMES_FILE := "user://chapter_records.cfg"
const ROOM_TIMES_FILE := "user://room_records.cfg"
const BEST_LINES_FOLDER := "user://room_ghosts"
## How long F11 has to be held, so a slip of the finger wipes nothing.
const RESET_HOLD_MSEC := 1000

var _held_since := -1
var _latched := false
var _focused := true
var _hint: Label
var _note: Label
var _note_until := 0
var _clear_was_down := false
var _practice_was_down := {}
var _reset_since := -1
var _reset_latched := false

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 var layer := CanvasLayer.new()
 layer.layer = 90
 add_child(layer)
 _hint = Label.new()
 _hint.position = Vector2(24, 24)
 _hint.add_theme_font_size_override("font_size", 28)
 _hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
 layer.add_child(_hint)
 _hint.hide()
 _note = Label.new()
 _note.add_theme_font_override("font", NOTE_FONT)
 _note.add_theme_font_size_override("font_size", 32)
 _note.add_theme_color_override("font_outline_color", Color.BLACK)
 _note.add_theme_constant_override("outline_size", 12)
 _note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 _note.mouse_filter = Control.MOUSE_FILTER_IGNORE
 # Above the start screen and the results, so it is never dimmed by them.
 var top := CanvasLayer.new()
 top.layer = 120
 add_child(top)
 top.add_child(_note)
 _note.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
 _note.offset_top = 60
 _note.hide()
 # Godot's own "accept" has Enter and Space but no controller button, so buttons
 # like Play on the start screen ignored the controller. A (Cross) presses them now.
 var accept := InputEventJoypadButton.new()
 accept.button_index = JOY_BUTTON_A
 accept.device = -1
 if not InputMap.action_has_event(&"ui_accept", accept):
  InputMap.action_add_event(&"ui_accept", accept)
 add_child(preload("res://UI/PauseMenu/PauseMenu.tscn").instantiate())
 add_child(preload("res://UI/HUD/HUD.tscn").instantiate())

func _notification(what: int) -> void:
 if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
  _focused = false
  _held_since = -1
 if what == NOTIFICATION_APPLICATION_FOCUS_IN: _focused = true

func _process(_delta: float) -> void:
 _read_forget_keys()
 _read_practice_keys()
 var held := _focused and Input.is_physical_key_pressed(KEY_R)
 var scene := get_tree().current_scene
 if not held:
  _held_since = -1
  _latched = false
  _hint.hide()
  return
 if scene == null or scene.is_in_group("main_menu") or _latched:
  _hint.hide()
  return
 if _held_since < 0: _held_since = Time.get_ticks_msec()
 var elapsed := Time.get_ticks_msec() - _held_since
 _hint.text = "Restarting… %d%%" % mini(100, floori(float(elapsed) / 5.0))
 _hint.show()
 if elapsed >= 500:
  _latched = true
  _hint.hide()
  restart_run()

func _read_practice_keys() -> void:
 for key: Array in [[KEY_F1, "set_start"], [KEY_F2, "set_finish"], [KEY_F3, "retry"], [KEY_F4, "clear_flags"]]:
  var down := _focused and Input.is_physical_key_pressed(key[0])
  if down and not _practice_was_down.get(key[0], false):
   get_tree().call_group(&"practice_run", key[1])
  _practice_was_down[key[0]] = down

func _read_forget_keys() -> void:
 var now := Time.get_ticks_msec()
 var clear := _focused and Input.is_physical_key_pressed(KEY_F12)
 if clear and not _clear_was_down: forget_best_paths()
 _clear_was_down = clear
 if not (_focused and Input.is_physical_key_pressed(KEY_F11)):
  _reset_since = -1
  _reset_latched = false
 elif not _reset_latched:
  if _reset_since < 0: _reset_since = now
  var elapsed := now - _reset_since
  if elapsed >= RESET_HOLD_MSEC:
   _reset_latched = true
   forget_everything()
  else:
   say("Hold F11 to reset everything... %d%%" % floori(elapsed * 100.0 / RESET_HOLD_MSEC), 150)
 if Time.get_ticks_msec() >= _note_until: _note.hide()

## Shows a short note at the top of the screen.
func say(text: String, msec: int) -> void:
 _note.text = text
 _note.show()
 _note_until = Time.get_ticks_msec() + msec

## Where the open chapter keeps a file, or the usual place when none is open.
func _saved_at(property: StringName, usual: String) -> String:
 var finish := get_tree().get_first_node_in_group("chapter_finish")
 return String(finish.get(property)) if finish != null else usual

## F12: every room's best path is forgotten. Times are kept.
func forget_best_paths() -> void:
 BestLines.delete_saved(_saved_at(&"room_ghosts_path", BEST_LINES_FOLDER))
 get_tree().call_group(BestLines.GROUP, "forget_all")
 say("Best paths cleared", 2000)

## F11: best times, room times and best paths are all forgotten, and the game
## starts again from its first screen.
func forget_everything() -> void:
 BestLines.delete_saved(_saved_at(&"room_ghosts_path", BEST_LINES_FOLDER))
 for file: String in [_saved_at(&"records_path", TIMES_FILE), _saved_at(&"room_records_path", ROOM_TIMES_FILE)]:
  if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
 $PauseMenu.close()
 get_tree().paused = false
 Engine.time_scale = 1.0
 var error := get_tree().change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
 if error != OK: push_error("Could not start again: " + error_string(error))
 say("Everything reset", 2500)

func restart_run() -> void:
 $PauseMenu.close()
 get_tree().paused = false
 Engine.time_scale = 1.0
 var error := get_tree().reload_current_scene()
 if error != OK: push_error("Could not restart: " + error_string(error))
func verify_startup() -> void:
 # Optional packaged-build check for the direct-to-chapter boot flow.
 var tree := get_tree()
 for i in range(3): await tree.process_frame
 var chapter := tree.current_scene
 var manager = chapter.get_node("Rooms")
 var follow = tree.root.get_node("Camera")
 var camera: Camera2D = follow.camera
 var bounds = manager.get_active_bounds()
 var finish = chapter.get_node("Finish")
 var ok: bool = manager._current_room == manager.get_child(0)
 ok = ok and bounds == follow.current_bounds
 ok = ok and tree.root.get_camera_2d() == camera
 ok = ok and camera.get_screen_center_position().distance_to(follow._follow_position) < 0.2
 ok = ok and bounds.contains_global_point(manager.player.global_position)
 ok = ok and tree.paused and finish._started_msec < 0
 print("PACKAGED STARTUP: room=", manager._current_room.name, " player=", manager.player.global_position, " rendered_camera=", camera.get_screen_center_position(), " correct=", ok)
 tree.quit(0 if ok else 1)
