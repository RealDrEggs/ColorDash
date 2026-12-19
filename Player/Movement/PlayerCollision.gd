extends RefCounted
class_name PlayerCollision

var player: PlayerRoot
var state: PlayerMovementState

var xRemainder: float = 0.0
var yRemainder: float = 0.0
var _corrected_h: bool = false
var _corrected_v: bool = false


func setup(source_player: PlayerRoot, source_state: PlayerMovementState) -> void:
	player = source_player
	state = source_state

	player.global_position.x = roundi(player.global_position.x)

	player.global_position.y = roundi(player.global_position.y)


func MoveH(amount: float) -> void:
	# roundi uses away-from-zero ties: a resting +/-0.5 remainder must
	# not round to alternating opposite pixel steps on successive ticks.
	if amount == 0.0:
		return
	xRemainder += amount

	var move: int = roundi(xRemainder)

	if move != 0:
		xRemainder -= move

		MoveHExact(move)


func MoveV(amount: float) -> void:
	# roundi uses away-from-zero ties: a resting +/-0.5 remainder must
	# not round to alternating opposite pixel steps on successive ticks.
	if amount == 0.0:
		return
	yRemainder += amount

	var move: int = roundi(yRemainder)

	if move != 0:
		yRemainder -= move

		MoveVExact(move)


func MoveHExact(amount: int) -> bool:
	var move: int = amount

	if move == 0:
		return false

	var step: int = int(sign(move))

	while move != 0:
		var collision := player.move_and_collide(Vector2(step, 0))
		# Thin spike strips must be checked before the next pixel can cross them.
		CelesteSpike.check_player(player)
		if player.get_death().is_dead:
			xRemainder = 0.0
			return true

		if collision == null:
			move -= step

		else:
			if _notify_hazard_contact(collision, state.Speed):
				xRemainder = 0.0
				return true
			OnCollideH(collision)
			if _corrected_h:
				move -= step
				continue
			xRemainder = 0.0
			return true

	return false


func MoveVExact(amount: int) -> bool:
	var move: int = amount

	if move == 0:
		return false

	var step: int = int(sign(move))

	while move != 0:
		var collision := player.move_and_collide(Vector2(0, step))
		CelesteSpike.check_player(player)
		if player.get_death().is_dead:
			yRemainder = 0.0
			return true

		if collision == null:
			move -= step

		else:
			if _notify_hazard_contact(collision, state.Speed):
				yRemainder = 0.0
				return true
			OnCollideV(collision)
			if _corrected_v:
				move -= step
				continue
			yRemainder = 0.0
			return true

	return false


func OnGround() -> bool:
	return _collide_solid(Vector2.DOWN)


func WallJumpCheck(dir: int) -> bool:
	return _collide_solid(Vector2.RIGHT * dir * player.WallJumpCheckDist)


func OnCollideH(_collision: KinematicCollision2D = null) -> void:
	_corrected_h = false
	_notify_temporary_platform_contact(_collision)
	if state.StateMachineState == player.StDash:
		if is_zero_approx(state.Speed.y) and not is_zero_approx(state.Speed.x):
			var x_dir := int(sign(state.Speed.x))

			for i in range(1, player.DashCornerCorrection + 1):
				for j in [1, -1]:
					var correction := Vector2(x_dir, i * j)

					if correction_clear(correction, true):
						player.global_position.y += (i * j)

						MoveHExact(x_dir)
						_corrected_h = true

						return

	if state.wallSpeedRetentionTimer <= 0.0:
		state.wallSpeedRetained = (state.Speed.x)

		state.wallSpeedRetentionTimer = (player.WallSpeedRetentionTime)

	state.Speed.x = 0.0
	state.dashAttackTimer = 0.0


func OnCollideV(_collision: KinematicCollision2D = null) -> void:
	_corrected_v = false
	_notify_temporary_platform_contact(_collision)
	if state.Speed.y > 0.0:
		if state.StateMachineState == player.StDash and not state.dashStartedOnGround:
			if state.Speed.x <= 0.0:
				for i in range(-1, -player.DashCornerCorrection - 1, -1):
					if (
						not _on_ground_at(Vector2(i, 0.0))
						and correction_clear(Vector2(i, 0), false)
					):
						player.global_position.x += i

						MoveVExact(1)
						_corrected_v = true

						return

			if state.Speed.x >= 0.0:
				for i in range(1, player.DashCornerCorrection + 1):
					if (
						not _on_ground_at(Vector2(i, 0.0))
						and correction_clear(Vector2(i, 0), false)
					):
						player.global_position.x += i

						MoveVExact(1)
						_corrected_v = true

						return

		if player.movement.player_dash.ApplyUltraLanding():
			return

		player.movement.player_dash.ApplyWavedashLanding()

		# Dash Slide
		if state.DashDir.x != 0.0 and state.DashDir.y > 0.0 and state.Speed.y > 0.0:
			# If this was an active dash that began
			# airborne, this is the landing portion
			# of a possible wavedash.
			if state.StateMachineState == player.StDash and not state.dashStartedOnGround:
				state.dash_landed_from_air = true

			state.DashDir.x = sign(state.DashDir.x)

			state.DashDir.y = 0.0

			state.Speed.y = 0.0

			state.Speed.x *= (player.DodgeSlideSpeedMult)

			state.Ducking = true

	else:
		if state.Speed.y < 0.0:
			if state.Speed.x <= 0.0:
				for i in range(1, player.UpwardCornerCorrection + 1):
					var correction := Vector2(-i, -1)

					if correction_clear(correction, false):
						player.global_position += (correction)
						_corrected_v = true

						return

			if state.Speed.x >= 0.0:
				for i in range(1, player.UpwardCornerCorrection + 1):
					var correction := Vector2(i, -1)

					if correction_clear(correction, false):
						player.global_position += (correction)
						_corrected_v = true

						return

			if state.varJumpTimer < player.VarJumpTime - player.CeilingVarJumpGrace:
				state.varJumpTimer = 0.0

	state.dashAttackTimer = 0.0
	state.Speed.y = 0.0


func update_wall_speed_retention(delta: float) -> void:
	if state.wallSpeedRetentionTimer <= 0.0:
		return

	if sign(state.Speed.x) == -sign(state.wallSpeedRetained):
		state.wallSpeedRetentionTimer = 0.0
		return

	var dir := int(sign(state.wallSpeedRetained))

	if dir == 0:
		state.wallSpeedRetentionTimer = 0.0
		return

	if not _collide_solid(Vector2.RIGHT * dir):
		state.Speed.x = (state.wallSpeedRetained)

		state.wallSpeedRetentionTimer = 0.0

	else:
		state.wallSpeedRetentionTimer -= delta


func _collide_solid(offset: Vector2) -> bool:
	return player.test_move(player.global_transform, offset)


func _on_ground_at(offset: Vector2) -> bool:
	var test_transform := player.global_transform

	test_transform.origin += offset

	return player.test_move(test_transform, Vector2.DOWN)


# Destination overlap and swept motion answer different questions near corners.
func solid_at(
	offset: Vector2, shape_override: Shape2D = null, shape_position: Vector2 = Vector2.INF
) -> bool:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_override if shape_override != null else collider.shape
	# Touching a floor is not penetration. Inset query geometry by a tiny skin.
	if query.shape is RectangleShape2D:
		var inset := query.shape.duplicate() as RectangleShape2D
		inset.size = inset.size - Vector2(0.02, 0.02)
		query.shape = inset
	query.transform = collider.global_transform
	query.transform.origin += offset
	if shape_position != Vector2.INF:
		# Keep the collider's authored scale/rotation when checking the standing shape.
		query.transform.origin = player.global_transform * shape_position + offset
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	for hit in player.get_world_2d().direct_space_state.intersect_shape(query, 64):
		if not _one_way_hit(hit):
			return true
	return false


## Lifts the player onto a one-way platform their feet only just missed, instead
## of letting them fall through it.
func catch_one_way() -> void:
	var limit := 0
	if state.StateMachineState == player.StNormal and state.Speed.y >= 0.0:
		limit = player.OneWayCatchHeight
	elif state.StateMachineState == player.StDash and state.DashDir.y == 0.0:
		limit = player.OneWayDashCatchHeight if state.DashDir.x != 0.0 else 0
	if limit == 0 or not _inside_one_way_tile(Vector2.ZERO) or OnGround():
		return
	for lift in range(1, limit + 1):
		var offset := Vector2(0, -lift)
		if solid_at(offset):
			return
		if _on_ground_at(offset) and not _inside_one_way_tile(offset):
			player.global_position.y -= lift
			yRemainder = 0.0
			return


func _inside_one_way_tile(offset: Vector2) -> bool:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collider.shape
	query.transform = collider.global_transform
	query.transform.origin += offset
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	for hit in player.get_world_2d().direct_space_state.intersect_shape(query, 64):
		if hit.collider is TileMapLayer and _one_way_hit(hit):
			return true
	return false


func _one_way_hit(hit: Dictionary) -> bool:
	if hit.collider is TileMapLayer:
		var layer: TileMapLayer = hit.collider
		var cell := layer.get_coords_for_body_rid(hit.rid)
		var data := layer.get_cell_tile_data(cell)
		if data == null:
			return false
		var found := false
		for physics_layer in range(layer.tile_set.get_physics_layers_count()):
			for polygon in range(data.get_collision_polygons_count(physics_layer)):
				found = true
				if not data.is_collision_polygon_one_way(physics_layer, polygon):
					return false
		return found
	var body := hit.collider as CollisionObject2D
	if body == null:
		return false
	var owner_id := body.shape_find_owner(int(hit.shape))
	var owner := body.shape_owner_get_owner(owner_id)
	return (owner is CollisionShape2D or owner is CollisionPolygon2D) and owner.one_way_collision


func solid_point(at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	for hit in player.get_world_2d().direct_space_state.intersect_point(query, 64):
		if not _one_way_hit(hit):
			return true
	return false


func wall_contact(direction: int, distance: float = 1.0, y_offset: float = 0.0) -> bool:
	if direction == 0:
		return false
	var from := player.global_transform
	from.origin.y += y_offset
	return player.test_move(from, Vector2(direction * distance, 0))


func wall_body(direction: int) -> PhysicsBody2D:
	var hit := player.move_and_collide(Vector2(direction * player.ClimbCheckDist, 0), true)
	return hit.get_collider() as PhysicsBody2D if hit != null else null


func ground_collision() -> KinematicCollision2D:
	return player.move_and_collide(Vector2.DOWN, true)


func correction_clear(offset: Vector2, vertical_first: bool) -> bool:
	if solid_at(offset):
		return false
	var first := Vector2(0, offset.y) if vertical_first else Vector2(offset.x, 0)
	var second := offset - first
	if first != Vector2.ZERO and player.test_move(player.global_transform, first, null, 0.001):
		return false
	var from := player.global_transform
	from.origin += first
	return second == Vector2.ZERO or not player.test_move(from, second, null, 0.001)


func carry_motion(displacement: Vector2, ignored_support: PhysicsBody2D = null) -> void:
	if displacement.is_zero_approx():
		return
	var added_exception := (
		is_instance_valid(ignored_support)
		and not player.get_collision_exceptions().has(ignored_support)
	)
	if added_exception:
		player.add_collision_exception_with(ignored_support)
	var killed := false
	if displacement.x != 0.0:
		var hit := player.move_and_collide(Vector2(displacement.x, 0))
		killed = _notify_hazard_contact(
			hit, displacement / maxf(player.get_physics_process_delta_time(), 0.00001)
		)
	if displacement.y != 0.0 and not killed:
		var hit := player.move_and_collide(Vector2(0, displacement.y))
		_notify_hazard_contact(
			hit, displacement / maxf(player.get_physics_process_delta_time(), 0.00001)
		)
	if added_exception and is_instance_valid(ignored_support):
		player.remove_collision_exception_with(ignored_support)


func _notify_temporary_platform_contact(hit: KinematicCollision2D) -> void:
	if hit == null:
		return
	var layer := hit.get_collider() as TileMapLayer
	if layer != null and layer.is_in_group("temporary_platforms"):
		layer.call("trigger", layer.get_coords_for_body_rid(hit.get_collider_rid()))


func _notify_hazard_contact(hit: KinematicCollision2D, incoming_speed: Vector2) -> bool:
	if hit == null:
		return false
	var body := hit.get_collider() as EnvironmentBody
	if body != null:
		body.on_player_collision(player, incoming_speed)
	elif hit.get_collider().has_method("on_player_collision"):
		hit.get_collider().call("on_player_collision", player, incoming_speed)
	var death := player.get_death()
	return death != null and death.is_dead


func on_zero_friction_surface() -> bool:
	var hit := ground_collision()
	if hit == null:
		return false
	var layer := hit.get_collider() as TileMapLayer
	if layer == null or layer.tile_set == null:
		return false
	if layer.has_method("is_ice") and not layer.call("is_ice"):
		return false
	if layer.tile_set.get_custom_data_layer_by_name("zero_friction") < 0:
		return false
	# A physics RID can represent a merged tile quadrant, not the contact tile.
	var contact := hit.get_position() - hit.get_normal() * 0.5
	var cell := layer.local_to_map(layer.to_local(contact))
	var data := layer.get_cell_tile_data(cell)
	return data != null and bool(data.get_custom_data("zero_friction"))
