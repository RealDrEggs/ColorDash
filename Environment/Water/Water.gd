@tool
extends Area2D
## Drag into a room, place its top-left corner, then edit Size on the root.

const SHADER := preload("res://Environment/Water/Water.gdshader")
const SURFACE := preload("res://Environment/Tiles/Adve/tiles.png")
@export var size := Vector2(160,64):
	set(value):
		size = value.max(Vector2(8,8))
		_update_geometry()
@export_group("Appearance")
@export_range(0.0,3.0,0.05) var refraction_strength: float = 0.65
@export_range(0.0,1.0,0.05) var reflection_strength: float = 0.35
@export_range(1.0,160.0,1.0) var reflection_depth: float = 40.0
@export_range(0.0,3.0,0.1) var wave_strength: float = 0.8
@export var water_color := Color("003847")
var _material: ShaderMaterial
var _time := 0.0
var _ripples: Array[Vector4] = []
var _shown_color := ColorState.PlayerColor.RED

func _enter_tree() -> void:
	add_to_group(&"water_regions")

func _ready() -> void:
	# Follow camera pans while gameplay is paused, but freeze the water animation.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("surface_texture",SURFACE)
	$Body.material = _material
	_update_geometry()
	set_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_follow_player_color()
	$BackBufferCopy.visible = not Engine.is_editor_hint()
	$Body.visible = not Engine.is_editor_hint()

# Follow a swap from its start, so the surface does not wait for a block ejection.
func _follow_player_color() -> void:
	var system := ColorSystemRoot.instance
	var state := system.color_state
	var show_current := func(_color: int) -> void: _shown_color = state.current_color
	_shown_color = state.current_color
	state.initial_color_set.connect(show_current)
	system.color_transaction_started.connect(func(_old: int, new: int) -> void: _shown_color = new)
	system.color_transaction_finished.connect(show_current)
	system.color_transaction_failed.connect(show_current)

func _update_geometry() -> void:
	queue_redraw()
	if not is_node_ready():
		return
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	$CollisionShape2D.shape = rectangle
	$CollisionShape2D.position = size * 0.5
	$Body.polygon = PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])

func _draw() -> void:
	if Engine.is_editor_hint():
		draw_rect(Rect2(Vector2.ZERO,size),Color(0.0,0.5,0.65,0.35))
		draw_rect(Rect2(Vector2.ZERO,size),Color("72f8ff"),false)
		draw_line(Vector2.ZERO,Vector2(size.x,0),Color("72f8ff"),2.0)

func _process(delta: float) -> void:
	var animation_delta := 0.0 if get_tree().paused else delta
	_time += animation_delta
	var transform := get_global_transform_with_canvas()
	var viewport_size := get_viewport_rect().size
	_material.set_shader_parameter("surface_screen_y",(transform * Vector2.ZERO).y / maxf(viewport_size.y,1.0))
	_material.set_shader_parameter("screen_scale",transform.y.length())
	_material.set_shader_parameter("water_time",_time)
	_material.set_shader_parameter("refraction_strength",refraction_strength)
	_material.set_shader_parameter("reflection_strength",reflection_strength)
	_material.set_shader_parameter("reflection_depth",reflection_depth)
	_material.set_shader_parameter("wave_strength",wave_strength)
	_material.set_shader_parameter("water_color",water_color)
	var orange := _shown_color == ColorState.PlayerColor.RED
	_material.set_shader_parameter("orange_surface",orange)
	_material.set_shader_parameter("surface_color",Color("f2ab37") if orange else Color("72f8ff"))
	for i in range(_ripples.size()-1,-1,-1):
		_ripples[i].y += animation_delta
		if _ripples[i].y > 3.0:
			_ripples.remove_at(i)
	for i in 4:
		_material.set_shader_parameter("ripple_"+str(i),_ripples[i] if i < _ripples.size() else Vector4(-1000,10,0,0))

func splash_at(world_point: Vector2, strength: float = 1.0) -> void:
	_ripples.push_front(Vector4(to_local(world_point).x,0,clampf(strength,0.0,2.0),0))
	if _ripples.size() > 4:
		_ripples.resize(4)

func player_rect(player: PlayerRoot, offset: Vector2 = Vector2.ZERO) -> Rect2:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	var transform := global_transform.affine_inverse() * collider.global_transform
	transform.origin += global_transform.basis_xform_inv(offset)
	return transform * collider.shape.get_rect()

func overlaps_player(player: PlayerRoot, offset: Vector2 = Vector2.ZERO) -> bool:
	return Rect2(Vector2.ZERO,size).intersects(player_rect(player,offset))

func horizontal_overlap(player: PlayerRoot) -> bool:
	var rect := player_rect(player)
	return rect.end.x > 0.0 and rect.position.x < size.x
