@tool
extends "res://Environment/Tiles/TemporaryPlatforms/TemporaryPlatforms.gd"
## Paint the row normally. Runtime copies repeat the authored pattern endlessly.

const MOVING_TILE := preload("res://Environment/Tiles/TemporaryPlatforms/LoopingTemporaryTile.gd")
const TILE_VISUAL := preload("res://Environment/Tiles/TemporaryPlatforms/TemporaryPlatforms.tscn")
@export_group("Horizontal Loop")
@export_range(0.0,300.0,1.0,"or_greater","suffix:px/s") var move_speed: float = 24.0
@export_enum("Left", "Right") var direction: int = 0
@export var loop_left: float = 0.0
@export_range(8.0,4096.0,8.0,"or_greater","suffix:px") var loop_width: float = 320.0
var _travel := 0.0
var _tiles: Array[AnimatableBody2D] = []

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	process_physics_priority = -120
	var definitions: Array[Dictionary] = []
	for cell in get_used_cells():
		definitions.append({"cell":cell,"source":get_cell_source_id(cell),"atlas":get_cell_atlas_coords(cell),"alternative":get_cell_alternative_tile(cell)})
	# Keep the editable tile map as authoring data; bodies own runtime collision.
	clear()
	collision_enabled = false
	for definition in definitions:
		for copy in 2:
			var body := AnimatableBody2D.new()
			body.set_script(MOVING_TILE)
			body.home = map_to_local(definition.cell) - Vector2(tile_set.tile_size)*0.5
			body.copy_offset = float(copy)*loop_width
			body.tile_size = Vector2(tile_set.tile_size)
			body.name = "MovingTile_%s_%s_%s" % [definition.cell.x,definition.cell.y,copy]
			body.position = Vector2(_loop_x(body.home.x+body.copy_offset),body.home.y)
			var visual := TILE_VISUAL.instantiate()
			visual.name = "TemporaryTile"
			visual.tile_set = tile_set
			visual.collision_enabled = false
			visual.clear()
			visual.set_cell(Vector2i.ZERO,definition.source,definition.atlas,definition.alternative)
			visual.warning_time = warning_time
			visual.respawn_time = respawn_time
			visual.shake_frequency = shake_frequency
			visual.process_physics_priority = 10
			body.add_child(visual)
			add_child(body)
			_tiles.append(body)
			body.place(body.position,loop_left,loop_width)

func _loop_x(value: float) -> float:
	var width := maxf(loop_width,8.0)
	return fposmod(value-loop_left+width,width*2.0)+loop_left-width

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var velocity := maxf(move_speed,0.0) * (-1.0 if direction == 0 else 1.0)
	_travel = fposmod(_travel+velocity*delta,maxf(loop_width,8.0)*2.0)
	var player := PlayerLocator.get_player()
	var player_at := to_local(player.global_position) if player != null else Vector2.INF
	for body in _tiles:
		var next := Vector2(_loop_x(body.home.x+body.copy_offset+_travel),body.home.y)
		body.place(next,loop_left,loop_width,next.distance_squared_to(player_at) < 4096.0)

func _reset(_player: Node = null) -> void:
	# Each tile's normal TemporaryPlatforms child handles its own reset.
	pass
