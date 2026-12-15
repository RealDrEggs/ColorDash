extends TileMapLayer
class_name FallingBlocks
## FallingBlocks: paint tiles, and every connected shape becomes one solid block
## that shakes when the player touches it, then drops.
##
## Tiles that share an edge fall together. Leave a gap, or use a second
## FallingBlocks layer, to make them fall separately. The settings below apply
## to the whole layer, so use one layer per feel.
##
## Blocks come back when the player respawns, or after Respawn Time if it is set.

@export_group("Falling")
## Shake before it drops (s).
@export_range(0.0, 3.0, 0.05, "suffix:s") var fall_delay: float = 0.5
## How quickly it speeds up (px/s²).
@export_range(10.0, 2000.0, 10.0) var fall_gravity: float = 300.0
## Top speed (px/s).
@export_range(10.0, 1000.0, 10.0) var max_fall_speed: float = 250.0
## Falling for this long without landing removes it (s).
@export_range(0.5, 30.0, 0.5, "suffix:s") var despawn_after_falling: float = 10.0
## Comes back this long after it starts falling (s). 0 = only on player respawn.
@export_range(0.0, 10.0, 0.1, "suffix:s") var respawn_time: float = 0.0

@export_group("Touch")
## On: bumping its side sets it off too. Off: only standing on it or climbing it.
@export var side_touch: bool = true

@export_group("Shake")
@export_range(0.0, 4.0, 0.5, "suffix:px") var shake_amount: float = 1.0
@export_range(0.0, 100.0, 1.0) var shake_speed: float = 35.0


func _ready() -> void:
	var waiting := {}
	for cell in get_used_cells():
		waiting[cell] = true
	while not waiting.is_empty():
		_build_block(_take_group(waiting))
	# The blocks own the tiles from here on.
	clear()


func _take_group(waiting: Dictionary) -> Array[Vector2i]:
	var first: Vector2i = waiting.keys()[0]
	var group: Array[Vector2i] = [first]
	waiting.erase(first)
	var index := 0
	while index < group.size():
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := group[index] + side
			if waiting.erase(next):
				group.append(next)
		index += 1
	return group


func _build_block(cells: Array[Vector2i]) -> void:
	var art := TileMapLayer.new()
	art.tile_set = tile_set
	art.collision_enabled = false
	for cell in cells:
		art.set_cell(
			cell, get_cell_source_id(cell), get_cell_atlas_coords(cell), get_cell_alternative_tile(cell)
		)
	var block := FallingBlock.new()
	block.setup(self, art, _merge_rects(cells))
	add_child(block)


## Cover the shape with as few boxes as is easy, so there are few seams.
func _merge_rects(cells: Array[Vector2i]) -> Array[Rect2]:
	var left := {}
	for cell in cells:
		left[cell] = true
	var ordered := cells.duplicate()
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	var tile := Vector2(tile_set.tile_size)
	var rects: Array[Rect2] = []
	for cell: Vector2i in ordered:
		if not left.has(cell):
			continue
		var width := 1
		while left.has(cell + Vector2i(width, 0)):
			width += 1
		var height := 1
		while range(width).all(func(x: int) -> bool: return left.has(cell + Vector2i(x, height))):
			height += 1
		for y in height:
			for x in width:
				left.erase(cell + Vector2i(x, y))
		rects.append(Rect2(Vector2(cell) * tile, Vector2(width, height) * tile))
	return rects
