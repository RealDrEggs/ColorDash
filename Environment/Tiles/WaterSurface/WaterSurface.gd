extends TileMapLayer
## Decorative water line; follows the player color from the start of a swap, so it
## does not wait for a block ejection to finish.

func _ready() -> void:
	material = material.duplicate() as ShaderMaterial
	var system := ColorSystemRoot.instance
	var state := system.color_state
	system.color_transaction_started.connect(_on_color_changed)
	system.color_transaction_failed.connect(_on_swap_failed.bind(state))
	state.color_changed.connect(_on_color_changed)
	state.initial_color_set.connect(_apply_color)
	_apply_color(state.current_color)

func _on_color_changed(_previous: int, current: int) -> void:
	_apply_color(current)

func _on_swap_failed(_requested: int, state: ColorState) -> void:
	_apply_color(state.current_color)

func _apply_color(current: int) -> void:
	(material as ShaderMaterial).set_shader_parameter("orange", current == ColorState.PlayerColor.RED)
