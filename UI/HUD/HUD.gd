@tool
extends CanvasLayer
## Speedrun HUD. For now it only holds the run timer.
##
## Open this scene to change how it looks. Under Timer there are four separate
## pieces, each with its own settings in the Inspector:
##   Panel    - the big box
##   TagBox   - the small box behind the label
##   TagText  - the label
##   TimeText - the time of the whole run
##   TimeText2 - how much faster or slower the last room was than its best time
##               (drawn with the digit picture Digits12.png, not the font)
## Move Timer to move them all together.
##
## `Preview` stands in for the game picture and the screen frame, so the look can
## be judged here. It removes itself when the HUD is used inside the game.

## Color of the room difference when the room was faster than its best time.
@export var faster_color: Color = Color("72f8ff")
## Color of the room difference when the room was slower.
@export var slower_color: Color = Color("f2ab37")

@onready var _time_text: Control = $Timer/TimeText
@onready var _room_text: Control = get_node_or_null("Timer/TimeText2")


func _ready() -> void:
	if not Engine.is_editor_hint():
		_remove_preview.call_deferred()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var scene := get_tree().current_scene
	var finish := get_tree().get_first_node_in_group("chapter_finish")
	var menu := get_node_or_null("../PauseMenu")
	# The pause menu and the results screen use the same corner of the screen.
	visible = (
		scene != null
		and not scene.is_in_group("main_menu")
		and not (menu != null and menu.visible)
		and not (finish != null and finish.finished)
	)
	# With practice flags up (F1, F2), the clock and the difference are the ones of
	# the stretch between the flags. Otherwise they are the chapter's and the room's.
	var practice := get_tree().get_first_node_in_group("practice_run")
	var practising: bool = practice != null and practice.active
	if practising:
		show_time(practice.time)
	elif finish != null:
		show_time(finish.current_time)
	# Outside a chapter there are no room times, and the preview text stays.
	var splits: Node = practice if practising else get_tree().get_first_node_in_group("room_splits")
	if splits != null and _room_text != null:
		_room_text.visible = splits.has_delta
		if splits.has_delta:
			show_room_difference(splits.delta_msec)


## Shows a time in seconds as mm:ss.mmm.
func show_time(seconds: float) -> void:
	var msec := maxi(0, roundi(seconds * 1000.0))
	_time_text.text = (
		"%02d:%02d.%03d"
		% [floori(msec / 60000.0), floori(msec / 1000.0) % 60, msec % 1000]
	)


## Shows how a room compared with its best time, as "+ 0.12.000" (slower) or
## "- 0.01.210" (faster): minutes, seconds, thousandths.
func show_room_difference(msec: int) -> void:
	var amount := absi(msec)
	_room_text.text = (
		"%s %d.%02d.%03d"
		% [
			"+" if msec > 0 else "-",
			floori(amount / 60000.0),
			floori(amount / 1000.0) % 60,
			amount % 1000,
		]
	)
	_room_text.color = slower_color if msec > 0 else faster_color


func _remove_preview() -> void:
	# Running this scene on its own (F6) keeps the preview behind the timer.
	if get_tree().current_scene != self and has_node("Preview"):
		$Preview.queue_free()
