extends AnimatableBody2D
## A single moving solid, reusing the standard temporary tile's feedback/timers.

var home := Vector2.ZERO
var copy_offset := 0.0
var tile_size := Vector2(8,8)
var _in_lane := true
var _shape: CollisionShape2D
var _visual: TileMapLayer

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 2
	collision_mask = 0
	process_physics_priority = 20
	_visual = $TemporaryTile
	_shape = CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = tile_size
	_shape.shape = rectangle
	_shape.position = tile_size * 0.5
	add_child(_shape)

func place(next: Vector2, left: float, width: float, player_near := true) -> void:
	# Wrapping happens off the playable strip. Never teleport a rider with it.
	if absf(next.x-position.x) > maxf(width,8.0):
		var player := PlayerLocator.get_player()
		if player != null and player.movement.player_platform.support == self:
			player.movement.player_platform.reset()
	position = next
	var active := next.x+tile_size.x > left and next.x < left+width
	if _in_lane and not active and is_instance_valid(_visual):
		_visual._reset()
	_in_lane = active
	visible = active
	if is_instance_valid(_visual):
		# A tile only has work to do while it is crumbling or the player can touch it.
		var crumbling: bool = not _visual._active.is_empty()
		_visual.set_physics_process(active and (player_near or crumbling))
		set_physics_process(crumbling)
	_sync_collision()

func _physics_process(_delta: float) -> void:
	_sync_collision()

func _sync_collision() -> void:
	if not is_instance_valid(_shape) or not is_instance_valid(_visual):
		return
	var solid := _in_lane and _visual.get_cell_source_id(Vector2i.ZERO) >= 0
	var layer := 2 if solid else 0
	if collision_layer != layer:
		collision_layer = layer
	if _shape.disabled == solid:
		_shape.disabled = not solid
