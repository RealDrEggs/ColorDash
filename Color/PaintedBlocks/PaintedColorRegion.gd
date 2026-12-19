extends StaticBody2D
class_name PaintedColorRegion

signal active_changed(is_active: bool)
signal activation_overlap(player: PlayerRoot)

var affiliation: int = ColorState.Affiliation.RED
var inactive_opacity: float = 0.2
var is_active: bool = true
var rectangles: Array[Rect2] = []
var collision_shapes: Array[CollisionShape2D] = []
var color_system: ColorSystemRoot
var bounds := Rect2() ## Around all the rectangles.
var surface_material: ShaderMaterial
var _corners_queued := false


func configure(rects: Array[Rect2], color_id: int, opacity: float) -> void:
	affiliation = color_id
	inactive_opacity = opacity
	rectangles = rects
	collision_layer = 2
	collision_mask = 0
	for rectangle in rectangles:
		var collider := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = rectangle.size
		collider.shape = shape
		collider.position = rectangle.get_center()
		add_child(collider)
		collision_shapes.append(collider)
	_build_visual()


func _ready() -> void:
	add_to_group("painted_color_regions")
	get_tree().call_group("spike_gradient_layers", "refresh_attached_colors")
	color_system = ColorSystemRoot.instance
	if color_system != null:
		color_system.register_reactive(self)


func _exit_tree() -> void:
	get_tree().call_group("spike_gradient_layers", "refresh_attached_colors")
	if is_instance_valid(color_system):
		color_system.unregister_reactive(self)


func should_be_active(player_color: int) -> bool:
	return affiliation == player_color


func begin_activation() -> void:
	# Preview the incoming color, but keep its collision off until ejection finishes.
	_set_visual(true)


func complete_activation() -> void:
	set_active_immediate(true)


func deactivate() -> void:
	set_active_immediate(false)


func set_active_immediate(active: bool) -> void:
	var changed := is_active != active
	is_active = active
	_set_visual(active)
	for collider in collision_shapes:
		collider.set_deferred("disabled", not active)
	if changed:
		active_changed.emit(active)


func notify_activation_overlap(player: PlayerRoot) -> void:
	activation_overlap.emit(player)


func has_solid_collision() -> bool:
	return not collision_shapes.is_empty()


func get_collision_shapes() -> Array[CollisionShape2D]:
	return collision_shapes


func _set_visual(active: bool) -> void:
	modulate.a = 1.0 if active else inactive_opacity


func _build_visual() -> void:
	if rectangles.is_empty():
		return
	bounds = rectangles[0]
	for rectangle in rectangles:
		bounds = bounds.merge(rectangle)
	var preset: ShaderMaterial = (
		preload("res://Color/PaintedBlocks/YellowBlockMaterial.tres")
		if affiliation == ColorState.Affiliation.RED
		else preload("res://Color/PaintedBlocks/BlueBlockMaterial.tres")
	)
	var surface := ColorRect.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.position = bounds.position - Vector2.ONE
	surface.size = bounds.size + Vector2(2, 2)
	var effect := preset.duplicate() as ShaderMaterial
	effect.set_shader_parameter("content_size", bounds.size)
	if rectangles.size() > 1:
		var distance := _make_distance_texture(bounds)
		effect.set_shader_parameter("use_shape_distance", true)
		effect.set_shader_parameter("shape_distance", distance)
		effect.set_shader_parameter("distance_size", Vector2(distance.get_size()))
	surface.material = effect
	surface_material = effect
	add_child(surface)


func _make_distance_texture(area: Rect2) -> ImageTexture:
	# Build once when painted cells change. Two chamfer passes keep cost linear
	# in island area; no texture work happens during movement or color swaps.
	# Written out longhand because it runs for every pixel while a level starts.
	const PAD := 4
	const FAR := 100000.0
	var size := Vector2i(area.size) + Vector2i(PAD * 2, PAD * 2)
	# One spare pixel all around, so neighbors never need a range check.
	var row := size.x + 2
	var inside := PackedByteArray()
	inside.resize(row * (size.y + 2))
	for rectangle in rectangles:
		var corner := Vector2i(rectangle.position - area.position) + Vector2i(PAD + 1, PAD + 1)
		for y in range(corner.y, corner.y + int(rectangle.size.y)):
			for x in range(corner.x, corner.x + int(rectangle.size.x)):
				inside[y * row + x] = 1
	var distance := PackedFloat32Array()
	distance.resize(inside.size())
	distance.fill(FAR)
	for y in range(1, size.y + 1):
		for index in range(y * row + 1, y * row + 1 + size.x):
			var here := inside[index]
			if (
				here != inside[index - 1]
				or here != inside[index + 1]
				or here != inside[index - row]
				or here != inside[index + row]
			):
				distance[index] = 0.5
	var diagonal := Vector2.ONE.length()
	for step: int in [1, -1]:
		var first := row + 1 if step == 1 else size.y * row + size.x
		for y in size.y:
			var index := first + y * row * step
			for x in size.x:
				var best := distance[index]
				if best > 0.5:
					var above := index - row * step
					best = minf(best, distance[index - step] + 1.0)
					best = minf(best, distance[above] + 1.0)
					best = minf(best, distance[above - step] + diagonal)
					best = minf(best, distance[above + step] + diagonal)
					distance[index] = best
				index += step
	var result := PackedFloat32Array()
	for y in range(1, size.y + 1):
		for index in range(y * row + 1, y * row + 1 + size.x):
			if inside[index]:
				distance[index] = -distance[index]
		result.append_array(distance.slice(y * row + 1, y * row + 1 + size.x))
	var image := Image.create_from_data(
		size.x, size.y, false, Image.FORMAT_RF, result.to_byte_array()
	)
	return ImageTexture.create_from_image(image)


func gradient_attachment(world_base: Vector2, world_probe: Vector2) -> Dictionary:
	var probe := to_local(world_probe)
	if not bounds.has_point(probe):
		return {}
	var contains := false
	for rectangle in rectangles:
		contains = contains or rectangle.has_point(probe)
	if not contains:
		return {}
	var surface := get_child(get_child_count() - 1) as ColorRect
	var effect := surface.material as ShaderMaterial
	return {
		"top": effect.get_shader_parameter("top_color"),
		"bottom": effect.get_shader_parameter("bottom_color"),
		"amount": clampf((to_local(world_base).y - bounds.position.y) / bounds.size.y, 0.0, 1.0)
	}


## Every spike layer asks for this when a level starts, so do it once for all of them.
func refresh_spike_corners() -> void:
	if _corners_queued:
		return
	_corners_queued = true
	_refresh_spike_corners_now.call_deferred()


func _refresh_spike_corners_now() -> void:
	_corners_queued = false
	if not is_inside_tree() or rectangles.is_empty():
		return
	var corners := [
		bounds.position,
		Vector2(bounds.end.x, bounds.position.y),
		Vector2(bounds.position.x, bounds.end.y),
		bounds.end
	]
	var pins := Vector4.ZERO
	for layer in get_tree().get_nodes_in_group("spike_gradient_layers"):
		if not layer is PaintedSpikeLayer or layer.tile_set == null:
			continue
		if layer.affiliation != affiliation or not layer.enabled or not layer.is_visible_in_tree():
			continue
		var cells := Rect2(layer.get_used_rect())
		var tile := Vector2(layer.tile_set.tile_size)
		var area: Rect2 = Rect2(cells.position * tile, cells.size * tile).grow(tile.x)
		if not (layer.global_transform * area).intersects(global_transform * bounds):
			continue
		for cell in layer.get_used_cells():
			var facing := Vector2(layer._cell_direction(cell))
			var base: Vector2 = (
				layer.map_to_local(cell) - facing * Vector2(layer.tile_set.tile_size) * 0.5
			)
			var probe := to_local(layer.to_global(base - facing * 0.5))
			var attached := false
			for rectangle in rectangles:
				attached = attached or rectangle.has_point(probe)
			if not attached:
				continue
			var local_base := to_local(layer.to_global(base))
			# One tile plus the rounded corner: distant spikes leave corners free.
			var reach := float(maxi(layer.tile_set.tile_size.x, layer.tile_set.tile_size.y)) + 4.0
			for index in range(4):
				if local_base.distance_to(corners[index]) <= reach:
					pins[index] = 1.0
	surface_material.set_shader_parameter("pinned_corners", pins)
