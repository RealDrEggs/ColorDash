extends RefCounted
class_name PlayerLight
## How light rays act on the player (see Environment/Lights/).
## before_state(): find the rays the body centre is in, tick KillLight
##   exposure, and turn gravity off if a GravityField has the player.
## after_state(): steer speed along the field (only in the normal state, so
##   dashes, climbing and swimming are untouched).

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState

var field: GravityField = null
## Highest KillLight exposure on the player this tick (0..1), for debug readouts.
var danger := 0.0


func setup(
	source_player: PlayerRoot,
	source_movement: PlayerMovement,
	source_state: PlayerMovementState
) -> void:
	player = source_player
	movement = source_movement
	state = source_state


func _center() -> Vector2:
	return player.global_position + player.global_transform.basis_xform(
		movement.player_posture.normal_position
	)


func _current_color() -> int:
	var system := ColorSystemRoot.instance
	if system == null or system.color_state == null:
		return -1
	return system.color_state.current_color


func before_state(delta: float) -> void:
	field = null
	danger = 0.0
	state.in_gravity_field = false
	var death := player.get_death()
	var bridge := player.get_ejection_bridge()
	var paused := (
		(death != null and death.is_dead)
		or (bridge != null and bridge.is_color_transaction_active)
	)
	var color := _current_color()
	var centre := _center()
	for node in player.get_tree().get_nodes_in_group(LightRay.GROUP):
		var ray := node as LightRay
		if ray == null or not ray.is_visible_in_tree():
			continue
		var inside := not paused and ray.contains_point(centre)
		if ray is KillLight:
			var kill := ray as KillLight
			if kill.tick_exposure(inside and kill.harms(color), delta):
				death.die()
				return
			danger = maxf(danger, kill.exposure_ratio())
		elif ray is GravityField:
			ray.set_player_inside(inside)
			if inside and field == null:
				field = ray as GravityField
	if field != null and state.StateMachineState == player.StNormal:
		state.in_gravity_field = true


func after_state(delta: float) -> void:
	if field == null or state.StateMachineState != player.StNormal:
		return
	var axis := field.carry_direction(_center(), _current_color())
	var along := state.Speed.dot(axis)
	var perp := state.Speed - axis * along
	along = move_toward(along, field.field_speed, field.field_accel * delta)
	# No gravity in the field: vertical drift left over across it fades out.
	# (Horizontal stays under the player's normal run/air control.)
	perp.y = move_toward(perp.y, 0.0, field.field_accel * delta)
	state.Speed = axis * along + perp
	state.onGround = false if along * axis.y < 0.0 else state.onGround
