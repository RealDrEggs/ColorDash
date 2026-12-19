@tool
extends TileMapLayer
## End braces appear only where a plank meets a solid tile, including another layer.

const CUTOUT := preload("res://Environment/Tiles/OneWayPlatforms/PlankCutout.gdshader")


## The water reflection's copy must hide the same braces as the real planks.
class ReflectionCopy:
	extends TileMapLayer
	var planks: TileMapLayer

	func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
		return planks._use_tile_data_runtime_update(coords)

	func _tile_data_runtime_update(coords: Vector2i, data: TileData) -> void:
		planks._tile_data_runtime_update(coords, data)


var _caps: Array[ShaderMaterial] = []
var _support_states: Dictionary = {}
var _queued := false
var _refresh_time := 0.0
var _water_reflection_copy: ReflectionCopy
var _has_one_way_caps := false

func _ready() -> void:
	# Most terrain instances contain no one-way planks.  Do not make every
	# terrain tilemap scan the whole room just to discover that fact.
	_has_one_way_caps = _contains_one_way_caps()
	_create_water_reflection_copy_if_needed.call_deferred()
	if not _has_one_way_caps:
		return
	for hidden in [true, false]:
		var cap := ShaderMaterial.new()
		cap.shader = CUTOUT
		cap.set_shader_parameter("hide_support", hidden)
		_caps.append(cap)
	# These updates are only needed while painting levels in the editor. Runtime
	# rooms are static, so polling every terrain every 0.1 seconds was wasted work.
	if Engine.is_editor_hint():
		get_tree().node_added.connect(_on_node_added)
	_queue_update()


func _contains_one_way_caps() -> bool:
	for coords in get_used_cells():
		if _is_cap(coords):
			return true
	return false


func _create_water_reflection_copy_if_needed() -> void:
	# Water's screen-texture shader needs terrain drawn before the water pass to
	# reflect it. The real terrain remains above water; this visual-only copy is
	# the lower reflection source and has no collision or gameplay behaviour.
	# Only make it in a room that actually has a Water node.
	if Engine.is_editor_hint() or _water_reflection_copy != null or tile_set == null:
		return
	var has_water := false
	for water in get_tree().get_nodes_in_group("water_regions"):
		if water.get_parent() == get_parent():
			has_water = true
			break
	if not has_water:
		return
	_water_reflection_copy = ReflectionCopy.new()
	_water_reflection_copy.planks = self
	_water_reflection_copy.name = "WaterReflectionTerrain"
	_water_reflection_copy.texture_filter = texture_filter
	_water_reflection_copy.tile_set = tile_set
	_water_reflection_copy.tile_map_data = tile_map_data
	_water_reflection_copy.collision_enabled = false
	_water_reflection_copy.z_index = 0
	_water_reflection_copy.z_as_relative = false
	_water_reflection_copy.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_water_reflection_copy)
	move_child(_water_reflection_copy, 0)

func _process(delta: float) -> void:
	# set_cell/erase_cell do not emit TileMapLayer.changed. Poll gently so
	# painting, erasing, and moving adjacent layers update in the editor too.
	# Never poll during play: completed rooms do not mutate their terrain.
	if not Engine.is_editor_hint() or not _has_one_way_caps:
		return
	_refresh_time -= delta
	if _refresh_time <= 0.0:
		_refresh_time = 0.1
		_queue_update()

func _on_node_added(node: Node) -> void:
	if _has_one_way_caps and node is TileMapLayer:
		_queue_update()

func _queue_update() -> void:
	if not _has_one_way_caps or _queued or not is_inside_tree():
		return
	_queued = true
	_refresh_supports.call_deferred()

func _is_cap(coords: Vector2i) -> bool:
	if tile_set == null:
		return false
	var id := get_cell_source_id(coords)
	if id < 0:
		return false
	var source := tile_set.get_source(id)
	var atlas := get_cell_atlas_coords(coords)
	return source.resource_name == "One-way wooden planks" and atlas.y == 0 and atlas.x in [0, 4]

func _refresh_supports() -> void:
	_queued = false
	if not is_inside_tree():
		return
	var scene: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if scene == null:
		scene = get_tree().root
	var layers := scene.find_children("*", "TileMapLayer", true, false)
	if scene is TileMapLayer:
		layers.append(scene)
	for layer in layers:
		if not layer.changed.is_connected(_queue_update):
			layer.changed.connect(_queue_update)
		if not layer.item_rect_changed.is_connected(_queue_update):
			layer.item_rect_changed.connect(_queue_update)
	var next := {}
	for coords in get_used_cells():
		if not _is_cap(coords):
			continue
		var direction := Vector2i.LEFT if get_cell_atlas_coords(coords).x == 0 else Vector2i.RIGHT
		var point := to_global(map_to_local(coords + direction))
		next[coords] = _has_solid_tile(point, layers)
	if next != _support_states:
		_support_states = next
		notify_runtime_tile_data_update()
		if _water_reflection_copy != null:
			_water_reflection_copy.notify_runtime_tile_data_update()

func _has_solid_tile(point: Vector2, layers: Array[Node]) -> bool:
	for node in layers:
		var layer := node as TileMapLayer
		if not layer.enabled or not layer.collision_enabled or layer.tile_set == null:
			continue
		if layer.tile_set.get_physics_layers_count() == 0:
			continue
		if (layer.tile_set.get_physics_layer_collision_layer(0) & 2) == 0:
			continue
		var data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(point)))
		if data == null:
			continue
		for polygon in data.get_collision_polygons_count(0):
			if not data.is_collision_polygon_one_way(0, polygon):
				return true
	return false

func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
	return not _caps.is_empty() and _is_cap(coords)

func _tile_data_runtime_update(coords: Vector2i, data: TileData) -> void:
	data.material = _caps[1 if _support_states.get(coords, false) else 0]
