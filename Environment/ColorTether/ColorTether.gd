@tool
extends Node2D
class_name ColorTether
## ColorTether anchor, in two styles (see `behavior`). A player it grabs is
## tethered and orbits this point like a clock hand (see PlayerTether.gd).
## Feel/tuning shared by all anchors lives on the player (PlayerRoot > Tether);
## per-anchor settings are the identity colour, radius and the visuals below.
##
## Use ColorTether.tscn. Its Sprite2D child named "Sprite" is tinted with the
## identity colour, so swap its texture for real art whenever you like
## (draw the art white/grey so the tint shows true).

const GROUP: StringName = &"color_tethers"

## MATCH_COLOR: grabs only a player of tether_color. Swapping colour lets go.
## COLOR_SPIN: grabs either colour. Colour picks the way round: yellow goes
## clockwise, blue counter-clockwise, and swapping turns the swing around.
enum Behavior { MATCH_COLOR, COLOR_SPIN }

@export var behavior: Behavior = Behavior.COLOR_SPIN:
	set(value):
		behavior = value
		_refresh_tint()
		queue_redraw()
## MATCH_COLOR only.
@export_enum("RED", "BLUE") var tether_color: int = ColorState.PlayerColor.RED:
	set(value):
		tether_color = value
		_refresh_tint()
		queue_redraw()
## Attach range: the ring the player's TetherCatchBox has to touch.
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
## COLOR_SPIN: how fast the direction arrows travel around the ring (rad/s).
@export var arrow_speed: float = 1.0
## Swing trail left by the player.
@export var trail_lifetime: float = 0.25
@export_range(0.0, 1.0, 0.05) var trail_opacity: float = 0.6
@export var trail_width: float = 2.0

## Set by PlayerTether while a player is attached (tether line + trail).
var attached_point: Variant = null:
	set(value):
		attached_point = value
		queue_redraw()

var _arrow_angle := 0.0
var _presence := 1.0          # 1 = player matches; fades to wrong_color_opacity
var _lock_progress := 1.0     # 0..1, 1 = grabbable
var _lock_duration := 0.001
var _lock_fast_rate := 0.0    # > 0 while rapidly finishing after a swap
var _trail: Array = []        # [Vector2 global position, age]


func _ready() -> void:
	add_to_group(GROUP)
	_refresh_tint()


func spins_by_color() -> bool:
	return behavior == Behavior.COLOR_SPIN


## COLOR_SPIN direction for a player colour: +1 clockwise, -1 counter-clockwise.
static func spin_direction(color: int) -> float:
	return -1.0 if color == ColorState.PlayerColor.BLUE else 1.0


## The colour it shows: its own, or the player's when it spins by colour.
func _shown_color() -> int:
	if not spins_by_color():
		return tether_color
	var system := ColorSystemRoot.instance if not Engine.is_editor_hint() else null
	if system == null or system.color_state == null:
		return ColorState.PlayerColor.RED
	return system.color_state.current_color


func tint() -> Color:
	return blue_color if _shown_color() == ColorState.PlayerColor.BLUE else red_color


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
	if system != null and system.color_state != null and system.color_state.current_color != _shown_color():
		target = wrong_color_opacity
	_presence = move_toward(_presence, target, fade_speed * delta)
	if spins_by_color():
		_arrow_angle = wrapf(_arrow_angle + spin_direction(_shown_color()) * arrow_speed * delta, 0.0, TAU)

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
	if spins_by_color():
		_draw_arrows(Color(c, _presence))
	# Regrab lock: disc expanding from the centre; full = grabbable again.
	if _lock_progress < 1.0:
		draw_circle(Vector2.ZERO, radius * _lock_progress, Color(c, lock_fill_opacity * _presence))
	# Tether line.
	if attached_point is Vector2:
		draw_line(Vector2.ZERO, to_local(attached_point), c, 1.0)


## Arrow heads on the ring, pointing the way the player would be swung.
func _draw_arrows(color: Color) -> void:
	var direction := spin_direction(_shown_color())
	for index in 4:
		var angle := _arrow_angle + TAU * index / 4.0
		var out := Vector2.from_angle(angle)
		var along := out.orthogonal() * -direction
		var at := out * radius
		draw_colored_polygon(
			PackedVector2Array([at + along * 4.0, at - along * 3.0 + out * 4.0, at - along * 3.0 - out * 4.0]),
			color
		)
