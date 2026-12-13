extends Node
class_name PlayerMovementSFX

# Retained for compatibility with existing player scene overrides.
@export var dash_sfx: AudioStreamPlayer
@export var jump_sfx: AudioStreamPlayer
@export var landed_sfx: AudioStreamPlayer
@export var movement_volume_db := -9.0
## Volume of the "dash is back" sound (Sound/Sfx/Movement/dash_refill.wav).
@export var dash_refill_volume_db := -6.0:
	set(value):
		dash_refill_volume_db = value
		if refill != null:
			refill.volume_db = value
var refill: AudioStreamPlayer
var _last_dashes := -1
var player: PlayerRoot
var sounds: Dictionary = {}
var voice: AudioStreamPlayer
var slide: AudioStreamPlayer
var step_distance := 0.0
var hand_time := 0.0
var previous_position := Vector2.ZERO
var ducked := false
var last_sample := ""
const DIRECTORY := "res://Sound/Sfx/Movement/"
const SURFACES := {"snow":"04_snow", "grass":"07_grass", "dirt":"00_dirt", "wood":"03_wood", "stone":"01_brick", "dream":"02_dreamblockactive"}

func _ready() -> void:
	player = get_parent() as PlayerRoot
	voice = AudioStreamPlayer.new()
	voice.max_polyphony = 8
	voice.volume_db = movement_volume_db
	add_child(voice)
	slide = AudioStreamPlayer.new()
	slide.volume_db = movement_volume_db - 9.0
	add_child(slide)
	refill = AudioStreamPlayer.new()
	refill.volume_db = dash_refill_volume_db
	refill.stream = load(DIRECTORY + "dash_refill.wav")
	add_child(refill)
	for file in ResourceLoader.list_directory(DIRECTORY):
		if file.ends_with(".wav"):
			sounds[file] = load(DIRECTORY + file)
	var sample := sounds.get("wallslide_general.wav") as AudioStreamWAV
	if sample != null:
		sample = sample.duplicate()
		sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sample.loop_end = roundi(sample.get_length() * sample.mix_rate)
		slide.stream = sample
	var events := get_node("/root/PlayerEvents")
	events.movement_state_changed.connect(_on_action)
	events.dash_direction_set.connect(_on_dash_direction)
	events.climb_started.connect(_on_grab)
	events.climb_ended.connect(_on_release)
	events.climb_hopped.connect(_on_hop)
	events.player_died.connect(_on_death)
	previous_position = player.global_position

func play_sound(prefix: String) -> void:
	var choices: Array[String] = []
	for file: String in sounds:
		if file == prefix + ".wav" or (file.begins_with(prefix + "_") and (file.trim_prefix(prefix + "_").left(1).is_valid_int() or prefix == "jump_superwall")):
			choices.append(file)
	if choices.is_empty():
		return
	if choices.size() > 1:
		choices.erase(last_sample)
	last_sample = choices.pick_random()
	voice.stream = sounds[last_sample]
	voice.play()

func _surface(wall: bool = false) -> String:
	var state := player.movement.movement_state
	var shape := player.get_node("CollisionShape2D") as CollisionShape2D
	var rectangle := shape.shape as RectangleShape2D
	var half := rectangle.size * shape.global_scale.abs() * 0.5
	var center := shape.global_position
	var direction := Vector2(float(state.Facing), 0) if wall else Vector2.DOWN
	var edge := center + direction * (half.x if wall else half.y)
	for offset in [0.0, -2.0, 2.0]:
		var tangent := Vector2(0, offset) if wall else Vector2(offset, 0)
		var query := PhysicsRayQueryParameters2D.create(edge + tangent - direction * 2, edge + tangent + direction * 5, player.collision_mask, [player.get_rid()])
		var hit := player.get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var body: Object = hit.collider
		if body is TileMapLayer:
			# Physics quadrants merge tile bodies. Resolve at the contact point,
			# and prefer the visually upper layer when authored grounds overlap.
			var point := PhysicsPointQueryParameters2D.new()
			point.position = hit.position + direction * 0.5
			point.collision_mask = player.collision_mask
			point.exclude = [player.get_rid()]
			var chosen: TileMapLayer = null
			var material := ""
			for contact in player.get_world_2d().direct_space_state.intersect_point(point, 32):
				var layer := contact.collider as TileMapLayer
				if layer == null or layer.tile_set.get_custom_data_layer_by_name("surface") < 0:
					continue
				var cell := layer.local_to_map(layer.to_local(point.position))
				var data := layer.get_cell_tile_data(cell)
				if data == null:
					continue
				var surface := str(data.get_custom_data("surface"))
				if not SURFACES.has(surface):
					continue
				if chosen == null or layer.z_index > chosen.z_index or (layer.z_index == chosen.z_index and layer.is_greater_than(chosen)):
					chosen = layer
					material = surface
			if chosen != null:
				return SURFACES[material]
		if body is PaintedColorRegion:
			return "02_dreamblockactive"
	return "01_brick"

func _on_action(who: PlayerRoot, action: StringName) -> void:
	if who != player:
		return
	match action:
		&"RESPAWN": _on_respawn(player)
		&"JUMP": play_sound("jump")
		&"SUPER JUMP": play_sound("jump_super")
		&"WAVEDASH", &"HYPER JUMP": play_sound("jump_superslide")
		&"WALL JUMP": play_sound("jump_wall_left" if player.movement.movement_state.Facing < 0 else "jump_wall_right")
		&"SUPER WALL JUMP", &"HYPER WALL JUMP": play_sound("jump_superwall")
		&"LANDED":
			play_sound("land_" + _surface())
			step_distance = 0.0

func _on_dash_direction(who: PlayerRoot, _direction: Vector2) -> void:
	if who == player and dash_sfx != null:
		dash_sfx.play()

func _on_grab(who: PlayerRoot) -> void:
	if who == player:
		play_sound("grab_" + _surface(true))
		hand_time = 0.0

func _on_release(who: PlayerRoot) -> void:
	if who == player and not player.get_death().is_dead:
		play_sound("grab_letgo")

func _on_hop(who: PlayerRoot) -> void:
	if who == player:
		play_sound("climb_ledge")

func _on_death(who: PlayerRoot) -> void:
	if who == player:
		voice.stop()
		slide.stop()
		play_sound("death")

func _on_respawn(who: PlayerRoot) -> void:
	if who == player:
		step_distance = 0.0
		previous_position = player.global_position
		play_sound("revive")

## Plays when the dash comes back (count goes up), wherever the refill came
## from: landing, colour blocks, water, tether, room change.
## Not on respawn: while dead the count isn't tracked.
func _check_dash_refill(state: PlayerMovementState) -> void:
	if player.get_death().is_dead:
		_last_dashes = -1
		return
	if _last_dashes >= 0 and state.Dashes > _last_dashes and refill.stream != null:
		refill.play()
	_last_dashes = state.Dashes

func _physics_process(delta: float) -> void:
	var distance := player.global_position.distance_to(previous_position)
	previous_position = player.global_position
	if player.movement.movement_state == null:
		return
	var state := player.movement.movement_state
	var bridge := player.get_ejection_bridge()
	var active := player.movement.movement_enabled and not player.get_death().is_dead and not bridge.is_color_transaction_active
	_check_dash_refill(state)
	if active and state.Ducking != ducked and state.onGround:
		play_sound("duck" if state.Ducking else "stand")
	ducked = state.Ducking
	if active and state.onGround and state.StateMachineState == player.StNormal and not state.Ducking and absf(state.Speed.x) > 15 and distance < 20:
		step_distance += distance
		if step_distance >= 16:
			step_distance = fmod(step_distance, 16.0)
			play_sound("foot_" + _surface())
	else:
		step_distance = 0.0
	if active and state.StateMachineState == player.StClimb and absf(state.Speed.y) > 5:
		hand_time += delta
		if hand_time >= 0.3:
			hand_time = 0
			play_sound("handhold_" + _surface(true))
	else:
		hand_time = 0
	var sliding := active and not state.onGround and state.wallSlideDir != 0 and state.Speed.y > 0
	if sliding and not slide.playing:
		slide.play()
	elif not sliding:
		slide.stop()

