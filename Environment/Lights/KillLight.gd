@tool
extends LightRay
class_name KillLight
## A coloured light ray. Standing in it while you are NOT its colour builds
## exposure; after kill_delay seconds you die. Your colour = you blend in, safe.
## Step out (or swap to its colour) and exposure drains back down.
## Applied by PlayerLight.

const YELLOW := Color("ffd54a")
const BLUE := Color("4aa8ff")

## The light's colour. You are safe in it while you are this colour.
@export_enum("YELLOW", "BLUE") var light_color: int = ColorState.Affiliation.RED:
	set(value):
		light_color = value
		queue_redraw()
## Seconds of exposure before death.
@export var kill_delay: float = 0.6
## How fast exposure drains once you are safe again (x real time).
@export var exposure_recovery: float = 2.0

var exposure := 0.0   # seconds


## Does this light hurt a player of this colour?
func harms(player_color: int) -> bool:
	if light_color == ColorState.Affiliation.BLUE:
		return player_color != ColorState.PlayerColor.BLUE
	return player_color != ColorState.PlayerColor.RED


## Advance exposure. Returns true when it should kill now.
func tick_exposure(exposed: bool, delta: float) -> bool:
	_player_inside = exposed
	if exposed:
		exposure += delta
		if exposure >= kill_delay:
			exposure = 0.0
			return true
	else:
		exposure = maxf(0.0, exposure - delta * exposure_recovery)
	return false


func exposure_ratio() -> float:
	return clampf(exposure / maxf(kill_delay, 0.001), 0.0, 1.0)


func _tint() -> Color:
	return BLUE if light_color == ColorState.Affiliation.BLUE else YELLOW


func _fill_alpha() -> float:
	# Flickers harder and brightens as exposure builds.
	var r := exposure_ratio()
	return 0.22 + 0.45 * r * (0.6 + 0.4 * sin(_time * (10.0 + 30.0 * r)))
