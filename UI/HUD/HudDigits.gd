@tool
extends Control
## One line of numbers drawn with the digit picture (Digits12.png) instead of the
## font. Its box hugs the text and grows to the left, so the right edge stays put:
## move it by its right edge.
##
## The picture only has 0 to 9. Plus, minus and the dot are drawn here in the same
## style: white with a shaded right side, a grey outline on top and black below.

const DIGITS := "res://UI/HUD/Digits12.png"
## One digit in the picture is this many pixels wide and tall.
const CELL := 12
## Art pixels of an empty space.
const SPACE := 4
## Rows of the outline that are grey. The rows below them are black.
const GREY_ROWS := 8
const SIGNS := {
	"+": [
		"..........",
		"..........",
		"....ooo...",
		"...oWso...",
		"..ooWsoo..",
		".oWWWWWso.",
		".oWWWWWso.",
		"..ooWsoo..",
		"...oWso...",
		"....ooo...",
		"..........",
		"..........",
	],
	"-": [
		"........",
		"........",
		"........",
		"........",
		"..ooooo.",
		".oWWWWso",
		".oWWWWso",
		"..ooooo.",
		"........",
		"........",
		"........",
		"........",
	],
	".": [
		"......",
		"......",
		"......",
		"......",
		"......",
		"......",
		"......",
		"......",
		"..ooo.",
		".oWWso",
		".oWWso",
		"..ooo.",
	],
}

@export var text: String = "+ 0.12.000"
## Height of the digits on screen. The art is 12 px tall, so 24 is exactly double.
@export_range(12, 96, 12, "suffix:px") var digit_height: int = 24
## Empty art pixels cut from each side of a digit, to sit the digits closer.
@export_range(0, 2) var trim: int = 1
@export var color: Color = Color.WHITE

var _digits: Texture2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Loaded here, not when the script is read, so a missing picture cannot stop
	# the whole HUD from loading.
	if ResourceLoader.exists(DIGITS):
		_digits = load(DIGITS)


func _process(_delta: float) -> void:
	var wanted := Vector2(_width(), digit_height)
	if not size.is_equal_approx(wanted):
		var right := position.x + size.x
		size = wanted
		position.x = right - wanted.x
	queue_redraw()


func _draw() -> void:
	var scale_by := float(digit_height) / CELL
	var x := 0.0
	for letter in text:
		if letter >= "0" and letter <= "9" and _digits != null:
			var from := Rect2(int(letter) * CELL + trim, 0, CELL - trim * 2, CELL)
			draw_texture_rect_region(
				_digits, Rect2(x, 0, from.size.x * scale_by, digit_height), from, color
			)
		elif SIGNS.has(letter):
			_draw_sign(SIGNS[letter], x, scale_by)
		x += _advance(letter) * scale_by


func _draw_sign(rows: Array, x: float, scale_by: float) -> void:
	for row in rows.size():
		var line: String = rows[row]
		for column in line.length():
			var shade := Color.WHITE
			match line[column]:
				"W": shade = Color.WHITE
				"s": shade = Color("b2bfd3")
				"o": shade = Color("444444") if row < GREY_ROWS else Color.BLACK
				_: continue
			draw_rect(
				Rect2(x + column * scale_by, row * scale_by, scale_by, scale_by), shade * color
			)


## Art pixels a letter takes up.
func _advance(letter: String) -> int:
	if letter >= "0" and letter <= "9":
		return CELL - trim * 2
	if SIGNS.has(letter):
		return (SIGNS[letter][0] as String).length()
	return SPACE


func _width() -> float:
	var art := 0
	for letter in text:
		art += _advance(letter)
	return art * float(digit_height) / CELL
