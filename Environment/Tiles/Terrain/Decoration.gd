extends TileMapLayer
## Keeps decoration from covering the player.
##
## Decoration has to stay in front of the ground it is painted on, but the ground is
## drawn in front of the player. So when the level starts, every decoration tile that
## hangs in open space moves to a copy of this layer that is drawn behind the player.

## Below the player (10), above color blocks, spikes and lava.
const BEHIND_PLAYER := 7


func _ready() -> void:
	var ground := get_parent() as TileMapLayer
	if ground == null:
		return
	var behind := TileMapLayer.new()
	behind.name = "DecorationBehindPlayer"
	behind.tile_set = tile_set
	behind.transform = transform
	behind.texture_filter = texture_filter
	behind.material = material
	behind.modulate = modulate
	behind.self_modulate = self_modulate
	behind.visible = visible
	behind.collision_enabled = false
	behind.z_index = BEHIND_PLAYER
	behind.z_as_relative = false
	for cell in get_used_cells():
		var on_ground := ground.local_to_map(ground.to_local(to_global(map_to_local(cell))))
		if ground.get_cell_source_id(on_ground) >= 0:
			continue
		behind.set_cell(
			cell, get_cell_source_id(cell), get_cell_atlas_coords(cell), get_cell_alternative_tile(cell)
		)
		erase_cell(cell)
	ground.add_child.call_deferred(behind)
