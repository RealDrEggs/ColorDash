extends StaticBody2D
class_name FallingBlock
## One falling shape. Built by FallingBlocks at level start; not placed by hand.
##
## Riders (standing on it or climbing its side) go down with it. A player caught
## underneath is pushed ahead of it, and dies when there is nowhere to go.
##
## It is a StaticBody2D on purpose: those move in the physics server at once,
## while kinematic bodies lag a frame and riders would lose the ground.

enum State { WAITING, SHAKING, FALLING, LANDED, GONE }

const SOLID_LAYER := 2
## Sideways nudge allowed before a squeeze counts as a death (px).
const SQUEEZE_FORGIVENESS := 4

var state := State.WAITING

var _settings: FallingBlocks
var _art: TileMapLayer
var _rects: Array[Rect2] = []
var _time := 0.0          # in the current state
var _since_fall := 0.0
var _speed := 0.0
var _remainder := 0.0


func setup(settings: FallingBlocks, art: TileMapLayer, rects: Array[Rect2]) -> void:
	_settings = settings
	_art = art
	_rects = rects
	collision_layer = SOLID_LAYER
	collision_mask = 0
	add_child(art)
	for rect in rects:
		var shape := RectangleShape2D.new()
		shape.size = rect.size
		var collider := CollisionShape2D.new()
		collider.shape = shape
		collider.position = rect.get_center()
		add_child(collider)


func _ready() -> void:
	# Move before the player does, so they react to where the block now is.
	process_physics_priority = -100
	PlayerEvents.player_respawned.connect(func(_player: PlayerRoot) -> void: restore())


## Back to where it was painted, ready to fall again.
func restore() -> void:
	position = Vector2.ZERO
	_art.position = Vector2.ZERO
	collision_layer = SOLID_LAYER
	visible = true
	_speed = 0.0
	_remainder = 0.0
	_since_fall = 0.0
	_enter(State.WAITING)
	force_update_transform()


func _enter(next: State) -> void:
	state = next
	_time = 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	var player := _active_player()
	match state:
		State.WAITING:
			if player != null and _is_touched(player):
				_enter(State.SHAKING)
		State.SHAKING:
			_art.position.x = roundf(sin(_time * _settings.shake_speed) * _settings.shake_amount)
			if _time >= _settings.fall_delay:
				_art.position.x = 0.0
				_enter(State.FALLING)
		State.FALLING:
			_fall(delta, player)
			if state == State.FALLING and _time >= _settings.despawn_after_falling:
				visible = false
				collision_layer = 0
				_enter(State.GONE)
		State.LANDED:
			if not _is_blocked():
				_enter(State.FALLING)   # what it stood on is gone
	if state >= State.FALLING and _settings.respawn_time > 0.0:
		_since_fall += delta
		if _since_fall >= _settings.respawn_time and not _home_is_occupied(player):
			restore()


func _fall(delta: float, player: PlayerRoot) -> void:
	_speed = minf(_speed + _settings.fall_gravity * delta, _settings.max_fall_speed)
	_remainder += _speed * delta
	var rides := player != null and _is_rider(player)
	while _remainder >= 1.0:
		if _is_blocked():
			_speed = 0.0
			_remainder = 0.0
			_enter(State.LANDED)
			break
		_remainder -= 1.0
		position.y += 1.0
		force_update_transform()
		if player == null:
			continue
		if rides:
			player.movement.player_collision.carry_motion(Vector2.DOWN, self)
			# Every pixel: spike strips are thin enough to ride straight past.
			CelesteSpike.check_player(player)
		_push_down(player)
		if player.get_death().is_dead:
			player = null
	if rides and player != null:
		# We did the carrying, so the player must not follow a second time.
		player.movement.player_platform.support_transform = global_transform


## Something solid right below? Other falling blocks count, the player does not.
func _is_blocked() -> bool:
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = SOLID_LAYER
	query.exclude = [get_rid()]
	for rect in _rects:
		var shape := RectangleShape2D.new()
		shape.size = rect.size - Vector2(0.2, 0.2)
		query.shape = shape
		query.transform = Transform2D(0.0, global_position + rect.get_center() + Vector2.DOWN)
		for hit in space.intersect_shape(query, 8):
			if not hit.collider is PlayerRoot:
				return true
	return false


func _active_player() -> PlayerRoot:
	var player := PlayerLocator.get_player()
	if player == null or player.movement == null or player.get_death().is_dead:
		return null
	var bridge := player.get_ejection_bridge()
	if bridge != null and bridge.is_color_transaction_active:
		return null
	return player


func _is_rider(player: PlayerRoot) -> bool:
	var movement := player.movement.movement_state
	if player.movement.player_platform.support != self:
		return false
	return (
		(movement.onGround and movement.Speed.y >= 0.0)
		or movement.StateMachineState == player.StClimb
	)


func _is_touched(player: PlayerRoot) -> bool:
	if _is_rider(player):
		return true
	if not _settings.side_touch:
		return false
	var body := _player_rect(player)
	for rect in _rects:
		var box := Rect2(global_position + rect.position, rect.size)
		var overlap := minf(body.end.y, box.end.y) - maxf(body.position.y, box.position.y)
		if overlap > 1.0 and (
			absf(body.end.x - box.position.x) <= 1.0 or absf(body.position.x - box.end.x) <= 1.0
		):
			return true
	return false


func _home_is_occupied(player: PlayerRoot) -> bool:
	if player == null:
		return false
	var body := _player_rect(player)
	var home: Vector2 = _settings.global_position
	return _rects.any(func(rect: Rect2) -> bool:
		return Rect2(home + rect.position, rect.size).intersects(body))


func _player_rect(player: PlayerRoot) -> Rect2:
	var collider := player.get_node("CollisionShape2D") as CollisionShape2D
	return collider.global_transform * collider.shape.get_rect()


func _overlaps(player: PlayerRoot) -> bool:
	var body := _player_rect(player)
	return _rects.any(func(rect: Rect2) -> bool:
		return Rect2(global_position + rect.position, rect.size).grow(-0.05).intersects(body))


## Shove a player underneath down ahead of the block; squeezed = dead.
func _push_down(player: PlayerRoot) -> void:
	if not _overlaps(player):
		return
	var collision := player.movement.player_collision
	collision.carry_motion(Vector2.DOWN, self)
	if player.get_death().is_dead or not _overlaps(player):
		return
	for distance in range(1, SQUEEZE_FORGIVENESS + 1):
		for side: float in [1.0, -1.0]:
			var nudge := Vector2(distance * side, 0)
			if not collision.solid_at(nudge):
				player.global_position += nudge
				return
	player.get_death().die()
