extends RefCounted
class_name PlayerNormalState
## The authored Normal state. It decides which action wins this frame but
## never writes the active state itself; PlayerMovement applies its result.

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState


func setup(
	source_player: PlayerRoot, source_movement: PlayerMovement, source_state: PlayerMovementState
) -> void:
	player = source_player
	movement = source_movement
	state = source_state


func update(delta: float) -> int:
	var exit_bridge := player.get_ejection_bridge()
	if exit_bridge != null and exit_bridge.try_exit_jump():
		return player.StNormal
	if state.onGround and movement.player_dash.ApplyUltraLanding():
		return player.StNormal
	if state.onGround:
		movement.player_dash.ApplyWavedashLanding()
	if state.wavedashJumpTimer > 0.0 and movement.player_super_jump.CanSuperJump():
		movement.player_super_jump.SuperJump()
		return player.StNormal
	movement.player_posture.update_normal()
	if state.wasOnGround and not state.onGround and state.Speed.y >= 0.0:
		state.Speed.y = minf(state.Speed.y, movement.player_platform.lift_boost.y)
	if movement.player_grab.CanGrab():
		return movement.player_grab.StartGrab()
	if movement.player_dash.CanDash():
		return movement.player_dash.StartDash()
	movement.player_move.update(delta)
	if movement.player_jump.update(delta):
		return player.StNormal
	movement.player_wall_jump.TryWallJump()
	return player.StNormal
