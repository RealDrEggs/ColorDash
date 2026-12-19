@tool
extends TileMapLayer
class_name PaintedSpikeLayer

## Paint any spike direction; nearby solid tiles determine the mounting surface.
@export var smart_orientation: bool = true:
	set(value):
		smart_orientation = value
		_queue_rebuild()

@export_enum("YELLOW", "BLUE", "NORMAL") var affiliation: int = ColorState.Affiliation.NEUTRAL:
	set(value):
		affiliation = value
		_refresh_tint()
		_queue_rebuild()
@export_range(0.0, 1.0, 0.05) var inactive_opacity: float = 0.25:
	set(value):
		inactive_opacity = value
		_refresh_tint()

@export var match_block_gradient: bool = true:
	set(value):
		match_block_gradient = value
		refresh_attached_colors()

const BODY_GRADIENT: Shader = preload("res://Environment/Tiles/Spikes/SpikeBodyGradient.gdshader")
var _gradient_materials: Dictionary = {}
var _gradient_refresh_queued := false

var bodies: Array[PaintedSpikeBody] = []
var _rebuild_queued := false
var _rotation_sync_queued := false
var _active := true
var _last_signature: Array = []
var _smart_refresh_left := 0.0
# TileMap appearance changes can emit changed too; only authored changes rebuild bodies.


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("spike_gradient_layers")
	collision_enabled = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	changed.connect(_queue_rebuild)
	_refresh_tint()
	_queue_rebuild()


func _process(delta: float) -> void:
	# Also notice terrain edits and moved layers while authoring a room.
	if not Engine.is_editor_hint() or not smart_orientation:
		return
	_smart_refresh_left -= delta
	if _smart_refresh_left <= 0.0:
		_smart_refresh_left = 0.25
		_sync_authored_rotations()


func _update_cells(_coords: Array[Vector2i], _forced_cleanup: bool) -> void:
	_queue_rebuild()


func _refresh_tint() -> void:
	var tint := Color.WHITE
	if affiliation == ColorState.Affiliation.RED and not _uses_authored_colors():
		tint = Color("f2ab37")
	elif affiliation == ColorState.Affiliation.BLUE and not _uses_authored_colors():
		tint = Color("72f8ff")
	tint.a = 1.0 if _active or Engine.is_editor_hint() else inactive_opacity
	if not self_modulate.is_equal_approx(tint):
		self_modulate = tint


func set_spikes_active(active: bool) -> void:
	_active = active
	_refresh_tint()


func _queue_rebuild() -> void:
	_ensure_current_brush()
	_refresh_tint()
	if (
		tile_set != null
		and bool(tile_set.get_meta("authored_rotations", false))
		and is_inside_tree()
		and not _rotation_sync_queued
	):
		_rotation_sync_queued = true
		call_deferred("_sync_authored_rotations")
	if Engine.is_editor_hint() or not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_deferred")


func _rebuild_deferred() -> void:
	if not _rebuild_queued:
		return
	_rebuild_queued = false
	var signature: Array = [affiliation, enabled, is_visible_in_tree(), tile_set]
	for cell in get_used_cells():
		signature.append(
			[
				cell,
				get_cell_source_id(cell),
				get_cell_atlas_coords(cell),
				get_cell_alternative_tile(cell)
			]
		)
	if signature == _last_signature:
		return
	_last_signature = signature
	rebuild()


func rebuild() -> void:
	refresh_attached_colors()
	_rebuild_queued = false
	if Engine.is_editor_hint():
		return
	for body in bodies:
		remove_child(body)
		body.queue_free()
	bodies.clear()
	if tile_set == null or not enabled or not is_visible_in_tree():
		return
	var by_direction: Dictionary = {}
	for cell in get_used_cells():
		var direction := _cell_direction(cell)
		if not by_direction.has(direction):
			by_direction[direction] = []
		by_direction[direction].append(cell)
	for direction in by_direction:
		var body := PaintedSpikeBody.new()
		body.name = "SpikeDirection%d" % bodies.size()
		body.rotation = Vector2.UP.angle_to(Vector2(direction))
		body.affiliation = affiliation
		body.hostile = true
		body.print_debug = false
		body.collision_layer = 0
		body.collision_mask = 0
		var half := Vector2(tile_set.tile_size) * 0.5
		for cell in by_direction[direction]:
			var collider := CollisionPolygon2D.new()
			collider.position = map_to_local(cell).rotated(-body.rotation)
			# Authored tile bounds locate the mounting edge. CelesteSpike builds
			# the three-pixel strip; the sprite silhouette never defines damage.
			collider.polygon = PackedVector2Array(
				[-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
			)
			body.add_child(collider)
		add_child(body)
		bodies.append(body)


func _cell_direction(cell: Vector2i) -> Vector2i:
	var index := posmod(get_cell_source_id(cell), 4)
	var direction: Vector2i = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][index]
	var alternative := get_cell_alternative_tile(cell)
	if alternative & TileSetAtlasSource.TRANSFORM_TRANSPOSE:
		direction = Vector2i(direction.y, direction.x)
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_H:
		direction.x = -direction.x
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_V:
		direction.y = -direction.y
	return direction


func _uses_authored_colors() -> bool:
	return tile_set != null and bool(tile_set.get_meta("authored_colors", false))


func _ensure_current_brush() -> void:
	# An open editor can retain the retired Standard brush after scene resources
	# change on disk. Migrate those cached instances as well as saved overrides.
	if tile_set == null or _uses_authored_colors():
		return
	var path := "res://Environment/Tiles/Spikes/NeutralSpikeBrush.tres"
	if affiliation == ColorState.Affiliation.RED:
		path = "res://Environment/Tiles/Spikes/YellowSpikeBrush.tres"
	elif affiliation == ColorState.Affiliation.BLUE:
		path = "res://Environment/Tiles/Spikes/BlueSpikeBrush.tres"
	var current := ResourceLoader.load(path, "TileSet", ResourceLoader.CACHE_MODE_REPLACE) as TileSet
	if current != null:
		tile_set = current


func _sync_authored_rotations() -> void:
	_rotation_sync_queued = false
	_ensure_current_brush()
	if tile_set == null or not bool(tile_set.get_meta("authored_rotations", false)):
		return
	var surfaces: Array[TileMapLayer] = []
	if smart_orientation and get_parent() != null:
		_collect_mounting_layers(get_parent(), surfaces)
	for cell in get_used_cells():
		if smart_orientation:
			_orient_to_surface(cell, surfaces)
		var source := get_cell_source_id(cell)
		var alternative := get_cell_alternative_tile(cell)
		# Alternative 1 carries the brush's base orientation; high bits retain
		# the painter's additional flip/transpose operations.
		if source > 0 and source < 4 and (alternative & 4095) == 0:
			set_cell(cell, source, get_cell_atlas_coords(cell), alternative | 1)


func _collect_mounting_layers(node: Node, result: Array[TileMapLayer]) -> void:
	if node is TileMapLayer and not node is PaintedSpikeLayer:
		var layer := node as TileMapLayer
		if layer.enabled and layer.is_visible_in_tree() and layer.tile_set != null:
			result.append(layer)
	for child in node.get_children():
		_collect_mounting_layers(child, result)


func _orient_to_surface(cell: Vector2i, surfaces: Array[TileMapLayer]) -> void:
	var current := _cell_direction(cell)
	var directions: Array[Vector2i] = [current]
	for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if direction != current:
			directions.append(direction)
	var best := current
	var best_score := 0
	for direction in directions:
		var probe := to_global(map_to_local(cell) - Vector2(direction * tile_set.tile_size))
		for layer in surfaces:
			var data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(probe)))
			if data == null:
				continue
			var score := 0
			if layer is PaintedColorLayer:
				score = 3 if layer.affiliation == affiliation else 1
			elif layer.collision_enabled:
				for index in range(layer.tile_set.get_physics_layers_count()):
					if data.get_collision_polygons_count(index) > 0:
						score = 2
			if score > best_score:
				best_score = score
				best = direction
	# Floating kill rows retain their authored direction. Ambiguous corners retain
	# their existing facing when equally supported, avoiding oscillation.
	if best_score == 0 or best == current:
		return
	var source: int = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].find(best)
	if not tile_set.has_source(source):
		return
	set_cell(cell, source, Vector2i.ZERO, 0 if source == 0 else 1)


func refresh_attached_colors() -> void:
	if Engine.is_editor_hint() or not is_inside_tree() or _gradient_refresh_queued:
		return
	_gradient_refresh_queued = true
	call_deferred("_refresh_gradient_materials")


func _refresh_gradient_materials() -> void:
	_gradient_refresh_queued = false
	if not is_inside_tree():
		return
	get_tree().call_group("painted_color_regions", "refresh_spike_corners")
	_gradient_materials.clear()
	if tile_set == null or not _uses_authored_colors() or not match_block_gradient:
		_notify_gradient_visuals()
		return
	var cells := Rect2(get_used_rect())
	var tile := Vector2(tile_set.tile_size)
	var area := global_transform * Rect2(cells.position * tile, cells.size * tile).grow(tile.x)
	var regions: Array[PaintedColorRegion] = []
	for region in get_tree().get_nodes_in_group("painted_color_regions"):
		# Only blocks of this color that these spikes could be standing on.
		if (
			region is PaintedColorRegion
			and region.affiliation == affiliation
			and area.intersects(region.global_transform * region.bounds)
		):
			regions.append(region)
	if regions.is_empty():
		_notify_gradient_visuals()
		return
	for cell in get_used_cells():
		var facing := Vector2(_cell_direction(cell))
		var half := Vector2(tile_set.tile_size) * 0.5
		var base := map_to_local(cell) - facing * half
		var world_base := to_global(base)
		var world_probe := to_global(base - facing * 0.5)
		for region in regions:
			var gradient: Dictionary = region.gradient_attachment(world_base, world_probe)
			if gradient.is_empty():
				continue
			var effect := ShaderMaterial.new()
			effect.shader = BODY_GRADIENT
			effect.set_shader_parameter(
				"body_key",
				tile_set.get_meta("body_key", Vector3(242.0 / 255.0, 171.0 / 255.0, 55.0 / 255.0))
			)
			effect.set_shader_parameter("top_color", gradient.top)
			effect.set_shader_parameter("bottom_color", gradient.bottom)
			effect.set_shader_parameter("attachment_gradient", gradient.amount)
			_gradient_materials[cell] = effect
			break
	_notify_gradient_visuals()


func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
	return (
		not Engine.is_editor_hint()
		and DisplayServer.get_name() != "headless"
		and _gradient_materials.has(coords)
	)


func _tile_data_runtime_update(coords: Vector2i, tile_data: TileData) -> void:
	if _gradient_materials.has(coords):
		tile_data.material = _gradient_materials[coords]


func _notify_gradient_visuals() -> void:
	# Dedicated/headless runs have no tile renderer or material storage.
	if DisplayServer.get_name() != "headless":
		notify_runtime_tile_data_update()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		for region in get_tree().get_nodes_in_group("painted_color_regions"):
			region.call_deferred("refresh_spike_corners")
