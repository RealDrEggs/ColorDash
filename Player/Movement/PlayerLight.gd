extends RefCounted
class_name PlayerLight
## How SpotLights act on the player (see Environment/Lights/SpotLight.gd).
## before_state(): find the lights the body centre is in, tick KILL exposure,
##   and turn gravity off if a BEAM light has the player.
## after_state(): steer speed along the beam (only in the normal state, so
##   dashes, climbing and swimming are untouched).

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState

var beam: SpotLight = null
## Highest KILL exposure on the player this tick (0..1), for debug readouts.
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
	beam = null
	danger = 0.0
	state.light_beam_active = false
	var death := player.get_death()
	var bridge := player.get_ejection_bridge()
	var paused := (
		(death != null and death.is_dead)
		or (bridge != null and bridge.is_color_transaction_active)
	)
	var color := _current_color()
	var centre := _center()
	for node in player.get_tree().get_nodes_in_group(SpotLight.GROUP):
		var light := node as SpotLight
		if light == null or not light.is_visible_in_tree():
			continue
		var inside := not paused and light.contains_point(centre)
		if light.mode == SpotLight.Mode.KILL:
			if light.tick_exposure(inside and light.harms(color), delta):
				death.die()
				return
			danger = maxf(danger, light.exposure_ratio())
		else:
			light.set_player_inside(inside)
			if inside and beam == null:
				beam = light
	if beam != null and state.StateMachineState == player.StNormal:
		state.light_beam_active = true


func after_state(delta: float) -> void:
	if beam == null or state.StateMachineState != player.StNormal:
		return
	var axis := beam.beam_direction(_center(), _current_color())
	var along := state.Speed.dot(axis)
	var perp := state.Speed - axis * along
	along = move_toward(along, beam.beam_speed, beam.beam_accel * delta)
	# No gravity in the beam: vertical drift left over across the beam fades out.
	# (Horizontal stays under the player's normal run/air control.)
	perp.y = move_toward(perp.y, 0.0, beam.beam_accel * delta)
	state.Speed = axis * along + perp
	state.onGround = false if along * axis.y < 0.0 else state.onGround
