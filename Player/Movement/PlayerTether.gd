extends RefCounted
class_name PlayerTether
## ColorTether state: orbit an anchor like a clock hand.
##
## Rules (designed for predictability, Celeste-style):
## - Attach: the player is the anchor's colour AND their TetherCatchBox touches
##   its ring. No button needed. Blocked for TetherRegrabLockTime after
##   leaving that anchor, unless the player swaps colour away and back.
## - Orbit radius = distance at the moment of attaching (no snapping/teleport).
##   Caught from outside the ring, it reels in to the ring at TetherReelSpeed.
## - After a colour swap lets go, swapping back within TetherRecatchTime also
##   catches up to TetherRecatchMargin outside the ring. Orbits sit on the ring's
##   edge, so a release leaves it within a frame and a quick double swap would
##   otherwise always miss.
## - Direction comes from how the player was moving around the anchor
##   (e.g. above it moving right = clockwise, below it moving right =
##   counter-clockwise). Not moving / moving straight at it: facing decides
##   (facing right = clockwise).
## - For TetherDirectionGraceTime after attaching, held direction overrides
##   that: it acts like a push on a lever around the anchor (right while below
##   the centre line = counter-clockwise, under; right while above = clockwise).
## - Speed: starts at the entry speed along the circle, then approaches
##   TetherOrbitSpeed at a fixed rate, so every orbit settles to the same speed.
##   Directional input has no effect while tethered.
## - Hitting a wall reverses the direction.
## - Leave: Jump if TetherJumpReleases is on (tangent speed + jump boost), swap colour (tangent speed, no
##   boost), or Dash (ordinary dash). Attaching refills the dash.
##
## COLOR_SPIN anchors (ColorTether.behavior) differ:
## - Attach: either colour. The TetherRegrabLockTime cooldown always runs in full;
##   swapping colour does not clear it.
## - Direction comes only from the player's colour (yellow = clockwise,
##   blue = counter-clockwise). Swapping turns the swing around at the same speed.
## - A wall holds the swing still for TetherWallHoldTime (the player sweats).
##   Swap in that time to swing back the other way, or the tether lets go.
## - Leave: Jump, Dash, or running out of wall hold time.

## Swing speed that counts as having left the wall (px/s).
const WALL_CLEAR_SPEED := 40.0

var player: PlayerRoot
var movement: PlayerMovement
var state: PlayerMovementState
var dash: PlayerDash

var active: ColorTether
var _radius := 0.0
var _angle := 0.0
var _direction := 1.0          # +1 clockwise on screen, -1 counter-clockwise
var _speed := 0.0              # along the circle, px/s
var _blocked_frames := 0
var _wall_held := false        # COLOR_SPIN: pressed against a wall this frame
var _wall_hold_time := 0.0
var _direction_grace := 0.0
var _regrab_lock_timer := 0.0
var _last_color := -1
var _locked: WeakRef
var _recatch_timer := 0.0      # > 0 shortly after a colour swap let go of _locked


func setup(
	source_player: PlayerRoot,
	source_movement: PlayerMovement,
	source_state: PlayerMovementState,
	source_dash: PlayerDash
) -> void:
	player = source_player
	movement = source_movement
	state = source_state
	dash = source_dash


func _center_offset() -> Vector2:
	# Body centre of the authored collider, so the orbit is around the body.
	return player.global_transform.basis_xform(movement.player_posture.normal_position)


func _center() -> Vector2:
	return player.global_position + _center_offset()


func _current_color() -> int:
	var system := ColorSystemRoot.instance
	if system == null or system.color_state == null:
		return -1
	return system.color_state.current_color


func update_timers(delta: float) -> void:
	# Something else took over mid-swing (e.g. a colour block ejected the player).
	if active != null and state.StateMachineState != player.StTether:
		_clear()
	_regrab_lock_timer = maxf(0.0, _regrab_lock_timer - delta)
	_recatch_timer = maxf(0.0, _recatch_timer - delta)
	# A deliberate colour swap clears the lock: swap away and back to re-grab now.
	var color := _current_color()
	if color != _last_color:
		_last_color = color
		var anchor := _locked.get_ref() as ColorTether if _locked != null else null
		if is_instance_valid(anchor) and anchor.spins_by_color():
			return
		if _regrab_lock_timer > 0.0 and _locked != null:
			var locked := _locked.get_ref() as ColorTether
			if is_instance_valid(locked):
				locked.finish_lock_fast()
		_regrab_lock_timer = 0.0


## Distance from a point to the nearest part of the player's catch box.
func _catch_distance(point: Vector2) -> float:
	var size := player.TetherCatchBox
	var top_left := player.global_position - Vector2(size.x * 0.5, size.y)
	return point.distance_to(point.clamp(top_left, top_left + size))


## The anchor the player would attach to this frame, or null.
func find_candidate() -> ColorTether:
	var bridge := player.get_ejection_bridge()
	if bridge != null and bridge.is_color_transaction_active:
		return null
	var color := _current_color()
	var centre := _center()
	var best: ColorTether = null
	var best_distance := INF
	for node in player.get_tree().get_nodes_in_group(ColorTether.GROUP):
		var anchor := node as ColorTether
		if anchor == null or (anchor.tether_color != color and not anchor.spins_by_color()):
			continue
		if _regrab_lock_timer > 0.0 and _locked != null and _locked.get_ref() == anchor:
			continue
		var distance := centre.distance_to(anchor.global_position)
		var reach := anchor.radius
		if _recatch_timer > 0.0 and _locked != null and _locked.get_ref() == anchor:
			reach += player.TetherRecatchMargin
		if _catch_distance(anchor.global_position) <= reach and distance < best_distance:
			best = anchor
			best_distance = distance
	return best


func StartTether(anchor: ColorTether) -> int:
	active = anchor
	var offset := _center() - anchor.global_position
	_radius = maxf(offset.length(), player.TetherMinRadius)
	if offset.length() < 0.01:
		offset = Vector2.UP
	_angle = offset.angle()
	var velocity := state.Speed
	var cross := offset.x * velocity.y - offset.y * velocity.x
	if absf(cross) < 0.001 * maxf(1.0, offset.length()):
		_direction = 1.0 if state.Facing >= 0 else -1.0
	else:
		_direction = signf(cross)
	# All incoming momentum is redirected along the circle (not just the part
	# already tangent to it), so high-speed entries keep their speed and then
	# bleed it off toward TetherOrbitSpeed in TetherUpdate.
	_speed = minf(velocity.length(), player.TetherMaxEntrySpeed)
	_blocked_frames = 0
	_wall_held = false
	_wall_hold_time = 0.0
	if anchor.spins_by_color():
		_direction = ColorTether.spin_direction(_current_color())
		_direction_grace = 0.0
	else:
		_direction_grace = player.TetherDirectionGraceTime
		_apply_direction_input()

	movement.player_posture.set_ducking(false)
	movement.player_grab.cancel_hop()
	var bridge := player.get_ejection_bridge()
	if bridge != null:
		bridge.cancel_exit_window()
	dash.RefillDash()
	# A jump/dash buffered before attaching must not instantly release.
	movement.player_input.consume_jump()
	movement.player_input.consume_dash()
	state.Speed = Vector2.ZERO
	state.AutoJump = false
	state.varJumpTimer = 0.0
	state.jumpGraceTimer = 0.0
	state.dashAttackTimer = 0.0
	state.dashPending = false
	state.wavedashJumpTimer = 0.0
	state.ultraDashEligible = false
	state.ultraGroundGraceTimer = 0.0
	state.forceMoveXTimer = 0.0
	state.onGround = false
	movement.player_collision.xRemainder = 0.0
	movement.player_collision.yRemainder = 0.0
	active.attached_point = _center()
	state.movement_phase = &"TETHER"
	movement.emit_movement_state(&"TETHER")
	return player.StTether


## During the grace window, held input picks the direction: the sign of the
## torque a push in that direction would apply around the anchor. Only the sign
## matters, so being even slightly below the centre line while holding right
## still swings underneath. No input (or pushing straight at the anchor) keeps
## the momentum-based choice.
func _apply_direction_input() -> void:
	if _direction_grace <= 0.0:
		return
	var input := Vector2(state.moveX, state.moveY)
	if input == Vector2.ZERO:
		return
	var offset := _center() - active.global_position
	var cross := offset.x * input.y - offset.y * input.x
	if absf(cross) < 0.5:   # pushing (almost) straight along the radius
		return
	_direction = signf(cross)


## From the player's body to the anchor they are swinging around; zero when free.
func get_anchor_offset() -> Vector2:
	if not is_instance_valid(active) or state.StateMachineState != player.StTether:
		return Vector2.ZERO
	return active.global_position - _center()


## Stuck against a wall and about to lose the tether (the sweat warning).
func is_wall_held() -> bool:
	return is_instance_valid(active) and _wall_held


## Speed along the circle (px/s) while attached, for debug readouts.
func get_swing_speed() -> float:
	return _speed if is_instance_valid(active) else 0.0


## How letting go right now would play out, from the swing speed:
## NORMAL (at/below TetherOrbitSpeed): capped exit, TetherJumpBoostY.
## FAST (above orbit speed, below DashSpeed): capped exit, TetherFastJumpBoostY.
## ZOOM (DashSpeed or more): full swing speed carried out, TetherFastJumpBoostY.
func get_release_tier() -> StringName:
	if _speed >= player.DashSpeed:
		return &"ZOOM"
	if _speed > player.TetherOrbitSpeed + 0.5:
		return &"FAST"
	return &"NORMAL"


## Rotation rate (degrees/s, + = clockwise) while attached, for debug readouts.
func get_rotation_speed_deg() -> float:
	if not is_instance_valid(active) or _radius <= 0.0:
		return 0.0
	return rad_to_deg(_direction * _speed / _radius)


## Unit vector along the circle in the current direction of travel.
func _tangent() -> Vector2:
	return Vector2(-sin(_angle), cos(_angle)) * _direction


func TetherUpdate(delta: float) -> int:
	if not is_instance_valid(active):
		return _release(false)
	if active.spins_by_color():
		var spin := ColorTether.spin_direction(_current_color())
		if spin != _direction:
			_direction = spin
			# Peeling off a wall takes a few frames, so a last-moment swap must count.
			_wall_hold_time = 0.0
	elif _current_color() != active.tether_color:
		var next := _release(false)
		_recatch_timer = player.TetherRecatchTime
		return next
	if state.jump_pressed:
		if player.TetherJumpReleases:
			return _release(true)
		# Swallow it so a press made while tethered can't fire after letting go.
		movement.player_input.consume_jump()
	if dash.CanDash():
		match player.TetherDashMode:
			0:  # BREAK_OUT
				_release(false)
				return dash.StartDash()
			1:  # SPEED_UP
				movement.player_input.consume_dash()
				state.Dashes = max(0, state.Dashes - 1)
				_speed += player.TetherDashBoost
			_:  # IGNORE
				movement.player_input.consume_dash()
	elif state.dash_pressed and player.TetherDashMode != 0:
		movement.player_input.consume_dash()

	_apply_direction_input()
	_direction_grace = maxf(0.0, _direction_grace - delta)

	# Outside the direction grace window, input does not affect the orbit: it always settles to one fixed speed.
	var rate := player.TetherOverspeedDecel if _speed > player.TetherOrbitSpeed else player.TetherAccel
	_speed = move_toward(_speed, player.TetherOrbitSpeed, rate * delta)

	if _radius > active.radius:
		_radius = move_toward(_radius, maxf(active.radius, player.TetherMinRadius), player.TetherReelSpeed * delta)
	var next_angle := _angle + _direction * _speed / _radius * delta
	var goal := active.global_position + Vector2.from_angle(next_angle) * _radius - _center_offset()
	var motion := goal - player.global_position
	var steps := maxi(1, ceili(motion.length()))
	var hit := false
	for step in steps:
		if player.move_and_collide(motion / steps) != null:
			hit = true
			break
		CelesteSpike.check_player(player)
		if player.get_death().is_dead:
			return ForceDetach()
	# Follow where the body actually is (a wall may have stopped it early).
	_angle = (_center() - active.global_position).angle()
	if hit and active.spins_by_color():
		_speed = 0.0
		_wall_held = true
		_wall_hold_time += delta
		if _wall_hold_time >= player.TetherWallHoldTime:
			return _release(false)
	elif hit:
		_direction = -_direction
		_blocked_frames += 1
		if _blocked_frames > 2:
			return _release(false)   # wedged between solids: let go cleanly
	else:
		_blocked_frames = 0
		_wall_held = false
		# Only a real swing earns a fresh hold, not a twitch against the wall.
		if _speed > WALL_CLEAR_SPEED:
			_wall_hold_time = 0.0

	active.attached_point = _center()
	state.Speed = Vector2.ZERO
	state.onGround = false
	return player.StTether


## Leave with no exit velocity (death, respawn, room change).
func ForceDetach() -> int:
	_clear()
	state.Speed = Vector2.ZERO
	return player.StNormal


func _release(with_jump: bool) -> int:
	var tier := get_release_tier()
	var exit := _tangent() * _speed
	# NORMAL / FAST: horizontal exit is capped. ZOOM: keep the full swing speed.
	if tier != &"ZOOM" and player.TetherExitMaxX > 0.0:
		exit.x = clampf(exit.x, -player.TetherExitMaxX, player.TetherExitMaxX)
	var boost := player.TetherJumpBoostY if tier == &"NORMAL" else player.TetherFastJumpBoostY
	_clear()
	state.Speed = exit
	# A swing grazing the floor refreshes coyote time; don't carry it off the swing.
	state.jumpGraceTimer = 0.0
	if with_jump:
		movement.player_input.consume_jump()
		state.Speed.y = minf(state.Speed.y, player.JumpSpeed) + boost
		state.varJumpSpeed = state.Speed.y
		state.varJumpTimer = player.VarJumpTime
		state.AutoJump = false
		state.jumpGraceTimer = 0.0
		state.movement_phase = &"JUMP"
		movement.emit_movement_state(&"JUMP")
	else:
		state.movement_phase = &"AIR_UP" if state.Speed.y < 0.0 else &"AIR_DOWN"
	return player.StNormal


func _clear() -> void:
	if is_instance_valid(active):
		active.attached_point = null
		active.start_lock(player.TetherRegrabLockTime)
		_locked = weakref(active)
	active = null
	_direction_grace = 0.0
	_recatch_timer = 0.0
	_regrab_lock_timer = player.TetherRegrabLockTime
