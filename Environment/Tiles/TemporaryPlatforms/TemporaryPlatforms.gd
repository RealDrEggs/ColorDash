@tool
extends TileMapLayer
## Every tile has its own contact timer, crumble and respawn cycle.
## Visual shake never moves collision.
@export_range(0.05, 2.0) var warning_time := 0.5
@export_range(0.1, 10.0) var respawn_time := 2.0
@export_range(0.0, 10.0) var shake_frequency := 4.0
# Retain old scene overrides without exposing an unused control.
@export_storage var tile_stagger := 0.025
var _active: Dictionary = {}


func _ready() -> void:
	physics_quadrant_size = 1
	if not Engine.is_editor_hint():
		add_to_group("temporary_platforms")
		PlayerEvents.player_respawned.connect(_reset)


func trigger(cell: Vector2i) -> void:
	if _active.has(cell):
		_active[cell].touching = true
		return
	if get_cell_source_id(cell) < 0:
		return
	_active[cell] = {
		"time": 0.0,
		"touching": true,
		"hidden": false,
		"source": get_cell_source_id(cell),
		"atlas": get_cell_atlas_coords(cell),
		"alternative": get_cell_alternative_tile(cell),
	}
	notify_runtime_tile_data_update()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player := PlayerLocator.get_player()
	if _active.is_empty() and (player == null or _is_far_from(player)):
		return
	for state in _active.values():
		state.touching = false
	if player != null and not player.is_queued_for_deletion() and not player.get_death().is_dead:
		_trigger_contacts(player)
	if _active.is_empty():
		return
	for cell in _active.keys():
		var state: Dictionary = _active[cell]
		if not state.hidden and not state.touching:
			_active.erase(cell)
			continue
		state.time += delta
		if state.time >= warning_time and not state.hidden:
			state.hidden = true
			# Remove the real cell so rendering and collision disappear together.
			erase_cell(cell)
		if state.time >= warning_time + respawn_time and not _occupied(cell):
			_restore_cell(cell, state)
			_active.erase(cell)
	notify_runtime_tile_data_update()
	queue_redraw()


## Too far for any of these tiles to be touched, so there is nothing to do.
func _is_far_from(player: PlayerRoot) -> bool:
	var tiles := Rect2(get_used_rect())
	var tile_size := Vector2(tile_set.tile_size)
	var area := Rect2(tiles.position * tile_size, tiles.size * tile_size).grow(64.0)
	return not area.has_point(to_local(player.global_position))


func _trigger_contacts(player: PlayerRoot) -> void:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	var shape := collider.shape as RectangleShape2D
	var body := (
		global_transform.affine_inverse()
		* (collider.global_transform * Rect2(-shape.size * 0.5, shape.size))
	)
	var nearby := body.grow(1.0)
	var first := local_to_map(nearby.position)
	var last := local_to_map(nearby.end)
	var half := Vector2(tile_set.tile_size) * 0.5
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if get_cell_source_id(cell) < 0:
				continue
			var tile := Rect2(map_to_local(cell) - half, half * 2.0)
			var horizontal_overlap := (
				minf(body.end.x, tile.end.x) - maxf(body.position.x, tile.position.x)
			)
			var vertical_overlap := (
				minf(body.end.y, tile.end.y) - maxf(body.position.y, tile.position.y)
			)
			var on_top := horizontal_overlap > 0.01 and absf(body.end.y - tile.position.y) <= 1.0
			var on_side := (
				vertical_overlap > 0.01
				and (
					absf(body.end.x - tile.position.x) <= 1.0
					or absf(body.position.x - tile.end.x) <= 1.0
				)
			)
			# Only tiles actually underfoot or against the player's side are affected.
			if on_top or on_side:
				trigger(cell)


func _occupied(cell: Vector2i) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(8, 8) * global_scale.abs()
	query.shape = box
	query.transform = Transform2D(global_rotation, to_global(map_to_local(cell)))
	query.collision_mask = 1
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _use_tile_data_runtime_update(coords: Vector2i) -> bool:
	return _active.has(coords) and not _active[coords].hidden


func _tile_data_runtime_update(coords: Vector2i, data: TileData) -> void:
	var state: Dictionary = _active[coords]
	if state.time >= 0 and shake_frequency > 0:
		# Brief one-pixel nudges, with long rests; never oscillate two pixels.
		var phase := fposmod(state.time * shake_frequency + coords.x * 0.13, 1.0)
		if phase < 0.2:
			data.texture_origin.y += 1


func _draw() -> void:
	for cell in _active:
		if _active[cell].hidden:
			draw_rect(
				Rect2(map_to_local(cell) - Vector2(4, 4), Vector2(8, 8)),
				Color("7c88a1"),
				false,
				1.0
			)


func _restore_cell(cell: Vector2i, state: Dictionary) -> void:
	# Recreate native TileMap physics from the unchanged atlas collider.
	set_cell(cell, state.source, state.atlas, state.alternative)


func _reset(_player: Node = null) -> void:
	for cell in _active:
		if _active[cell].hidden:
			_restore_cell(cell, _active[cell])
	_active.clear()
	notify_runtime_tile_data_update()
	queue_redraw()
