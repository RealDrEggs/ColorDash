extends RefCounted
class_name PlayerSuperJump

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState
var launch: PlayerLaunch


func setup(
	source_player: PlayerRoot,
	source_movement: PlayerMovement,
	source_state: PlayerMovementState,
	source_launch: PlayerLaunch
) -> void:
	player = source_player
	movement = source_movement
	state = source_state
	launch = source_launch


func CanSuperJump() -> bool:
	return (
		(
			(state.StateMachineState == player.StDash and _dash_has_ground())
			or state.wavedashJumpTimer > 0.0
		)
		and is_zero_approx(state.DashDir.y)
		and (not state.Ducking or movement.player_posture.can_stand())
		and state.jump_pressed
		and state.jumpGraceTimer > 0.0
	)


## A super/hyper out of a dash needs real floor: touching it now, or the dash
## started on it (DashOffLedgeCancelsCoyote ends that once it leaves a ledge).
## A dash started in the air can't use leftover coyote time from walking off a
## ledge, popping out of a colour block, or a swing grazing the floor.
func _dash_has_ground() -> bool:
	if not player.SuperJumpNeedsGround:
		return true
	return state.onGround or state.dashStartedOnGround


func SuperJump() -> void:
	if state.Ducking and not movement.player_posture.can_stand():
		return
	var was_ducking: bool = state.Ducking or state.wavedashJumpTimer > 0.0
	var was_wavedash: bool = was_ducking and (state.dash_landed_from_air or state.wavedashJumpTimer > 0.0)
	state.wavedashJumpTimer = 0.0

	launch.prepare_jump(player.VarJumpTime)
	var velocity := Vector2(player.SuperJumpH * state.Facing, player.JumpSpeed)

	if was_wavedash:
		state.Ducking = false
		var lift := movement.get_lift_boost()
		velocity = Vector2(
			player.WavedashJumpH * state.Facing + lift.x,
			player.JumpSpeed * player.WavedashJumpYMult + lift.y
		)
	elif was_ducking:
		state.Ducking = false
		velocity.x *= player.DuckSuperJumpXMult
		velocity.y *= player.DuckSuperJumpYMult

	# Wavedash velocity already includes lift exactly once above.
	launch.commit(velocity, not was_wavedash)

	movement.player_posture.sync()
	state.launched = true

	state.movement_phase = (&"AIR_UP")

	state.dash_landed_from_air = false
	state.dash_refilled_after_air_landing = false

	if was_wavedash:
		movement.emit_movement_state(&"WAVEDASH")

	elif was_ducking:
		movement.emit_movement_state(&"HYPER JUMP")

	else:
		movement.emit_movement_state(&"SUPER JUMP")
