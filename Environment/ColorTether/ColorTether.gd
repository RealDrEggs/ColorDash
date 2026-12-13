@tool
extends Node2D
class_name ColorTether
## ColorTether anchor. A player of the matching color inside `radius` is
## tethered and orbits this point like a clock hand (see PlayerTether.gd).
## Feel/tuning shared by all anchors lives on the player (PlayerRoot > Tether);
## per-anchor settings are only the identity color and the radius.

const GROUP: StringName = &"color_tethers"

@export_enum("RED", "BLUE") var tether_color: int = ColorState.PlayerColor.RED:
	set(value):
		tether_color = value
		queue_redraw()
## Attach range, measured from this node to the player's body centre.
@export_range(8.0, 160.0, 1.0, "suffix:px") var radius: float = 40.0:
	set(value):
		radius = value
		queue_redraw()
## Draw the range ring in game (useful while designing levels).
@export var show_radius_in_game: bool = true:
	set(value):
		show_radius_in_game = value
		queue_redraw()

const RED_TINT := Color(0.84, 0.13, 0.13)
const BLUE_TINT := Color(0.26, 0.43, 0.69)

## Set by PlayerTether while a player is attached (drawn as the tether line).
var attached_point: Variant = null:
	set(value):
		attached_point = value
		queue_redraw()


func _ready() -> void:
	add_to_group(GROUP)


func tint() -> Color:
	return BLUE_TINT if tether_color == ColorState.PlayerColor.BLUE else RED_TINT


func _draw() -> void:
	var c := tint()
	if Engine.is_editor_hint() or show_radius_in_game:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, Color(c, 0.45), 1.0)
	if attached_point is Vector2:
		draw_line(Vector2.ZERO, to_local(attached_point), c, 1.0)
