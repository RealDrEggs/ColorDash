extends Camera2D
class_name CameraShake

## SMOOTH: one soft push that fades out.
## SNAPPY: sharp back-and-forth jumps along the dash, then a clean stop.
enum Style { SMOOTH, SNAPPY }

@export var shake_style: Style = Style.SMOOTH
## Scales every shake, in both styles. 0 turns shake off.
@export_range(0.0, 2.0, 0.05) var shake_amount: float = 1.0

@export_group("References")

@export var room_transition: RoomTransition

@export_group("Snappy Style")

@export_range(0.0, 8.0, 0.25, "suffix:game px") var snappy_distance: float = 1.0
@export_range(0.02, 1.0, 0.01, "suffix:s") var snappy_time: float = 0.2
## Time between jumps. Lower = faster rattle.
@export_range(0.02, 0.2, 0.01, "suffix:s") var snappy_interval: float = 0.04

@export_group("Smooth Style")

@export var dash_strength_px: float = 8.0
@export var dash_time: float = 0.10

@export var max_offset_px: float = 30.0

@export var directional_ratio: float = 0.85
@export var noise_ratio: float = 0.15
@export var noise_px_cap: float = 3.0

@export var decay_curve_power: float = 2.0

# How quickly the camera responds to the shake target.
#
# Higher = sharper / jerkier.
# Lower = softer / heavier.
@export var shake_response_speed: float = 32.0

# How quickly the camera settles back to zero
# after the active shake is finished.
@export var shake_return_speed: float = 24.0

# Once the remaining shake is this tiny,
# force it completely back to zero.
@export var shake_deadband_px: float = 0.20

var _dir: Vector2 = Vector2.ZERO

var _strength_px: float = 0.0

var _time_left: float = 0.0
var _duration: float = 0.0
var _snap_timer: float = 0.0
var _snap_sign: float = 1.0

# Shake offsets are stored in output pixels, converted to world units when applied.
var _current_offset: Vector2 = Vector2.ZERO
var _shake_player: WeakRef


func _ready() -> void:
	PlayerEvents.dash_direction_set.connect(_on_dash_direction_set)
	PlayerEvents.wall_jumped.connect(_on_wall_jump)
	PlayerEvents.super_wall_jumped.connect(_on_wall_jump)
	PlayerEvents.hyper_wall_jumped.connect(_on_wall_jump)

	if room_transition != null:
		room_transition.camera = self


func _on_dash_direction_set(player: PlayerRoot, direction: Vector2) -> void:
	_shake_player = weakref(player)
	if shake_style == Style.SNAPPY:
		_start_shake(direction, snappy_distance, snappy_time)
	else:
		_start_shake(direction, dash_strength_px, dash_time)


func _on_wall_jump(player: PlayerRoot) -> void:
	if _shake_player == null or _shake_player.get_ref() != player:
		return
	# A jump has cancelled the dash. Stop generating noise; ease any existing
	# offset back to zero rather than adding a second kick or snapping the view.
	_time_left = 0.0
	_strength_px = 0.0


func _start_shake(dir: Vector2, strength_px: float, time: float) -> void:
	_dir = (dir.normalized() if dir.length() > 0.001 else Vector2.ZERO)

	_strength_px = maxf(0.0, strength_px)

	_duration = maxf(0.001, time)

	_time_left = _duration
	_snap_timer = 0.0
	_snap_sign = 1.0


func _physics_process(delta: float) -> void:
	if shake_style == Style.SNAPPY:
		_update_snappy(delta)
		return
	if _time_left > 0.0 and _strength_px > 0.0:
		_update_active_shake(delta)

	else:
		_update_return(delta)

	_apply_offset()


func _update_snappy(delta: float) -> void:
	# A little slack, so 0.2 s is not one tick longer from float rounding.
	if _time_left <= 0.0001 or _strength_px <= 0.0:
		_time_left = 0.0
		_current_offset = Vector2.ZERO
		offset = Vector2.ZERO
		return
	_time_left -= delta
	_snap_timer -= delta
	if _snap_timer <= 0.0:
		_snap_timer += snappy_interval
		offset = CameraPixelGrid.snap_position(_dir * _snap_sign * _strength_px * shake_amount, zoom)
		_snap_sign = -_snap_sign


func _update_active_shake(delta: float) -> void:
	_time_left = maxf(0.0, _time_left - delta)

	var t: float = _time_left / _duration

	var falloff: float = pow(t, decay_curve_power)

	var dir_part: Vector2 = _dir * (_strength_px * directional_ratio)

	var jitter: Vector2 = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))

	var noise_amt: float = minf(noise_px_cap, _strength_px * noise_ratio)

	var noise_part: Vector2 = jitter * noise_amt

	var target_offset: Vector2 = (dir_part + noise_part) * falloff

	if target_offset.length() > max_offset_px:
		target_offset = (target_offset.normalized() * max_offset_px)

	var response_weight: float = 1.0 - exp(-shake_response_speed * delta)

	_current_offset = (_current_offset.lerp(target_offset, response_weight))


func _update_return(delta: float) -> void:
	if _current_offset.length() <= shake_deadband_px:
		_current_offset = Vector2.ZERO
		return

	var return_weight: float = 1.0 - exp(-shake_return_speed * delta)

	_current_offset = (_current_offset.lerp(Vector2.ZERO, return_weight))


func _apply_offset() -> void:
	var pixels_per_unit := Vector2(maxf(absf(zoom.x), 0.001), maxf(absf(zoom.y), 0.001))
	offset = CameraPixelGrid.snap_position(_current_offset * shake_amount / pixels_per_unit, zoom)


