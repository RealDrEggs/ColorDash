@tool
extends Node2D
class_name ColorTether
## ColorTether anchor. A player of the matching color inside `radius` is
## tethered and orbits this point like a clock hand (see PlayerTether.gd).
## Feel/tuning shared by all anchors lives on the player (PlayerRoot > Tether);
## per-anchor settings are the identity colour, radius and the visuals below.
##
## Use ColorTether.tscn. Its Sprite2D child named "Sprite" is tinted with the
## identity colour, so swap its texture for real art whenever you like
## (draw the art white/grey so the tint shows true).

const GROUP: StringName = &"color_tethers"

@export_enum("RED", "BLUE") var tether_color: int = ColorState.PlayerColor.RED:
	set(value):
		tether_color = value
		_refresh_tint()
		queue_redraw()
## Attach range, measured from this node to the player's body centre.
@export_range(8.0, 160.0, 1.0, "suffix:px") var radius: float = 40.0:
	set(value):
		radius = value
		queue_redraw()

@export_group("Visuals")
@export var red_color := Color(0.84, 0.13, 0.13):
	set(value):
		red_color = value
		_refresh_tint()
		queue_redraw()
@export var blue_color := Color(0.26, 0.43, 0.69):
	set(value):
		blue_color = value
		_refresh_tint()
		queue_redraw()
## Opacity of the anchor + ring when the player is the other colour.
@export_range(0.0, 1.0, 0.05) var wrong_color_opacity: float = 0.25
@export_range(0.0, 1.0, 0.05) var ring_opacity: float = 0.5
## How fast the anchor fades between matching / not matching (opacity per s).
@export var fade_speed: float = 6.0
## Regrab fill: the disc that grows from the centre while it can't grab you.
@export_range(0.0, 1.0, 0.05) var lock_fill_opacity: float = 0.35
## When a colour swap clears the lock, the fill finishes in this long (s).
@export var lock_fast_fill_time: float = 0.12
## Swing trail left by the player.
@export var trail_lifetime: float = 0.25
@export_range(0.0, 1.0, 0.05) var trail_opacity: float = 0.6
@export var trail_width: float = 2.0

## Set by PlayerTether while a player is attached (tether line + trail).
var attached_point: Variant = null:
	set(value):
		attached_point = value
		queue_redraw()

var _presence := 1.0          # 1 = player matches; fades to wrong_color_opacity
var _lock_progress := 1.0     # 0..1, 1 = grabbable
var _lock_duration := 0.001
var _lock_fast_rate := 0.0    # > 0 while rapidly finishing after a swap
var _trail: Array = []        # [Vector2 global position, age]


func _ready() -> void:
	add_to_group(GROUP)
	_refresh_tint()


func tint() -> Color:
	return blue_color if tether_color == ColorState.PlayerColor.BLUE else red_color


## Regrab lock started (called by PlayerTether).
func start_lock(duration: float) -> void:
	_lock_duration = maxf(duration, 0.001)
	_lock_progress = 0.0 if duration > 0.0 else 1.0
	_lock_fast_rate = 0.0
	queue_redraw()


## Lock was cleared early (colour swap): finish the fill quickly.
## Purely visual; the player can already grab again.
func finish_lock_fast() -> void:
	if _lock_progress < 1.0:
		_lock_fast_rate = (1.0 - _lock_progress) / maxf(lock_fast_fill_time, 0.001)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var target := 1.0
	var system := ColorSystemRoot.instance
	if system != null and system.color_state != null and system.color_state.current_color != tether_color:
		target = wrong_color_opacity
	_presence = move_toward(_presence, target, fade_speed * delta)

	if _lock_progress < 1.0:
		var rate := _lock_fast_rate if _lock_fast_rate > 0.0 else 1.0 / _lock_duration
		_lock_progress = minf(1.0, _lock_progress + rate * delta)

	for point in _trail:
		point[1] += delta
	while not _trail.is_empty() and _trail[0][1] > trail_lifetime:
		_trail.pop_front()
	if attached_point is Vector2:
		_trail.append([attached_point, 0.0])

	_refresh_tint()
	queue_redraw()


func _refresh_tint() -> void:
	if not is_inside_tree():
		return
	var sprite := get_node_or_null(^"Sprite") as CanvasItem
	if sprite != null:
		sprite.modulate = Color(tint(), _presence)


func _draw() -> void:
	var c := tint()
	# Trail first so it sits behind the rest.
	for i in range(1, _trail.size()):
		var fade := 1.0 - float(_trail[i][1]) / maxf(trail_lifetime, 0.001)
		draw_line(to_local(_trail[i - 1][0]), to_local(_trail[i][0]),
			Color(c, trail_opacity * fade), trail_width)
	# Range ring.
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, Color(c, ring_opacity * _presence), 1.0)
	# Regrab lock: disc expanding from the centre; full = grabbable again.
	if _lock_progress < 1.0:
		draw_circle(Vector2.ZERO, radius * _lock_progress, Color(c, lock_fill_opacity * _presence))
	# Tether line.
	if attached_point is Vector2:
		draw_line(Vector2.ZERO, to_local(attached_point), c, 1.0)
