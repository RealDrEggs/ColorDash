extends Node2D
## A practice flag: the start or the finish of the stretch being practised.
## PracticeRun puts these in the room. Open PracticeFlag.tscn to change how both
## flags look: their size is this node's Scale, and their colours are below.

## The palette swap the character art used to go from pink to blue. It picks out
## red and pink, so it recolours the cloth and leaves the pole and the gold alone.
const SWAP := preload("res://Shaders/CharacterPinkToBlue.gdshader")

## Colour of the cloth as a hue, 0 to 1 (0.33 green, 0.6 blue). Below 0 keeps the
## red of the picture.
@export_range(-1.0, 1.0, 0.01) var start_hue := 0.33
@export_range(-1.0, 1.0, 0.01) var finish_hue := -1.0
## Frames in the flag picture, side by side.
@export_range(1, 16) var frames := 5
@export_range(0.0, 30.0, 0.5, "suffix:fps") var speed := 8.0

## PracticeRun sets this on the finish flag.
var is_finish := false

var _age := 0.0

@onready var _art: Sprite2D = $Art


func _ready() -> void:
	_art.hframes = frames
	var hue := finish_hue if is_finish else start_hue
	if hue >= 0.0:
		var swap := ShaderMaterial.new()
		swap.shader = SWAP
		# The shader lands a little past the hue it is given; take that off.
		swap.set_shader_parameter("blue_hue", hue - 0.028)
		_art.material = swap


func _process(delta: float) -> void:
	_age += delta
	_art.frame = int(_age * speed) % frames


## Lets the start flag stand in for a room's spawn point.
func get_spawn_position() -> Vector2:
	return global_position
