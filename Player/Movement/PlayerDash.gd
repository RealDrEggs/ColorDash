extends RefCounted
class_name PlayerDash

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState
var super_jump: PlayerSuperJump
var wall_jump: PlayerWallJump


func setup(
	source_player: PlayerRoot,
	source_movement: PlayerMovement,
	source_state: PlayerMovementState,
	source_super_jump: PlayerSuperJump,
	source_wall_jump: PlayerWallJump
) -> void:
	player = source_player
	movement = source_movement
	state = source_state
	super_jump = source_super_jump
	wall_jump = source_wall_jump


func CanDash() -> bool:
	return state.dash_pressed and state.dashCooldownTimer <= 0.0 and state.Dashes > 0


func StartDash() -> int:
	movement.player_input.consume_dash()
	movement.player_grab.cancel_hop()
	state.Dashes = max(0, state.Dashes - 1)

	DashBegin()

	return player.StDash


func DashBegin() -> void:
	var bridge := player.get_ejection_bridge()
	if bridge != null:
		bridge.cancel_exit_window()
	state.ultraDashEligible = false
	state.ultraGroundGraceTimer = 0.0
	state.dashStartedOnGround = (state.onGround)
	# An air dash spends leftover coyote time, so it can't turn into a jump
	# (or super) in open air. Touching the floor during the dash restores it.
	if player.SuperJumpNeedsGround and not state.onGround:
		state.jumpGraceTimer = 0.0

	# A dash ends the jump before it. Otherwise that jump's speed came back for a
	# moment when the dash ended: a hop in mid-air after a jump-then-dash.
	state.varJumpTimer = 0.0

	# A dash ends the jump before it. Otherwise that jump's speed came back for a
	# moment when the dash ended: a hop in mid-air after a jump-then-dash.
	state.varJumpTimer = 0.0

	state.wavedashJumpTimer = 0.0
	state.dash_landed_from_air = false
	state.dash_refilled_after_air_landing = false

	state.launched = false

	state.dashCooldownTimer = (player.DashCooldown)

	state.dashRefillCooldownTimer = (player.DashRefillCooldown)

	state.StartedDashing = true

	state.wallSlideTimer = (player.WallSlideTime)

	state.dashAttackTimer = (player.DashAttackTime)

	state.beforeDashSpeed = (state.Speed)

	state.Speed = Vector2.ZERO
	state.DashDir = Vector2.ZERO

	state.dashTimer = 0.0
	state.dashPending = true

	state.movement_phase = &"DASH"

	movement.emit_movement_state(&"DASH")

	_start_dash_hitstop()


func DashUpdate(delta: float) -> int:
	state.StartedDashing = false

	if state.dashPending:
		state.dashPending = false

		var dir := state.lastAim

		if dir == Vector2.ZERO:
			dir = (Vector2.RIGHT * state.Facing)

		# Grounded dash+jump expresses a super jump even when UP is held.
		# Resolve before broadcasting direction so feedback matches the chosen action.
		if (
			state.onGround
			and state.jumpGraceTimer > 0.0
			and state.jump_pressed
			and dir.x != 0.0
			and dir.y < 0.0
			and not movement.player_collision.WallJumpCheck(int(signf(dir.x)))
			and (not state.Ducking or movement.player_posture.can_stand())
		):
			dir = Vector2(signf(dir.x), 0.0)

		var newSpeed := dir * player.DashSpeed

		if (
			sign(state.beforeDashSpeed.x) == sign(newSpeed.x)
			and abs(state.beforeDashSpeed.x) > abs(newSpeed.x)
		):
			newSpeed.x = (state.beforeDashSpeed.x)

		state.Speed = newSpeed

		if player.InWater:
			state.Speed *= (player.SwimDashSpeedMult)

		state.DashDir = dir
		state.ultraDashEligible = (
			player.UltraAssist
			and not state.dashStartedOnGround
			and dir.y > 0.0
			and dir.x != 0.0
			and absf(state.beforeDashSpeed.x) > player.DashSpeed
			and signf(state.beforeDashSpeed.x) == signf(dir.x)
		)

		PlayerEvents.broadcast_dash_direction(player, dir)

		if state.DashDir.x != 0.0:
			state.Facing = int(sign(state.DashDir.x))

		# Grounded Dash Slide / Hyper setup.
		#
		# This is NOT a wavedash because the dash
		# started while already grounded.
		if (
			state.onGround
			and state.DashDir.x != 0.0
			and state.DashDir.y > 0.0
			and state.Speed.y > 0.0
		):
			state.DashDir.x = sign(state.DashDir.x)

			state.DashDir.y = 0.0
			state.Speed.y = 0.0

			state.Speed.x *= (player.DodgeSlideSpeedMult)

			state.Ducking = true

		state.dashTimer = (player.DashTime)

		# Resolve simultaneous diagonal dash+jump before the first collision can
		# zero its horizontal speed or move the player beyond the wall corner.
		if wall_jump.TryHyperWallJump():
			return player.StNormal

		# Buffered JUMP remains available through dash hitstop and startup.
		if super_jump.CanSuperJump():
			super_jump.SuperJump()
			return player.StNormal

		return player.StDash

	if state.onGround and ApplyUltraLanding():
		return player.StNormal

	if state.onGround:
		ApplyWavedashLanding()

	# Normal jump press during the dash.
	if super_jump.CanSuperJump():
		super_jump.SuperJump()
		return player.StNormal

	if wall_jump.TryDashWallJump():
		return player.StNormal

	state.dashTimer -= delta

	if state.dashTimer <= 0.0:
		DashEnd()
		return player.StNormal

	return player.StDash


func DashEnd() -> void:
	state.AutoJump = true
	state.AutoJumpTimer = 0.0

	state.Speed = end_velocity(state.Speed, state.DashDir)


func cancel_coyote_after_ledge_dash() -> void:
	# A normal ledge step retains coyote time. A dash that began on the floor
	# gets its own authored rule: once it has actually carried the player off
	# that floor, it cannot convert that grace into an airborne super jump.
	# dashAttackTimer keeps this valid on the frame the dash ends as well.
	if (
		player.DashOffLedgeCancelsCoyote
		and state.dashStartedOnGround
		and state.dashAttackTimer > 0.0
		and not state.onGround
	):
		state.jumpGraceTimer = 0.0


func end_velocity(velocity: Vector2, direction: Vector2) -> Vector2:
	# Shared by normal dash completion and a color swap that finishes a dash early.
	var result := direction * player.EndDashSpeed if direction.y <= 0.0 else velocity
	if result.y < 0.0:
		result.y *= player.EndDashUpMult
	return result


func RefillDash() -> bool:
	if state.Dashes < player.MaxDashes:
		state.Dashes = player.MaxDashes

		if state.dash_landed_from_air:
			state.dash_refilled_after_air_landing = true

		return true

	return false


func _start_dash_hitstop() -> void:
	if player == null:
		return

	if player.DashHitstopTime <= 0.0:
		return

	_run_dash_hitstop(player.DashHitstopTime)


func _run_dash_hitstop(duration: float) -> void:
	# Celeste only performs its dash freeze when
	# the game is running at a meaningful time rate.
	if Engine.time_scale <= 0.25:
		return

	var previous_time_scale: float = Engine.time_scale

	Engine.time_scale = 0.0

	await player.get_tree().create_timer(duration, true, false, true).timeout

	Engine.time_scale = (previous_time_scale)


func ApplyWavedashLanding() -> bool:
	# The dash may have ended one frame before the floor probe/collision lands.
	# Use the remaining dash attack window to recognize that same landing.
	if (
		state.dashStartedOnGround
		or state.dashAttackTimer <= 0.0
		or state.DashDir.x == 0.0
		or state.DashDir.y <= 0.0
		or state.Speed.y <= 0.0
	):
		return false
	state.dash_landed_from_air = true
	# Ground probes can refill the dash earlier in this same tick.
	state.dash_refilled_after_air_landing = (
		state.Dashes > 0 and state.dashRefillCooldownTimer <= 0.0
	)
	# Keep the existing active-dash jump window, then grant the short grace.
	var remaining_dash := state.dashTimer if state.StateMachineState == player.StDash else 0.0
	state.wavedashJumpTimer = maxf(0.0, remaining_dash) + player.WavedashJumpGrace
	state.DashDir = Vector2(signf(state.DashDir.x), 0.0)
	state.Speed.x *= player.DodgeSlideSpeedMult
	state.Speed.y = 0.0
	state.Ducking = true
	state.onGround = true
	state.jumpGraceTimer = player.JumpGraceTime
	return true


func ApplyUltraLanding() -> bool:
	if not player.UltraAssist or not state.ultraDashEligible:
		return false
	if state.DashDir.y <= 0.0 or state.DashDir.x == 0.0 or state.Speed.y <= 0.0:
		return false
	if absf(state.Speed.x) <= player.DashSpeed or signf(state.Speed.x) != signf(state.DashDir.x):
		state.ultraDashEligible = false
		return false
	# Consume before doing anything else: collision and ground probes may both run.
	state.ultraDashEligible = false
	state.Speed.x *= player.DodgeSlideSpeedMult
	state.Speed.y = 0.0
	state.DashDir = Vector2(signf(state.DashDir.x), 0.0)
	# A collision can award an ultra after the state update already ran. Keep
	# the immediate result, but let the coordinator own the state write.
	movement.transition_to(player.StNormal, &"ULTRA_LAND")
	state.dashTimer = 0.0
	state.dashPending = false
	state.onGround = true
	state.jumpGraceTimer = player.JumpGraceTime
	state.ultraGroundGraceTimer = player.UltraGroundGrace
	state.Ducking = true
	# Process an already-buffered jump only after awarding the landing multiplier.
	if state.jump_pressed:
		movement.player_jump.Jump()
	movement.emit_movement_state(&"ULTRA")
	return true
