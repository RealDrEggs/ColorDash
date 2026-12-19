extends Node
class_name PlayerColorEjectionBridge

const ACTION_LEFT: StringName = &"LEFT"
const ACTION_RIGHT: StringName = &"RIGHT"
const ACTION_JUMP: StringName = &"JUMP"
const ACTION_DASH: StringName = &"DASH"
const ACTION_DOWN: StringName = &"DOWN"

enum ExitPhase { NONE, HOP, NO_HOP, BLOCK_JUMP }
var exit_phase: ExitPhase = ExitPhase.NONE
var _entry_velocity := Vector2.ZERO
var _entry_up_speed := 0.0
var _horizontal_speed := 0.0
var _exit_window_left := 0.0

signal ejection_debug_changed(
	is_ejecting: bool,
	direction_name: StringName,
	route_name: StringName,
	distance: int,
	color_boost_applied: bool
)

# Presentation lifecycle begins after hitstop and ends on every travel exit path.
signal ejection_travel_started
signal ejection_travel_finished
var _travel_effects_active := false

@export_group("Player")

@export var player_collision_shape: CollisionShape2D
@export var player_death: PlayerDeath

@export_group("Ejection Forgiveness")
@export_range(0, 8, 1) var ejection_corner_correction: int = 4
@export_range(0.0, 0.2, 0.01) var exit_invulnerability_time: float = 0.08
var _exit_protection_left: float = 0.0
var _travel_correction_x: float = 0.0

@export_group("Up Ejection")

@export var travel_acceleration: float = 750.0
@export var max_travel_speed: float = 160.0
@export var exit_speed: float = 70.0

@export_range(0.0, 0.15, 0.005) var ejection_hitstop_time: float = 0.04

@export_group("Inside Block Control")

@export var horizontal_travel_speed: float = 60.0

@export_group("Exit Hop And Jump")

## How long a jump or dash pressed during the ride is remembered for the exit,
## and how long after the exit the exit jump still works (s).
@export_range(0.0, 0.5, 0.01) var ejection_jump_window: float = 0.10
## Extra horizontal speed on the single exit jump, added after ordinary Jump H Boost.
@export_range(0.0, 100.0, 1.0) var exit_jump_h_boost: float = 20.0
## Extra upward speed on the exit jump; positive values increase jump height.
@export_range(0.0, 100.0, 1.0) var exit_jump_v_boost: float = 15.0

var player: PlayerRoot = null

var is_color_transaction_active: bool = false

var _player_physics_was_enabled: bool = true

var _pre_speed: Vector2 = Vector2.ZERO
var _pre_state_machine_state: int = 0
var _pre_lift_boost: Vector2 = Vector2.ZERO

var _last_ejection_result: Dictionary = {}
var _last_travel_speed: float = 0.0

var _ejection_jump_buffer_timer: float = 0.0
var _ejection_dash_buffer_timer: float = 0.0
var _ejection_source_regions: Array[Node] = []


func set_ejection_sources(regions: Array[Node]) -> void:
	_ejection_source_regions.assign(regions)


func is_source_spike(spike_affiliation: int, world_probe: Vector2) -> bool:
	if not is_color_transaction_active:
		return false
	if _last_ejection_result.get("route", &"NONE") not in [&"UP", &"NUDGE_UP"]:
		return false
	for region in _ejection_source_regions:
		if not is_instance_valid(region) or not region is PaintedColorRegion:
			continue
		if region.affiliation != spike_affiliation:
			continue
		for rectangle in region.rectangles:
			if rectangle.has_point(region.to_local(world_probe)):
				return true
	return false


func _ready() -> void:
	var parent_node := get_parent()

	player = (parent_node as PlayerRoot)

	if player == null and parent_node != null:
		player = (parent_node.get_parent() as PlayerRoot)

	if player == null:
		push_error("PlayerColorEjectionBridge could not find PlayerRoot.")


func _input(event: InputEvent) -> void:
	if not is_color_transaction_active:
		return

	if event.is_action_pressed(ACTION_DASH):
		_ejection_dash_buffer_timer = ejection_jump_window

	if not event.is_action_pressed(ACTION_JUMP):
		return

	_ejection_jump_buffer_timer = (ejection_jump_window)


func _process(delta: float) -> void:
	_exit_protection_left = maxf(0.0, _exit_protection_left - delta)
	if _ejection_jump_buffer_timer > 0.0:
		_ejection_jump_buffer_timer = maxf(0.0, _ejection_jump_buffer_timer - delta)
	_ejection_dash_buffer_timer = maxf(0.0, _ejection_dash_buffer_timer - delta)


func begin_color_transaction() -> void:
	if player == null:
		return

	if is_color_transaction_active:
		return

	is_color_transaction_active = true
	_exit_protection_left = 0.0
	_travel_correction_x = 0.0

	_stop_travel_bursts()
	_last_ejection_result.clear()
	_last_travel_speed = 0.0
	_ejection_source_regions.clear()
	cancel_exit_window()

	var state := player.movement.movement_state
	# Capture a jump just before the swap too. The ordinary input helper is
	# suspended during travel, so this bridge owns the timed exit buffer.
	_ejection_jump_buffer_timer = minf(state.jump_buffer_timer, ejection_jump_window)
	_ejection_dash_buffer_timer = minf(state.dash_buffer_timer, ejection_jump_window)

	_pre_speed = (state.Speed)
	_entry_velocity = _velocity_after_dash(state)
	_entry_up_speed = maxf(0.0, -_entry_velocity.y)
	_horizontal_speed = _controlled_horizontal_speed(_entry_velocity.x)

	_pre_state_machine_state = (state.StateMachineState)

	_pre_lift_boost = (state.LiftBoost)

	state.Speed = (Vector2.ZERO)

	_player_physics_was_enabled = (player.is_physics_processing())

	player.set_physics_process(false)


func cancel_color_transaction() -> void:
	_stop_travel_bursts(true)
	if not is_color_transaction_active:
		return

	if player != null:
		var state := player.movement.movement_state

		state.Speed = (_pre_speed)

		player.movement.transition_to(_pre_state_machine_state, &"COLOR_CANCEL")

		state.LiftBoost = (_pre_lift_boost)

		_refresh_jump_input_memory()

	_ejection_jump_buffer_timer = 0.0
	_ejection_dash_buffer_timer = 0.0

	_restore_player_physics()

	is_color_transaction_active = false

	_last_ejection_result.clear()

	ejection_debug_changed.emit(false, &"NONE", &"NONE", 0, false)


func apply_position_correction(result: Dictionary) -> void:
	if player == null:
		return

	if not bool(result.get("success", false)):
		return

	_last_ejection_result = (result.duplicate(true))

	var route: StringName = result.get("route", &"NONE")

	# Shallow side correction.
	if route == &"SIDE_CORRECTION":
		var offset: Vector2 = result.get("offset", Vector2.ZERO)

		player.global_position += (offset)

		ejection_debug_changed.emit(
			false,
			_direction_name(result.get("direction", Vector2.ZERO)),
			&"SIDE_CORRECTION",
			int(result.get("distance", 0)),
			false
		)

		await get_tree().process_frame

		return

	if route != &"UP" and route != &"NUDGE_UP":
		return

	var distance := float(result.get("distance", 0))
	if distance <= 0.0:
		await get_tree().process_frame
		return

	ejection_debug_changed.emit(true, &"UP", route, int(distance), false)

	# Freeze at the trigger, before even the initial fit correction moves us.
	await _play_ejection_hitstop(ejection_hitstop_time)
	if not is_instance_valid(player) or not is_color_transaction_active:
		return
	if player.get_death().is_dead:
		return
	if route == &"NUDGE_UP":
		player.global_position += Vector2(result.get("nudge_offset", Vector2.ZERO))

	var bursts := player.get_node_or_null("BlockTravelBursts")
	if bursts != null:
		bursts.call(&"begin_travel")
	_travel_effects_active = true
	ejection_travel_started.emit()
	var remaining := distance

	var travel_speed := minf(_entry_up_speed, max_travel_speed)

	var horizontal_min_x := float(result.get("horizontal_min_x", player.global_position.x))

	var horizontal_max_x := float(result.get("horizontal_max_x", player.global_position.x))

	while remaining > 0.0:
		await get_tree().physics_frame

		if not is_instance_valid(player) or not is_color_transaction_active:
			_stop_travel_bursts(true)
			return
		if player.get_death().is_dead:
			_stop_travel_bursts(true)
			return

		var delta := get_physics_process_delta_time()

		travel_speed = minf(travel_speed + (travel_acceleration * delta), max_travel_speed)

		var movement_amount := minf(travel_speed * delta, remaining)

		# The entry result gives us a safe starting lane.  Re-evaluate it as we
		# rise so connected painted shapes can widen or narrow naturally.  Without
		# this, an L-shaped block keeps the narrow entry leg as an invisible wall.
		var color_system := ColorSystemRoot.instance
		if color_system != null and color_system.ejection_resolver != null:
			var live_fit := color_system.ejection_resolver.get_travel_horizontal_fit(
				self, _ejection_source_regions, Vector2.UP * movement_amount
			)
			if bool(live_fit.get("success", false)):
				horizontal_min_x = float(live_fit.get("horizontal_min_x", horizontal_min_x))
				horizontal_max_x = float(live_fit.get("horizontal_max_x", horizontal_max_x))

		_horizontal_speed = _controlled_horizontal_speed(_horizontal_speed, delta)

		var requested_x := player.global_position.x + _horizontal_speed * delta
		var desired_x := clampf(
			requested_x,
			horizontal_min_x + _travel_correction_x,
			horizontal_max_x + _travel_correction_x
		)
		if not is_equal_approx(desired_x, requested_x):
			_horizontal_speed = 0.0

		var horizontal_delta := desired_x - player.global_position.x

		# Do not steer through normal active world.
		if not is_zero_approx(horizontal_delta):
			var horizontal_offset := Vector2(horizontal_delta, 0.0)

			if bridge_horizontal_move_blocked(horizontal_offset, remaining):
				desired_x = (player.global_position.x)
				_horizontal_speed = 0.0

		player.movement.movement_state.Speed = Vector2(_horizontal_speed, -travel_speed)
		player.velocity = player.movement.movement_state.Speed
		player.global_position.x = desired_x
		if not _move_ejection_up(movement_amount):
			_stop_travel_bursts(true)
			return
		if bursts != null:
			bursts.call(&"advance_travel", delta)

		remaining -= (movement_amount)

	_stop_travel_bursts()
	_exit_protection_left = exit_invulnerability_time
	_last_travel_speed = (travel_speed)


func _stop_travel_bursts(clear_bursts := false) -> void:
	if _travel_effects_active:
		_travel_effects_active = false
		ejection_travel_finished.emit()
	if not is_instance_valid(player):
		return
	var bursts := player.get_node_or_null("BlockTravelBursts")
	if bursts != null:
		bursts.call(&"stop_travel", clear_bursts)


func _play_ejection_hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	var system := ColorSystemRoot.instance
	if system == null:
		return
	var controller := system.get_node_or_null("HitstopController") as HitstopController
	if controller == null:
		return
	# Dash hitstop currently owns its own time-scale restore. Let it
	# finish first so overlapping effects cannot leave the world frozen.
	while not controller.is_hitstop_active and is_zero_approx(Engine.time_scale):
		await get_tree().process_frame
		if not is_color_transaction_active:
			return
	await controller.play_hitstop(duration)


func _controlled_horizontal_speed(speed: float, delta: float = 0.0) -> float:
	var direction := int(signf(Input.get_axis(ACTION_LEFT, ACTION_RIGHT)))
	if direction == 0:
		return 0.0
	var grounded := player.movement.player_collision.OnGround()
	return player.movement.player_move.horizontal_velocity(
		speed,
		direction,
		delta,
		grounded,
		grounded and Input.is_action_pressed(ACTION_DOWN),
		horizontal_travel_speed
	)


func bridge_horizontal_move_blocked(
	horizontal_offset: Vector2, _remaining_up_distance: float
) -> bool:
	if player == null:
		return true

	if route_blocked_by_active_world(horizontal_offset):
		return true

	return false


func _move_ejection_up(distance: float) -> bool:
	# Check every world pixel so thin hazard strips cannot be skipped at high speed.
	var remaining := distance
	while remaining > 0.0:
		CelesteSpike.check_player(player, true)
		if player.get_death().is_dead:
			return false
		var step := minf(1.0, remaining)
		if player.test_move(player.global_transform, Vector2.UP * step):
			if not _try_ejection_corner_nudge(step):
				player.get_death().die()
				return false
		var hit := player.move_and_collide(Vector2.UP * step)
		if hit != null:
			player.get_death().die()
			return false
		CelesteSpike.check_player(player, true)
		if player.get_death().is_dead:
			return false
		remaining -= step
	return true


func finish_color_transaction(had_overlap: bool) -> void:
	_stop_travel_bursts()
	if player == null:
		return

	if not is_color_transaction_active:
		return

	# Other spikes remain lethal at the exit, before the hop is granted.
	# CelesteSpike excludes only strips attached to this ejection's source.
	if had_overlap and _last_ejection_result.get("route", &"NONE") in [&"UP", &"NUDGE_UP"]:
		CelesteSpike.check_player(player, true)
	if player.get_death().is_dead:
		_ejection_jump_buffer_timer = 0.0
		_ejection_dash_buffer_timer = 0.0

		_restore_player_physics()

		is_color_transaction_active = false

		_last_ejection_result.clear()
		ejection_debug_changed.emit(false, &"NONE", &"NONE", 0, false)

		return

	var state := player.movement.movement_state

	var route: StringName = &"NONE"

	if had_overlap and not _last_ejection_result.is_empty():
		route = (_last_ejection_result.get("route", &"NONE"))

	if route == &"UP" or route == &"NUDGE_UP":
		player.movement.transition_to(player.StNormal, &"COLOR_EXIT")

		state.Dashes = (player.MaxDashes)
		# A color-block exit is a full movement resource refresh: the same moment
		# that restores dash also restores climbing stamina.
		player.movement.player_grab.RefillStamina()

		_horizontal_speed = _controlled_horizontal_speed(_horizontal_speed)
		state.Speed = Vector2(_horizontal_speed, 0.0)
		state.wavedashJumpTimer = 0.0
		state.DashDir = Vector2.ZERO
		state.dashPending = false
		state.dashTimer = 0.0
		state.StartedDashing = false
		state.dashAttackTimer = 0.0
		state.ultraDashEligible = false
		state.AutoJump = false
		state.varJumpTimer = 0.0
		state.Ducking = false
		state.jumpGraceTimer = 0.0
		_exit_window_left = ejection_jump_window
		if Input.is_action_pressed(ACTION_DOWN):
			exit_phase = ExitPhase.NO_HOP
		else:
			exit_phase = ExitPhase.HOP
			state.Speed.y = -maxf(0.0, exit_speed)
			state.onGround = false
		# The player's own dash memory stands still during the ride, so an early
		# press would fire at the exit however long ago it was. Forget it unless
		# it is as fresh as a remembered jump has to be.
		if _ejection_dash_buffer_timer <= 0.0:
			player.movement.player_input.consume_dash()
		var buffered_jump := _ejection_jump_buffer_timer > 0.0
		_refresh_jump_input_memory()
		if buffered_jump:
			state.jump_pressed = true
			state.jump_buffer_timer = _exit_window_left
			try_exit_jump()
		player.velocity = state.Speed

	else:
		state.Speed = (_pre_speed)

		player.movement.transition_to(_pre_state_machine_state, &"COLOR_RESTORE")

		state.LiftBoost = (_pre_lift_boost)

	if route != &"UP" and route != &"NUDGE_UP":
		_refresh_jump_input_memory()

	_ejection_jump_buffer_timer = 0.0
	_ejection_dash_buffer_timer = 0.0

	_restore_player_physics()

	is_color_transaction_active = false

	ejection_debug_changed.emit(
		false,
		&"UP" if (route == &"UP" or route == &"NUDGE_UP") else &"NONE",
		route,
		int(_last_ejection_result.get("distance", 0)),
		false
	)

	_last_ejection_result.clear()


func get_player_collision_shape() -> CollisionShape2D:
	return player_collision_shape


func route_blocked_by_active_world(offset: Vector2) -> bool:
	if player == null:
		return true

	return player.test_move(player.global_transform, offset)


func _refresh_jump_input_memory() -> void:
	if player == null:
		return

	var state := player.movement.movement_state

	var jump_down := Input.is_action_pressed(ACTION_JUMP)

	player.movement.player_input.consume_jump()
	state.jump_check = jump_down
	state._jump_was_down = jump_down


func _direction_name(direction: Vector2) -> StringName:
	if direction == Vector2.LEFT:
		return &"LEFT"

	if direction == Vector2.RIGHT:
		return &"RIGHT"

	if direction == Vector2.UP:
		return &"UP"

	return &"NONE"


func _restore_player_physics() -> void:
	if player == null:
		return

	player.set_physics_process(_player_physics_was_enabled)


func _velocity_after_dash(state: PlayerMovementState) -> Vector2:
	if state.StateMachineState != player.StDash:
		return state.Speed
	var direction := state.DashDir
	var velocity := state.Speed
	if state.dashPending:
		direction = state.lastAim if state.lastAim != Vector2.ZERO else Vector2(state.Facing, 0)
		velocity = direction * player.DashSpeed
		if (
			signf(state.beforeDashSpeed.x) == signf(velocity.x)
			and absf(state.beforeDashSpeed.x) > absf(velocity.x)
		):
			velocity.x = state.beforeDashSpeed.x
		if player.InWater:
			velocity *= player.SwimDashSpeedMult
	return player.movement.player_dash.end_velocity(velocity, direction)


func advance_exit_window(delta: float) -> void:
	if exit_phase == ExitPhase.NONE:
		return
	if player.movement.movement_state.StateMachineState != player.StNormal:
		cancel_exit_window()
		return
	if is_zero_approx(Input.get_axis(ACTION_LEFT, ACTION_RIGHT)):
		player.movement.movement_state.Speed.x = 0.0
		player.velocity.x = 0.0
		_horizontal_speed = 0.0
	if exit_phase in [ExitPhase.HOP, ExitPhase.NO_HOP]:
		_exit_window_left = maxf(0.0, _exit_window_left - delta)
		if _exit_window_left <= 0.0:
			cancel_exit_window()
	elif player.movement.movement_state.onGround:
		cancel_exit_window()


func cancel_exit_window() -> void:
	exit_phase = ExitPhase.NONE
	_exit_window_left = 0.0


func try_exit_jump() -> bool:
	if _exit_window_left <= 0.0 or not exit_phase in [ExitPhase.HOP, ExitPhase.NO_HOP]:
		return false
	var state := player.movement.movement_state
	# Dash + jump together is a super jump off the block, like on the ground.
	# Leave the jump press for the dash that starts this frame.
	if state.jump_pressed and player.movement.player_dash.CanDash():
		return false
	if not state.jump_pressed or not player.movement.player_posture.set_ducking(false):
		return false
	state.Speed.x = _controlled_horizontal_speed(state.Speed.x)
	# Dream-block style: add a fixed directional boost to the authored jump.
	# Neutral input stays vertical; consuming the window prevents repeated boosts.
	state.moveX = int(signf(Input.get_axis(ACTION_LEFT, ACTION_RIGHT)))
	player.movement.player_jump.Jump()
	state.Speed.x += exit_jump_h_boost * state.moveX
	state.Speed.y -= exit_jump_v_boost
	state.varJumpSpeed = state.Speed.y
	exit_phase = ExitPhase.BLOCK_JUMP
	_exit_window_left = 0.0
	player.velocity = state.Speed
	return true


func is_travel_camera_active() -> bool:
	return (
		_travel_effects_active
		and is_color_transaction_active
		and is_instance_valid(player)
		and not player.get_death().is_dead
	)


func has_exit_protection() -> bool:
	return _exit_protection_left > 0.0


func _try_ejection_corner_nudge(up_step: float) -> bool:
	var preferred := player.movement.movement_state.moveX
	if preferred == 0:
		preferred = player.movement.movement_state.Facing
	if preferred == 0:
		preferred = 1
	for distance in range(1, ejection_corner_correction + 1):
		for direction in [preferred, -preferred]:
			var offset := Vector2(distance * direction, 0)
			if absf(_travel_correction_x + offset.x) > ejection_corner_correction:
				continue
			if player.test_move(player.global_transform, offset):
				continue
			var candidate := player.global_transform
			candidate.origin += offset
			if player.test_move(candidate, Vector2.UP * up_step):
				continue
			for pixel in distance:
				if player.move_and_collide(Vector2(direction, 0)) != null:
					return false
				CelesteSpike.check_player(player, true)
				if player.get_death().is_dead:
					return false
			_travel_correction_x += offset.x
			return true
	return false
