extends AnimatableBody2D
class_name TemporaryPlatform

enum PlatformType { VANISHING, FALLING }

@export_group("Type")

@export var platform_type: PlatformType = PlatformType.VANISHING

@export_group("References")

@export var visual: Node2D
@export var trigger_area: Area2D

@export_group("Vanishing")

@export var vanish_delay: float = 0.5
@export var respawn_delay: float = 1.5

@export_group("Falling")

@export var fall_delay: float = 0.5

@export var fall_gravity: float = 300.0

@export var max_fall_speed: float = 250.0

@export var despawn_after_falling: float = 10.0

@export_group("Feedback")

@export var shake_amount: float = 1.0
@export var shake_speed: float = 35.0

var _triggered: bool = false
var _vanished: bool = false

var _falling: bool = false
var _fall_velocity: float = 0.0
var _fall_time: float = 0.0

var _shake_time: float = 0.0
var _visual_start_position: Vector2 = Vector2.ZERO

var _original_collision_layer: int = 0


func _ready() -> void:
	sync_to_physics = false

	_original_collision_layer = (collision_layer)

	if visual != null:
		_visual_start_position = (visual.position)

	if trigger_area == null:
		push_error("TemporaryPlatform: Trigger Area is not assigned.")

		return

	trigger_area.body_entered.connect(_on_trigger_body_entered)


func _process(delta: float) -> void:
	if not _triggered:
		return

	if _vanished:
		return

	if _falling:
		return

	if visual == null:
		return

	_shake_time += delta

	var shake_x: float = sin(_shake_time * shake_speed) * shake_amount

	visual.position = (_visual_start_position + Vector2(shake_x, 0.0))


func _physics_process(delta: float) -> void:
	if platform_type != PlatformType.FALLING:
		return

	if not _falling:
		return

	_fall_time += delta

	_fall_velocity += (fall_gravity * delta)

	_fall_velocity = min(_fall_velocity, max_fall_speed)

	var motion: Vector2 = Vector2(0.0, _fall_velocity * delta)

	var collision: KinematicCollision2D = move_and_collide(motion)

	if collision != null:
		var collision_normal: Vector2 = collision.get_normal()

		if collision_normal.y < -0.5:
			_land()

			return

	if despawn_after_falling > 0.0 and _fall_time >= despawn_after_falling:
		_despawn()


func _on_trigger_body_entered(body: Node2D) -> void:
	if _triggered:
		return

	if not body is PlayerRoot:
		return

	match platform_type:
		PlatformType.VANISHING:
			_start_vanish_cycle()

		PlatformType.FALLING:
			_start_fall_cycle()


func _start_vanish_cycle() -> void:
	_triggered = true
	_shake_time = 0.0

	if trigger_area != null:
		trigger_area.set_deferred("monitoring", false)

	await get_tree().create_timer(vanish_delay, false).timeout

	if not is_inside_tree():
		return

	_vanish()

	await get_tree().create_timer(respawn_delay, false).timeout

	if not is_inside_tree():
		return

	_respawn()


func _start_fall_cycle() -> void:
	_triggered = true
	_shake_time = 0.0

	if trigger_area != null:
		trigger_area.set_deferred("monitoring", false)

	await get_tree().create_timer(fall_delay, false).timeout

	if not is_inside_tree():
		return

	_start_falling()


func _start_falling() -> void:
	_reset_visual()

	_falling = true
	_fall_velocity = 0.0
	_fall_time = 0.0


func _land() -> void:
	_falling = false
	_fall_velocity = 0.0

	_triggered = false

	_reset_visual()


func _vanish() -> void:
	_vanished = true

	_reset_visual()

	if visual != null:
		visual.visible = false

	collision_layer = 0


func _respawn() -> void:
	_vanished = false

	collision_layer = (_original_collision_layer)

	if visual != null:
		visual.visible = true

	_reset_visual()

	_triggered = false

	if trigger_area != null:
		trigger_area.set_deferred("monitoring", true)


func _despawn() -> void:
	_reset_visual()

	queue_free()


func _reset_visual() -> void:
	if visual == null:
		return

	visual.position = (_visual_start_position)
