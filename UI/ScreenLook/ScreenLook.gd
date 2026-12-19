extends Node
## The game's screen look ("Night comic"): night sky and comic dots. Colour
## blocks keep their own colours. Autoloaded as `ScreenLook`, so every level gets
## it with no per-level setup. Nothing in the game gives off light by itself; for
## a glow, place a LookLight.tscn in the level.
##
## To tweak it, open res://UI/ScreenLook/ScreenLook.tscn, click the ScreenLook
## node and change the values in the inspector.
## Numpad 7 turns the look on and off while playing.

const LookLight := preload("res://UI/ScreenLook/LookLight.gd")
const MAX_RECTS := 64
const MAX_LIGHTS := 32 # on screen at once
const ORIGINAL := &"look_original_colors"
const SPIKE_OUTLINE := preload("res://UI/ScreenLook/SpikeOutlineOnly.gdshader")

@export_group("Colour blocks")
## On: blocks keep their own colours, with no darkness or dots on them.
@export var blocks_skip_look := true: set = _set_blocks_skip_look
## How much of their faded colour inactive blocks and spikes keep inside the
## outline. 0 is only the outline, 1 is the full faded look.
@export_range(0.0, 1.0, 0.05) var inactive_fill := 1.0
## Inactive blocks and their spikes get a solid outline in these colours.
@export var inactive_yellow_outline := Color(0.76, 0.62, 0.48)
@export var inactive_blue_outline := Color(0.52, 0.61, 0.71)

@export_group("Night")
@export_range(0.0, 1.0, 0.05) var darkness := 0.3: set = _set_darkness
@export var dark_tint := Color(0.22, 0.30, 0.55): set = _set_dark_tint

@export_group("Frame")
## On: the screen frame's border changes with the player's colour. Off: the
## border colour set in ScreenFrame.tscn (black).
@export var swap_frame := false
@export var yellow_frame := Color("cd5f2a")
@export var blue_frame := Color("0098b9")

@export_group("Backdrop")
## On: the sky changes with the player's colour. Off: always the blue sky.
@export var swap_backdrop := false
@export var yellow_sky_top := Color(0.15, 0.06, 0.13)
@export var yellow_sky_bottom := Color(0.46, 0.22, 0.25)
@export var blue_sky_top := Color(0.06, 0.09, 0.24)
@export var blue_sky_bottom := Color(0.22, 0.36, 0.60)
## 0 swaps instantly, like a palette swap.
@export_range(0.0, 1.0, 0.05, "suffix:s") var backdrop_fade := 0.0

@export_group("Comic dots")
@export var dots := true: set = _set_dots
@export_enum("Pixel grid", "Comic dots") var dot_pattern := 1: set = _set_dot_pattern
@export_range(0.0, 1.0, 0.05) var dot_strength := 1.0: set = _set_dot_strength
## 5.5 is exactly one art pixel.
@export_range(1.0, 12.0, 0.5, "suffix:screen px") var dot_size := 4.0: set = _set_dot_size
## Fewer bits = fewer shades. 7 bits = 128 steps per colour.
@export_range(1, 8) var color_depth_bits := 7: set = _set_color_depth_bits
@export_range(0.0, 2.0, 0.05) var color_boost := 1.0: set = _set_color_boost
## On: dots move with the level. Off: dots stay fixed to the screen.
@export var dots_follow_level := true

@export_group("Placed lights")
## These shape every LookLight in the game.
## Higher hugs the lamp, lower spreads out.
@export_range(0.5, 4.0, 0.1) var glow_falloff := 1.8: set = _set_glow_falloff
## How much lights brighten walls, ground and spikes.
@export_range(0.0, 4.0, 0.1) var light_on_walls := 1.5: set = _set_light_on_walls
## How much lights colour the sky around them.
@export_range(0.0, 1.0, 0.05) var light_in_air := 0.45: set = _set_light_in_air
## How strongly a light's colour wins over the blue night.
@export_range(0.0, 2.0, 0.1) var light_tint := 1.5: set = _set_light_tint

var enabled := true

var _yellow_amount := 1.0 # 0 = blue backdrop, 1 = yellow backdrop
var _color_system: ColorSystemRoot
var _swapping_to := -1 # player colour during a swap, -1 when not swapping
var _sent_rects := PackedVector4Array()
var _spike_strips := {} # spike layer id -> its tiles joined into strips, in layer space
var _spike_strips_scene: Node
var _lights_sent := true

@onready var _plain_frame: Color = ScreenFrame.border_color
@onready var _sky: CanvasLayer = $Sky
@onready var _filter: CanvasLayer = $Filter
@onready var _sky_material: ShaderMaterial = $Sky/Rect.material
@onready var _material: ShaderMaterial = $Filter/Rect.material


func _ready() -> void:
	# After the camera has moved, so the light and blocks never lag behind.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_send_settings()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_KP_7 or key.physical_keycode == KEY_KP_7:
		enabled = not enabled
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var showing := enabled and scene != null and not scene.is_in_group("main_menu")
	_sky.visible = showing
	_filter.visible = showing
	_send_frame(showing)
	if showing:
		_send_backdrop(delta)
		_send_blocks()
		_outline_spikes()
		_send_lights()
	else:
		for region: PaintedColorRegion in get_tree().get_nodes_in_group("painted_color_regions"):
			_show_filled(_block_material(region))
		for layer: PaintedSpikeLayer in get_tree().get_nodes_in_group("spike_gradient_layers"):
			_show_spikes_filled(layer)


func _send_settings() -> void:
	if not is_node_ready():
		return
	var values := {
		"glow_falloff": glow_falloff,
		"light_surfaces": light_on_walls, "light_air": light_in_air, "light_tint": light_tint,
		"blocks_skip_look": blocks_skip_look,
		"darkness": darkness, "dark_tint": dark_tint,
		"dithering": dots, "pattern": dot_pattern, "dot_strength": dot_strength,
		"dot_size": dot_size, "bits": color_depth_bits, "color_boost": color_boost,
	}
	for id in values:
		_material.set_shader_parameter(id, values[id])


func _send_frame(showing: bool) -> void:
	var color := _plain_frame
	if showing and swap_frame:
		color = yellow_frame if _player_is_yellow() else blue_frame
	if ScreenFrame.border_color != color:
		ScreenFrame.border_color = color


func _send_backdrop(delta: float) -> void:
	var target := 1.0 if swap_backdrop and _player_is_yellow() else 0.0
	var step := delta / backdrop_fade if backdrop_fade > 0.0 else 1.0
	_yellow_amount = move_toward(_yellow_amount, target, step)
	var top := blue_sky_top.lerp(yellow_sky_top, _yellow_amount)
	var bottom := blue_sky_bottom.lerp(yellow_sky_bottom, _yellow_amount)
	_sky_material.set_shader_parameter("top_color", top)
	_sky_material.set_shader_parameter("bottom_color", bottom)


## A swap inside a block only counts as done after the ejection, so follow the
## swap from its start, like the blocks do.
func _player_is_yellow() -> bool:
	var colors := ColorSystemRoot.instance
	if colors == null or colors.color_state == null:
		return false
	if colors != _color_system:
		_color_system = colors
		_swapping_to = -1
		colors.color_transaction_started.connect(_on_swap_started)
		colors.color_transaction_finished.connect(_on_swap_ended)
		colors.color_transaction_failed.connect(_on_swap_ended)
	var color := _swapping_to if _swapping_to != -1 else colors.color_state.current_color
	return color == ColorState.PlayerColor.RED


func _on_swap_started(_previous_color: int, new_color: int) -> void:
	_swapping_to = new_color


func _on_swap_ended(_color: int) -> void:
	_swapping_to = -1


func _send_blocks() -> void:
	var to_screen := get_viewport().get_canvas_transform()
	var view := to_screen.affine_inverse() * get_viewport().get_visible_rect()
	var solid_rects := PackedVector4Array()
	for region: PaintedColorRegion in get_tree().get_nodes_in_group("painted_color_regions"):
		var to_world := region.get_global_transform()
		# Off screen: nothing to update until it comes into view.
		if not view.intersects(to_world * region.bounds.grow(4.0)):
			continue
		if not region.is_visible_in_tree():
			continue
		# A block is drawn solid slightly before it is active (colour swap preview).
		var solid := region.modulate.a > 0.99
		var outline := inactive_yellow_outline
		if region.affiliation == ColorState.Affiliation.BLUE:
			outline = inactive_blue_outline
		if solid:
			_show_filled(_block_material(region))
		else:
			_show_outline_only(_block_material(region), outline, region.modulate.a)
		for part in region.rectangles:
			# One extra art pixel covers the block's outline.
			var area := (to_world * part).grow(1.0)
			if not view.intersects(area):
				continue
			var edges := Vector4(area.position.x, area.position.y, area.end.x, area.end.y)
			if solid and solid_rects.size() < MAX_RECTS:
				solid_rects.append(edges)

	# Coloured spikes belong to their block, so while they are active they keep
	# their own colours too. Without this only the pixel touching the block did,
	# and the rest of each spike went darker.
	if get_tree().current_scene != _spike_strips_scene:
		_spike_strips_scene = get_tree().current_scene
		_spike_strips.clear()
	for layer: PaintedSpikeLayer in get_tree().get_nodes_in_group("spike_gradient_layers"):
		if layer.affiliation == ColorState.Affiliation.NEUTRAL or layer.self_modulate.a <= 0.99:
			continue
		if not layer.is_visible_in_tree():
			continue
		var to_world := layer.get_global_transform()
		for strip: Rect2 in _strips_of(layer):
			var area := to_world * strip
			if view.intersects(area) and solid_rects.size() < MAX_RECTS:
				solid_rects.append(Vector4(area.position.x, area.position.y, area.end.x, area.end.y))

	_material.set_shader_parameter("solid_count", solid_rects.size())
	if solid_rects != _sent_rects:
		_sent_rects = solid_rects.duplicate()
		_material.set_shader_parameter("solid_rect", _filled(solid_rects))
	_material.set_shader_parameter("yellow_outline", inactive_yellow_outline)
	_material.set_shader_parameter("blue_outline", inactive_blue_outline)
	_material.set_shader_parameter("world_origin", view.position)
	_material.set_shader_parameter("pixels_per_unit", to_screen.get_scale().x)
	# Wrapped to the pattern's repeat, so huge levels do not lose precision.
	var scroll := (-to_screen.origin).posmod(dot_size * 8.0) if dots_follow_level else Vector2.ZERO
	_material.set_shader_parameter("dot_scroll", scroll)


func _send_lights() -> void:
	var lights := get_tree().get_nodes_in_group(LookLight.GROUP)
	if lights.is_empty() and not _lights_sent:
		return
	_lights_sent = not lights.is_empty()
	var to_screen := get_viewport().get_canvas_transform()
	var view := to_screen.affine_inverse() * get_viewport().get_visible_rect()
	var rects := PackedVector4Array()
	var colors := PackedVector4Array()
	for light: LookLight in lights:
		var area := light.get_rect()
		if rects.size() >= MAX_LIGHTS or not light.is_visible_in_tree():
			continue
		if not view.intersects(area.grow(light.reach)):
			continue
		var glow := light.color * light.strength
		rects.append(Vector4(area.position.x, area.position.y, area.end.x, area.end.y))
		colors.append(Vector4(glow.r, glow.g, glow.b, light.reach))
	_material.set_shader_parameter("light_count", rects.size())
	rects.resize(MAX_LIGHTS)
	colors.resize(MAX_LIGHTS)
	_material.set_shader_parameter("light_rect", rects)
	_material.set_shader_parameter("light_color", colors)


func _filled(list: PackedVector4Array) -> PackedVector4Array:
	list.resize(MAX_RECTS)
	return list


## The layer's spike tiles as a few long rectangles, worked out once per layer.
func _strips_of(layer: PaintedSpikeLayer) -> Array:
	var id := layer.get_instance_id()
	if _spike_strips.has(id):
		return _spike_strips[id]
	if not layer.changed.is_connected(_forget_strips):
		layer.changed.connect(_forget_strips.bind(id))
	var strips: Array = []
	if layer.tile_set != null:
		var rows := {} # row -> columns with a spike
		for cell: Vector2i in layer.get_used_cells():
			if not rows.has(cell.y):
				rows[cell.y] = []
			rows[cell.y].append(cell.x)
		var growing := {} # Vector2i(first, last column) -> strip still growing downwards
		var row_numbers: Array = rows.keys()
		row_numbers.sort()
		for row: int in row_numbers:
			var columns: Array = rows[row]
			columns.sort()
			var still_growing := {}
			var first: int = columns[0]
			for index in columns.size():
				var column: int = columns[index]
				if index + 1 < columns.size() and columns[index + 1] == column + 1:
					continue
				var run := Vector2i(first, column)
				var strip := Rect2i(first, row, column - first + 1, 1)
				if growing.has(run) and (growing[run] as Rect2i).end.y == row:
					strip = growing[run]
					strip.size.y += 1
					growing.erase(run)
				still_growing[run] = strip
				if index + 1 < columns.size():
					first = columns[index + 1]
			strips.append_array(growing.values())
			growing = still_growing
		strips.append_array(growing.values())
		var tile := Vector2(layer.tile_set.tile_size)
		for index in strips.size():
			var cells: Rect2i = strips[index]
			strips[index] = Rect2(Vector2(cells.position) * tile, Vector2(cells.size) * tile)
	_spike_strips[id] = strips
	return strips


func _forget_strips(id: int) -> void:
	_spike_strips.erase(id)


func _block_material(region: PaintedColorRegion) -> ShaderMaterial:
	return region.surface_material


## Draws the block's outline solid and its fill as faded as `inactive_fill` says.
## Only its material changes; the original colours are kept on it for _show_filled().
func _show_outline_only(material: ShaderMaterial, outline: Color, opacity: float) -> void:
	if material == null:
		return
	if not material.has_meta(ORIGINAL):
		var original := {}
		for id: StringName in [&"outline_color", &"top_color", &"bottom_color"]:
			original[id] = material.get_shader_parameter(id)
		material.set_meta(ORIGINAL, original)
	var kept: Dictionary = material.get_meta(ORIGINAL)
	for id: StringName in [&"top_color", &"bottom_color"]:
		var fill := Color(kept[id], kept[id].a * inactive_fill)
		if material.get_shader_parameter(id) != fill:
			material.set_shader_parameter(id, fill)
	# The whole block is faded to `opacity`; undo that for the outline.
	var color := Color(outline, 1.0 / maxf(opacity, 0.01))
	if material.get_shader_parameter(&"outline_color") != color:
		material.set_shader_parameter(&"outline_color", color)


func _show_filled(material: ShaderMaterial) -> void:
	if material == null or not material.has_meta(ORIGINAL):
		return
	var original: Dictionary = material.get_meta(ORIGINAL)
	for id: StringName in original:
		material.set_shader_parameter(id, original[id])
	material.remove_meta(ORIGINAL)


func _outline_spikes() -> void:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	for layer: PaintedSpikeLayer in get_tree().get_nodes_in_group("spike_gradient_layers"):
		if layer.tile_set == null:
			continue
		var cells := Rect2(layer.get_used_rect())
		var cell_size := Vector2(layer.tile_set.tile_size)
		var area := Rect2(cells.position * cell_size, cells.size * cell_size).grow(8.0)
		if not view.intersects(layer.get_global_transform() * area):
			continue
		if layer.self_modulate.a > 0.99:
			_show_spikes_filled(layer)
		elif layer.affiliation == ColorState.Affiliation.BLUE:
			_show_spikes_outline_only(layer, inactive_blue_outline)
		else:
			_show_spikes_outline_only(layer, inactive_yellow_outline)


## Spikes attached to a block each have their own gradient material; the rest use
## the layer's material.
func _show_spikes_outline_only(layer: PaintedSpikeLayer, outline: Color) -> void:
	if not layer.has_meta(ORIGINAL):
		layer.set_meta(ORIGINAL, [layer.material])
		layer.material = ShaderMaterial.new()
	var materials: Array = layer._gradient_materials.values()
	materials.append(layer.material)
	for material: ShaderMaterial in materials:
		if material.shader != SPIKE_OUTLINE:
			material.shader = SPIKE_OUTLINE
		if material.get_shader_parameter(&"line_color") != outline:
			material.set_shader_parameter(&"line_color", outline)
		if material.get_shader_parameter(&"fill") != inactive_fill:
			material.set_shader_parameter(&"fill", inactive_fill)


func _show_spikes_filled(layer: PaintedSpikeLayer) -> void:
	if not layer.has_meta(ORIGINAL):
		return
	layer.material = layer.get_meta(ORIGINAL)[0]
	layer.remove_meta(ORIGINAL)
	for material: ShaderMaterial in layer._gradient_materials.values():
		material.shader = PaintedSpikeLayer.BODY_GRADIENT


# Every setter just stores the value and passes it on to the shaders.
func _set_glow_falloff(value: float) -> void:
	glow_falloff = value
	_send_settings()


func _set_light_on_walls(value: float) -> void:
	light_on_walls = value
	_send_settings()


func _set_light_in_air(value: float) -> void:
	light_in_air = value
	_send_settings()


func _set_light_tint(value: float) -> void:
	light_tint = value
	_send_settings()


func _set_blocks_skip_look(value: bool) -> void:
	blocks_skip_look = value
	_send_settings()


func _set_darkness(value: float) -> void:
	darkness = value
	_send_settings()


func _set_dark_tint(value: Color) -> void:
	dark_tint = value
	_send_settings()


func _set_dots(value: bool) -> void:
	dots = value
	_send_settings()


func _set_dot_pattern(value: int) -> void:
	dot_pattern = value
	_send_settings()


func _set_dot_strength(value: float) -> void:
	dot_strength = value
	_send_settings()


func _set_dot_size(value: float) -> void:
	dot_size = value
	_send_settings()


func _set_color_depth_bits(value: int) -> void:
	color_depth_bits = value
	_send_settings()


func _set_color_boost(value: float) -> void:
	color_boost = value
	_send_settings()
