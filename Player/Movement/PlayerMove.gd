extends RefCounted
class_name PlayerMove

var player: PlayerRoot
var state: PlayerMovementState
var collision: PlayerCollision
var _air_speed := 0.0
var _neutral_time := INF


func setup(
	source_player: PlayerRoot, source_state: PlayerMovementState, source_collision: PlayerCollision
) -> void:
	player = source_player
	state = source_state
	collision = source_collision


func update(delta: float) -> void:
	var ultra_grace := (
		player.UltraAssist
		and state.onGround
		and state.ultraGroundGraceTimer > 0.0
		and state.moveX != 0
		and signf(state.Speed.x) == state.moveX
	)
	if state.onGround and collision.on_zero_friction_surface():
		state.Speed.x = _ice_velocity(delta)
	elif not ultra_grace:
		state.Speed.x = horizontal_velocity(
			state.Speed.x,
			state.moveX,
			delta,
			state.onGround,
			state.Ducking,
			player.MaxRun * _run_strength()
		)

	var mf: float = player.MaxFall
	var fmf: float = player.FastMaxFall

	if player.InSpace:
		mf *= player.SpacePhysicsMult
		fmf *= player.SpacePhysicsMult

	if state.moveY == 1 and state.Speed.y >= mf:
		state.maxFall = move_toward(state.maxFall, fmf, player.FastMaxAccel * delta)

	else:
		state.maxFall = move_toward(state.maxFall, mf, player.FastMaxAccel * delta)

	if not state.onGround:
		var current_max: float = state.maxFall

		state.wallSlideDir = 0

		if (
			(state.moveX == state.Facing or (state.moveX == 0 and state.grab_check))
			and state.moveY != 1
			and state.Speed.y >= 0.0
			and state.wallSlideTimer > 0.0
			and collision.wall_contact(state.Facing, player.WallSlideCheckDist)
			and player.movement.player_posture.can_stand()
		):
			state.wallSlideDir = state.Facing

		if state.wallSlideDir != 0:
			current_max = lerp(
				player.MaxFall,
				player.WallSlideStartMax,
				state.wallSlideTimer / player.WallSlideTime
			)

			state.wallSlideTimer = maxf(state.wallSlideTimer - delta, 0.0)

		var gravity_mult: float = 1.0

		if abs(state.Speed.y) < player.HalfGravThreshold and (state.jump_check or state.AutoJump):
			gravity_mult = 0.5

		if state.light_beam_active:
			gravity_mult = 0.0

		if player.InSpace:
			gravity_mult *= (player.SpacePhysicsMult)

		state.Speed.y = move_toward(
			state.Speed.y, current_max, player.Gravity * gravity_mult * delta
		)


func horizontal_velocity(
	speed: float,
	direction: int,
	delta: float,
	grounded: bool,
	ducking: bool,
	target_speed: float = -1.0
) -> float:
	# Shared steering/braking for normal movement and color-block travel.
	var mult := 1.0 if grounded else player.AirMult
	if grounded and player.InCold:
		mult *= 0.3
	var max_run := player.MaxRun if target_speed < 0.0 else target_speed
	if player.InSpace:
		max_run *= player.SpacePhysicsMult
	if ducking and grounded:
		return move_toward(speed, 0.0, player.DuckFriction * delta)
	if absf(speed) > max_run and signf(speed) == direction:
		return move_toward(speed, max_run * direction, player.RunReduce * mult * delta)
	return move_toward(speed, max_run * direction, player.RunAccel * mult * delta)

func _ice_velocity(delta: float) -> float:
	var speed := state.Speed.x
	if state.moveX == 0 or state.Ducking:
		return move_toward(speed, 0.0, player.IceCoastDeceleration * delta)
	if speed * state.moveX < 0.0:
		return move_toward(speed, 0.0, player.IceSkidBraking * delta)
	var target := player.MaxRun * player.IceSpeedMultiplier * state.moveX * _run_strength()
	var rate := player.IceAcceleration if absf(speed) < absf(target) else player.IceCoastDeceleration
	return move_toward(speed, target, rate * delta)


func _run_strength() -> float:
	# Forced movement is authored movement, not a controller request.
	if state.forceMoveXTimer > 0.0:
		return 1.0
	return absf(state.moveStrengthX)

func remember_air_motion(delta: float) -> void:
	if state.onGround or state.StateMachineState != player.StNormal:
		_neutral_time = INF
	elif state.moveX != 0:
		_air_speed = state.Speed.x
		_neutral_time = 0.0
	else:
		if _neutral_time == 0.0:
			_air_speed = state.Speed.x
		_neutral_time += delta

func finish_ice_landing(horizontal_was_blocked: bool) -> void:
	if horizontal_was_blocked:
		_neutral_time = INF
	if not state.onGround or state.wasOnGround or state.moveX != 0:
		return
	if _neutral_time >= player.IceLandingMemory or not collision.on_zero_friction_surface():
		return
	var carry := _air_speed * (1.0 - _neutral_time / player.IceLandingMemory)
	if absf(carry) > absf(state.Speed.x) and carry * state.Speed.x >= 0.0:
		state.Speed.x = carry
	_neutral_time = INF
