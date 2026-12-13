extends TileMapLayer
## Same painted tiles: blue player = ice, yellow/red player = lethal lava.

var _lava := false
const SURFACE_SHADER := preload("res://Environment/Tiles/LavaIce/IceFrost.gdshader")
const HIDDEN_SHADER := preload("res://Environment/Tiles/LavaIce/HiddenSurface.gdshader")
const LAVA_SCENE := preload("res://Environment/Tiles/Lava/Lava.tscn")
var _surface_material: ShaderMaterial
var _hidden_material: ShaderMaterial
var _lava_visual: TileMapLayer
var _mask_local_origin := Vector2.ZERO

@export_group("Ice Look")
## Glacier frost look (IceFrost.gdshader). Defaults = the chosen "deep glacier".
@export var ice_color := Color(0.55, 0.80, 1.0)
@export var ice_dark := Color(0.10, 0.22, 0.42)
## White frost rim on every edge (px).
@export_range(0.0, 6.0, 0.1) var frost_edge := 1.0
## Extra snow on top surfaces (px).
@export_range(0.0, 8.0, 0.1) var top_frost := 1.5
## How far in from the edge the ice reaches its darkest (px).
@export_range(2.0, 12.0, 0.5) var depth := 12.0
@export_range(2.0, 6.0, 1.0) var tones := 4.0
## Size of the angular ice cells (px) and how strong they are.
@export_range(4.0, 64.0, 1.0) var facet_size := 12.0
@export_range(0.0, 1.0, 0.05) var facets := 0.8
@export_range(0.0, 1.0, 0.05) var shine := 0.5
@export_range(0.0, 1.0, 0.05) var sparkle := 0.6

@export_group("Rising Surface")
## Disabled by default. Enable this on a level's LavaIce instance.
@export var rises: bool = false
@export_range(0.0, 10.0, 0.05) var rise_delay: float = 1.0
@export_range(1.0, 120.0, 1.0) var rise_speed: float = 12.0
@export_range(0.0, 2000.0, 8.0) var rise_distance: float = 160.0

var _rise_origin_y := 0.0
var _rise_elapsed := 0.0
var _rise_amount := 0.0
var _rise_active := false
var _rise_reset_connected := false

func _ready() -> void:
	_surface_material = ShaderMaterial.new()
	_surface_material.shader = SURFACE_SHADER
	_apply_ice_look()
	_build_ice_mask()
	changed.connect(_build_ice_mask)
	_hidden_material = ShaderMaterial.new()
	_hidden_material.shader = HIDDEN_SHADER
	material = _surface_material
	var state := ColorSystemRoot.instance.color_state
	state.color_changed.connect(_on_color_changed)
	state.initial_color_set.connect(_apply_color)
	_apply_color(state.current_color)
	_create_lava_visual.call_deferred()
	if rises:
		_rise_origin_y = position.y
		# Chapters load every room up front. Keep this tile dormant until its own
		# room is entered, rather than beginning every lava timer at scene boot.
		_connect_room_activation.call_deferred()
		# Carrying has to happen before the player's own physics update, otherwise a
		# stationary CharacterBody can be left inside the moving tile collision.
		process_physics_priority = -90
		_connect_rise_reset.call_deferred()


func _apply_ice_look() -> void:
	var params := {
		"ice_color": ice_color, "ice_dark": ice_dark, "frost_edge": frost_edge,
		"top_frost": top_frost, "depth": depth, "tones": tones,
		"facet_size": facet_size, "facets": facets, "shine": shine, "sparkle": sparkle,
	}
	for key in params:
		_surface_material.set_shader_parameter(key, params[key])


## The frost shader can't see neighbouring tiles, so give it a 1-pixel-per-cell
## map of where ice is; edges, frost and snow then follow the real shape.
func _build_ice_mask() -> void:
	var cells := get_used_cells()
	if cells.is_empty():
		return
	var rect := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		rect = rect.expand(c).expand(c + Vector2i.ONE)
	var image := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_R8)
	for c in cells:
		image.set_pixelv(c - rect.position, Color(1, 0, 0))
	var cell := Vector2(tile_set.tile_size)
	_surface_material.set_shader_parameter("ice_mask", ImageTexture.create_from_image(image))
	_surface_material.set_shader_parameter("mask_size", Vector2(rect.size))
	_surface_material.set_shader_parameter("cell_size", cell.x)
	_mask_local_origin = Vector2(rect.position) * cell
	_sync_mask_origin()


## The shader works in world pixels; keep the map under the tiles if this layer moves.
func _sync_mask_origin() -> void:
	if _surface_material != null:
		_surface_material.set_shader_parameter("mask_origin", to_global(_mask_local_origin))


func _connect_room_activation() -> void:
	if not rises:
		return
	var manager := get_tree().get_first_node_in_group(&"room_manager")
	if manager == null or not manager.has_signal(&"room_entered"):
		# A level run by itself has no room manager, so it should retain the
		# convenient standalone behavior of rising immediately.
		_rise_active = true
		return
	manager.connect(&"room_entered", _on_room_entered)
	var current_room := manager.call(&"get_current_room") as Node
	if current_room == _get_owning_room():
		_start_rise()


func _get_owning_room() -> Node2D:
	var node: Node = self
	while node.get_parent() != null:
		var parent := node.get_parent()
		if parent.is_in_group(&"room_manager"):
			return node as Node2D
		node = parent
	return null


func _on_room_entered(room: Node2D) -> void:
	if room != _get_owning_room():
		return
	_start_rise()


func _start_rise() -> void:
	# Entering a room gives that room a fresh, designer-configured lava timer.
	_reset_rise()
	_rise_active = true

func is_ice() -> bool:
	return not _lava

func _on_color_changed(_previous: int, current: int) -> void:
	_apply_color(current)

func _apply_color(current: int) -> void:
	_lava = current == ColorState.PlayerColor.RED
	# Orange uses the actual Lava.tscn child; blue keeps this tilemap's ice.
	material = _hidden_material if _lava else _surface_material
	collision_enabled = not _lava
	if _lava_visual != null:
		_lava_visual.call(&"set_lava_active", _lava)


func _create_lava_visual() -> void:
	if _lava_visual != null:
		return
	_lava_visual = LAVA_SCENE.instantiate() as TileMapLayer
	if _lava_visual == null:
		return
	_lava_visual.name = "OriginalLavaVisual"
	_lava_visual.tile_map_data = tile_map_data
	_lava_visual.z_as_relative = false
	_lava_visual.z_index = z_index + 1
	add_child(_lava_visual)
	_lava_visual.call(&"set_lava_active", _lava)


func _connect_rise_reset() -> void:
	if _rise_reset_connected:
		return
	var player := PlayerLocator.get_player()
	if player == null:
		return
	var death := player.get_death()
	if death != null:
		if not death.respawn_started.is_connected(_reset_rise):
			death.respawn_started.connect(_reset_rise)
		_rise_reset_connected = true


func _reset_rise() -> void:
	if not rises:
		return
	_rise_elapsed = 0.0
	_rise_amount = 0.0
	position.y = _rise_origin_y

func on_player_collision(player: PlayerRoot, _incoming_speed: Vector2) -> void:
	if _lava:
		player.get_death().die()

func _physics_process(delta: float) -> void:
	_sync_mask_origin()
	# Room managers spawn the player after their child rooms are ready. Retry until
	# the player exists so a rising surface never misses its respawn reset signal.
	if rises and not _rise_reset_connected:
		_connect_rise_reset()
	var rise_step := 0.0
	if rises and _rise_active and _rise_amount < rise_distance:
		_rise_elapsed += delta
		if _rise_elapsed >= rise_delay:
			var previous_amount := _rise_amount
			_rise_amount = minf(rise_distance, _rise_amount + rise_speed * delta)
			rise_step = _rise_amount - previous_amount
			if rise_step > 0.0 and not _lava:
				_carry_player_with_rising_ice(rise_step)
			position.y = _rise_origin_y - _rise_amount
	# Orange contact is handled by the active Lava.tscn child through Burn.gd.
	# That supplies the sink, burn meter, VFX, and eventual death feedback.


func _carry_player_with_rising_ice(rise_step: float) -> void:
	var player := PlayerLocator.get_player()
	if player == null or player.get_death().is_dead:
		return
	var collider := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collider == null or collider.disabled or collider.shape == null:
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collider.shape
	query.collision_mask = tile_set.get_physics_layer_collision_layer(0)
	query.margin = 0.001
	# The player must be on this moving terrain. A nearby ceiling alone is never
	# dangerous; the rise has to be the thing that is actually pushing them.
	query.transform = collider.global_transform.translated(Vector2.DOWN)
	var supported := false
	for result in get_world_2d().direct_space_state.intersect_shape(query):
		if result.collider == self:
			supported = true
			break
	if not supported:
		return
	# Only the head may be crushed. A full-body overlap query falsely treats a
	# nearby side wall or ledge as a ceiling while the player is running beside it.
	if _head_hits_solid(player, collider, rise_step):
		player.get_death().die()
		return
	# Carry through the physics solver instead of directly changing position.
	# Direct positioning could phase a player through a ceiling when the tile rose.
	# A blocked upward carry is a genuine crush and must kill instead.
	if player.move_and_collide(Vector2.UP * rise_step) != null:
		player.get_death().die()


func _head_hits_solid(player: PlayerRoot, collider: CollisionShape2D, rise_step: float) -> bool:
	var rect := collider.shape.get_rect()
	var check_distance := maxf(1.0, rise_step + 0.25)
	for fraction in [0.2, 0.8]:
		var local_head := Vector2(rect.position.x + rect.size.x * fraction, rect.position.y)
		var from := collider.global_transform * local_head
		var ray := PhysicsRayQueryParameters2D.create(
			from, from + Vector2.UP * check_distance,
			tile_set.get_physics_layer_collision_layer(0)
		)
		ray.exclude = [player.get_rid()]
		var hit := get_world_2d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.collider != self:
			return true
	return false
