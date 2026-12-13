@tool
extends LightRay
class_name GravityField
## A light ray with no gravity inside. YELLOW is drawn toward the lamp (UFO
## beam), BLUE is pushed away from it; invert swaps that. Leaving the ray gives
## normal movement back immediately. Applied by PlayerLight.

const TINT := Color("eaf6ff")

## Speed the field carries the player along it (px/s).
@export var field_speed: float = 70.0
## How quickly the player's speed is steered to field_speed (px/s per second).
@export var field_accel: float = 500.0
## Off: yellow pulled in, blue pushed out. On: the reverse.
@export var invert: bool = false


## Direction the field carries a player of this colour at this point.
func carry_direction(world_point: Vector2, player_color: int) -> Vector2:
	var pull := player_color == ColorState.PlayerColor.RED
	if invert:
		pull = not pull
	var away: Vector2
	if shape == Shape.TRIANGLE:
		away = world_point - origin()   # radial: straight at / away from the lamp
		if away.length() < 0.5:
			away = ray_direction()
		away = away.normalized()
	else:
		away = ray_direction()          # rectangle: along the ray
	return -away if pull else away


func _tint() -> Color:
	return TINT


func _fill_alpha() -> float:
	return 0.32 + 0.06 * sin(_time * 8.0) if _player_inside else 0.22
