extends AnimatedSprite2D
class_name PlayerSweat

var player: PlayerRoot


func _ready() -> void:
	player = get_parent() as PlayerRoot
	sprite_frames = preload("res://Player/Visuals/Effects/Sweat.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The supplied 32px frames are anchored at the player's feet.
	offset = Vector2(0, -16)
	z_index = 5
	animation_finished.connect(_on_animation_finished)
	play("idle")


func _process(_delta: float) -> void:
	if player == null or player.movement.movement_state == null:
		return
	if not player.movement.movement_enabled:
		visible = false
		return
	visible = true
	var state := player.movement.movement_state
	flip_h = state.Facing < 0
	position = player.player_visual.exact_offset   # stay on the drawn player
	# Climb-jump sweat gets to finish after leaving the wall.
	if animation == &"jump" and is_playing():
		return
	var next: StringName = &"idle"
	if state.StateMachineState == player.StClimb:
		if not player.ClimbInfiniteStamina and state.Stamina <= player.ClimbTiredThreshold:
			next = &"danger"
		elif state.climbNoMoveTimer <= 0.0:
			if state.Speed.y < 0.0:
				next = &"climbLoop" if animation == &"climbLoop" else &"climb"
			elif not state.onGround:
				next = &"still"
	elif state.StateMachineState == player.StTether and player.movement.player_tether.is_wall_held():
		next = &"danger"
	if animation != next:
		play(next)


func play_climb_jump() -> void:
	visible = true
	play("jump")
	set_frame_and_progress(0, 0.0)


func _on_animation_finished() -> void:
	play("climbLoop" if animation == &"climb" else &"idle")
