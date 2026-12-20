extends Node
## Uses real elapsed time so hitstop cannot interrupt a held restart.
var _held_since := -1
var _latched := false
var _focused := true
var _hint: Label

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
 add_child(preload("res://UI/PauseMenu/PauseMenu.tscn").instantiate())
 add_child(preload("res://UI/HUD/HUD.tscn").instantiate())

func _notification(what: int) -> void:
 if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
  _focused = false
  _held_since = -1
 if what == NOTIFICATION_APPLICATION_FOCUS_IN: _focused = true

func _process(_delta: float) -> void:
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
