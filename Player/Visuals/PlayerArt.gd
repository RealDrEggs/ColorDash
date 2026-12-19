extends Sprite2D
class_name PlayerArt

const DRESS_SHADER: Shader = preload("res://Shaders/PlayerTemplate.gdshader")
const ART_TEXTURE: Texture2D = preload("res://Player/Art/Template/Idle.png")
const DEFAULT_FRAMES: SpriteFrames = preload("res://Player/Art/Template/CharacterFrames.tres")

## Movement is in whole pixels, with the leftover kept for the next tick. The
## camera moves finer than that, so drawing the rounded position makes the player
## jiggle on screen. On: draw where the player really is. Looks only.
@export var draw_exact_position := true

@export var outline_refill_time: float = 0.25
@export var outline_settle_time: float = 0.12
@export var outline_charge_color: Color = Color("f2eee3")

@export var sprite_frames: SpriteFrames = DEFAULT_FRAMES
@export var color: Color = Color("f2ab37"):
	set(value):
		color = value
		_update_dress()

## Seconds to ease onto the pixel grid when an axis stops moving.
const EXACT_BLEND_TIME := 0.08

## How far the art is drawn from the player's rounded position (px).
var exact_offset := Vector2.ZERO
var _exact_blend := Vector2.ZERO
var _rest_position := Vector2.ZERO

var art_scale: float:
	get:
		return scale.x
var player: PlayerRoot
var animation: StringName = &"idle"
var animation_frame := 0
var _dress: ShaderMaterial
var _frame_elapsed := 0.0
var _animation_finished := false
var _ducked := false
var _last_facing := 1
var _turning := false
var _was_grounded := true
var _air_time := 0.0
var _landing_left := 0.0
var _immersed := false
var _outline_progress := 1.0
var _outline_flash := 0.0
var _outline_previous_ready := false
var _outline_initialized := false


func _ready() -> void:
	player = get_parent() as PlayerRoot
	_rest_position = position
	# After the player has moved, before the camera (100) looks at the art.
	process_physics_priority = 50
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if texture == null:
		texture = ART_TEXTURE
	if material is ShaderMaterial and (material as ShaderMaterial).shader == DRESS_SHADER:
		_dress = material.duplicate() as ShaderMaterial
	else:
		_dress = ShaderMaterial.new()
		_dress.shader = DRESS_SHADER
	var crt_defaults := {
		"crt_enabled": true,
		"scanlines": 0.12,
		"scanline_size": 8.0,
		"mask_strength": 0.08,
		"vignette": 0.0,
		"brightness": 1.07
	}
	for key in crt_defaults:
		if _dress.get_shader_parameter(key) == null:
			_dress.set_shader_parameter(key, crt_defaults[key])
	material = _dress
	_update_dress()
	_show_frame()


func _process(delta: float) -> void:
	if player == null or player.movement == null or player.movement.movement_state == null:
		return
	if player.get_death() != null and player.get_death().is_dead:
		return
	var state := player.movement.movement_state
	var available := state.Dashes > 0
	if not _outline_initialized:
		_outline_progress = 1.0 if available else 0.0
		_outline_initialized = true
	elif not available:
		_outline_progress = 0.0
		_outline_flash = 0.0
	elif not _outline_previous_ready:
		_outline_progress = 0.0
		_outline_flash = 1.0
	else:
		_outline_progress = minf(1.0, _outline_progress + delta / maxf(0.001, outline_refill_time))
	if available and _outline_progress >= 1.0:
		_outline_flash = move_toward(_outline_flash,0.0,delta/maxf(0.001,outline_settle_time))
	_outline_previous_ready = available
	if _dress != null:
		_dress.set_shader_parameter("dash_available", available)
		_dress.set_shader_parameter("outline_refill", _outline_progress)
		_dress.set_shader_parameter("outline_charge", _outline_flash)
		_dress.set_shader_parameter("outline_charge_color", color)
	var grounded := state.onGround
	if grounded:
		if not _was_grounded:
			_landing_left = 0.08
		_air_time = 0.0
	else:
		_air_time += delta
	_landing_left = maxf(0.0, _landing_left - delta)
	_was_grounded = grounded
	var desired := _movement_animation(state)
	if state.Facing != _last_facing:
		_last_facing = state.Facing
		if desired in [&"walk", &"jog", &"run"]:
			_play(&"run_turn", true)
			_turning = true
		elif desired in [&"crouch", &"crouch_sneak"]:
			_play(&"crouch_turn", true)
			_turning = true
		elif desired == &"jump":
			_play(&"jump_turn", true)
			_turning = true
	# Run/jump turns finish facing left; the crouch turn finishes facing right.
	var turn_matches := (
		(animation == &"run_turn" and desired in [&"walk", &"jog", &"run"])
		or (animation == &"crouch_turn" and desired in [&"crouch", &"crouch_sneak"])
		or (animation == &"jump_turn" and desired == &"jump")
	)
	if _turning and not _animation_finished and turn_matches:
		flip_h = state.Facing < 0 if animation == &"crouch_turn" else state.Facing > 0
		_advance_animation(delta)
		return
	_turning = false
	if desired == &"wall_slide":
		# This source pose faces left, unlike the pack's ordinary right-facing poses.
		var wall_direction := state.wallSlideDir if state.wallSlideDir != 0 else state.Facing
		if state.StateMachineState == player.StClimb and player.movement.player_grab.climb_dir != 0:
			wall_direction = player.movement.player_grab.climb_dir
		flip_h = wall_direction > 0
	else:
		flip_h = state.Facing < 0
	_play(desired)
	if desired == &"jump":
		# Jump strip: launch, rise, apex, fall, landing. Match the actual motion
		# rather than playing a complete jump on a fixed timer.
		var pose := 3
		if _immersed:
			pose = 1
		elif grounded:
			pose = 4
		elif _air_time < 0.07 and state.Speed.y < -25.0:
			pose = 0
		elif state.Speed.y < -25.0:
			pose = 1
		elif state.Speed.y < 25.0:
			pose = 2
		_set_pose(pose)
	else:
		_advance_animation(delta)


func _physics_process(delta: float) -> void:
	_update_exact_offset(delta)
	position = _rest_position + exact_offset


func _update_exact_offset(delta: float) -> void:
	exact_offset = Vector2.ZERO
	if (
		not draw_exact_position
		or player == null
		or player.movement == null
		or player.movement.movement_state == null
		or not player.movement.movement_enabled
		or player.get_death().is_dead
	):
		_exact_blend = Vector2.ZERO
		return
	var collision := player.movement.player_collision
	var leftover := Vector2(collision.xRemainder, collision.yRemainder)
	var speed := player.movement.movement_state.Speed
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		var moving := absf(speed[axis]) > 1.0
		_exact_blend[axis] = move_toward(_exact_blend[axis], 1.0 if moving else 0.0, delta / EXACT_BLEND_TIME)
		if is_zero_approx(leftover[axis]) or _exact_blend[axis] <= 0.0:
			continue
		# Never drawn into the wall or floor the player is pressed against.
		var step := Vector2.ZERO
		step[axis] = signf(leftover[axis])
		if not player.test_move(player.global_transform, step):
			exact_offset[axis] = leftover[axis] * _exact_blend[axis]


func _movement_animation(state: PlayerMovementState) -> StringName:
	if _immersed:
		return &"jump"
	if state.StateMachineState == player.StDash:
		return &"dash"
	if state.StateMachineState in [player.StSwim, player.StTether]:
		return &"jump"
	if state.StateMachineState == player.StClimb:
		return &"wall_slide"
	# Horizontal collision zeroes Speed on only the ticks that attempt a whole
	# pixel step. Subpixel acceleration between those ticks is not actual walking.
	if (
		state.onGround
		and state.moveX != 0
		and player.movement.player_collision.wall_contact(state.moveX, 1.0)
	):
		return &"crouch" if _ducked or state.Ducking else &"idle"
	if _ducked or state.Ducking:
		return &"crouch_sneak" if state.onGround and absf(state.Speed.x) > 1.0 else &"crouch"
	if not state.onGround:
		if state.wallSlideDir != 0 and state.Speed.y >= 0:
			return &"wall_slide"
		return &"jump"
	if _landing_left > 0.0 and absf(state.Speed.x) < 1.0:
		return &"jump"
	var speed := absf(state.Speed.x)
	if speed < 1.0:
		return &"idle"
	if speed < player.MaxRun * 0.45:
		return &"walk"
	if speed < player.MaxRun * 0.85:
		return &"jog"
	return &"run"


func _play(next: StringName, restart := false) -> void:
	if not sprite_frames.has_animation(next):
		next = &"idle"
	if next == animation and not restart:
		return
	animation = next
	animation_frame = 0
	_frame_elapsed = 0.0
	_animation_finished = false
	_show_frame()


func _set_pose(pose: int) -> void:
	animation_frame = clampi(pose, 0, sprite_frames.get_frame_count(animation) - 1)
	_frame_elapsed = 0.0
	_show_frame()


func _advance_animation(delta: float) -> void:
	if _animation_finished:
		return
	_frame_elapsed += delta
	var speed := sprite_frames.get_animation_speed(animation)
	if speed <= 0.0:
		return
	var duration := sprite_frames.get_frame_duration(animation, animation_frame) / speed
	while _frame_elapsed >= duration:
		_frame_elapsed -= duration
		if animation_frame + 1 < sprite_frames.get_frame_count(animation):
			animation_frame += 1
		elif sprite_frames.get_animation_loop(animation):
			animation_frame = 0
		else:
			_animation_finished = true
			break
		duration = sprite_frames.get_frame_duration(animation, animation_frame) / speed
	_show_frame()


func _show_frame() -> void:
	if sprite_frames != null and sprite_frames.has_animation(animation):
		texture = sprite_frames.get_frame_texture(animation, animation_frame)
	if _dress != null:
		var atlas := texture as AtlasTexture
		_dress.set_shader_parameter("frame_origin", atlas.region.position if atlas != null else Vector2.ZERO)


func _update_dress() -> void:
	if _dress != null:
		_dress.set_shader_parameter("dress_color", color)
		_dress.set_shader_parameter("outline_charge_color", color)
		_dress.set_shader_parameter(
			"highlight_color", Color("d8ddfa") if color.b > color.r else Color("faf5d8")
		)
	modulate.a = color.a


func set_block_tint(active: bool, tint: Color = Color.WHITE, opacity: float = 0.45) -> void:
	_immersed = active
	if _dress == null:
		return
	_dress.set_shader_parameter("block_tint_enabled", active)
	_dress.set_shader_parameter("block_tint_color", tint)
	_dress.set_shader_parameter("block_tint_opacity", opacity)


func set_ducked(duck: bool, _height_ratio: float = 1.0) -> void:
	# Crouch is supplied animation artwork, never a vertically squashed sprite.
	_ducked = duck


func effect_origin() -> Vector2:
	return to_global(get_rect().get_center())


func begin_outline_refill() -> void:
	_outline_progress = 0.0
	_outline_flash = 1.0
	_outline_previous_ready = true
	_outline_initialized = true
	if _dress != null:
		_dress.set_shader_parameter("outline_refill",0.0)
		_dress.set_shader_parameter("outline_charge",1.0)
