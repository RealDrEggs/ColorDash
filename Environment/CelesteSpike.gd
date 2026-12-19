extends EnvironmentBody
class_name CelesteSpike


# All of this body's strips in one box, to rule out far-away spikes quickly.
var _strip_bounds := Rect2()


# Celeste/Spikes.cs: a non-solid 3 px strip at the mounting surface.
# The old authored polygons are retained as strip bounds, never as solids.
func _ready() -> void:
	hostile = true
	collision_layer = 0
	collision_mask = 0
	super._ready()
	_set_collision_active(false)
	add_to_group("spike_hazards")
	# Only re-check overlaps while a body is actually inside.
	set_physics_process(false)


func _set_collision_active(_active: bool) -> void:
	for polygon in collision_polygons:
		polygon.set_deferred("disabled", true)


func get_collision_polygons() -> Array[CollisionPolygon2D]:
	# Spikes never act as solids for movement or color ejection.
	return []


func _create_hazard_area() -> void:
	_hazard_area = Area2D.new()
	_hazard_area.name = "SpikeHazard"
	_hazard_area.collision_layer = 0
	_hazard_area.collision_mask = 1
	add_child(_hazard_area)
	for source in collision_polygons:
		if source.polygon.is_empty():
			continue
		var bounds := Rect2(source.transform * source.polygon[0], Vector2.ZERO)
		for point in source.polygon:
			bounds = bounds.expand(source.transform * point)
		var thickness := 3.0 / maxf(global_transform.y.length(), 0.001)
		bounds.position.y = bounds.end.y - thickness
		bounds.size.y = thickness
		_strip_bounds = (
			_strip_bounds.merge(bounds) if not _hazard_collision_polygons.is_empty() else bounds
		)
		_create_hazard_polygon(
			PackedVector2Array(
				[
					bounds.position,
					Vector2(bounds.end.x, bounds.position.y),
					bounds.end,
					Vector2(bounds.position.x, bounds.end.y)
				]
			),
			Transform2D.IDENTITY
		)
	_hazard_area.body_entered.connect(_on_hazard_body_entered)
	_hazard_area.body_entered.connect(_on_body_count_changed)
	_hazard_area.body_exited.connect(_on_body_count_changed)


func _on_body_count_changed(_body: Node2D) -> void:
	set_physics_process(_hazard_area.monitoring and _hazard_area.has_overlapping_bodies())


static func player_rect(player: PlayerRoot, hurtbox: bool) -> Rect2:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	var shape := collider.shape as RectangleShape2D
	var rect := Rect2(-shape.size * 0.5, shape.size)
	if hurtbox:
		# Normal: 8x9 at (-4,-11); duck: 8x4 at (-4,-6).
		rect.size.y = maxf(0.0, rect.size.y - 2.0)
	return collider.global_transform * rect


func facing_direction() -> Vector2:
	# Spike facings are cardinal. Rotation matrices retain tiny off-axis values;
	# those must not turn vertical falling into "moving away" from a wall spike.
	var axis := global_transform.basis_xform(Vector2.UP)
	if absf(axis.x) > absf(axis.y):
		return Vector2(signf(axis.x), 0.0)
	return Vector2(0.0, signf(axis.y))


func would_kill(player: PlayerRoot, forced_contact := false) -> bool:
	if not hostile or not is_active or player == null or player.movement == null:
		return false
	var state := player.movement.movement_state
	if state == null:
		return false
	var facing := facing_direction()
	# Inclusive zero, no epsilon, and actual player Speed (not input or carry).
	if not forced_contact and state.Speed.dot(facing) > 0.0:
		return false
	var hurt := player_rect(player, true)
	var feet := player_rect(player, false).end.y
	for polygon in _hazard_collision_polygons:
		var strip := Rect2(polygon.polygon[0], Vector2.ZERO)
		for point in polygon.polygon:
			strip = strip.expand(point)
		strip = polygon.global_transform * strip
		# Exempt only spikes mounted on the region currently ejecting the player.
		# Bodies may contain tiles from several separate blocks, so test each strip.
		var bridge := player.get_ejection_bridge()
		var mount_probe := strip.get_center() - facing * 2.0
		if bridge != null and bridge.is_source_spike(affiliation, mount_probe):
			continue
		if hurt.intersects(strip) and (forced_contact or facing.y > -0.5 or feet <= strip.end.y):
			return true
	return false


func _try_hit_player(player: PlayerRoot, _incoming_speed: Vector2 = Vector2.INF) -> void:
	if would_kill(player):
		_hit_player(player)


static func check_player(player: PlayerRoot, forced_contact := false) -> void:
	# PlayerCollider in Celeste evaluates after player movement. Do not wait
	# for the next physics broad-phase update to notice a newly entered strip.
	# This runs for every pixel the player moves, over every spike in the chapter,
	# so skip the ones that are nowhere near before doing the exact test.
	var hurt := player_rect(player, true).grow(0.5)
	for spike in player.get_tree().get_nodes_in_group("spike_hazards"):
		if (
			spike is CelesteSpike
			and hurt.intersects(spike.global_transform * spike._strip_bounds)
			and spike.would_kill(player, forced_contact)
		):
			spike._hit_player(player)
