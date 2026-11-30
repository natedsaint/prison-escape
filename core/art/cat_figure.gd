@tool
class_name CatFigure
extends Node2D
## Biscuit (or any cat), drawn in wobbly ink, side view facing right. The origin
## is on the ground under the middle of the body. `size_scale` grows the cat
## without thickening its outline: 1 is a normal cat, 3 is horse-sized.

enum Mood { CALM, HAPPY, ANGRY, SLEEPY, WILD }

@export_range(0.2, 12, 0.05) var size_scale := 1.0:
	set(v): size_scale = v; queue_redraw()
@export var mood := Mood.CALM:
	set(v): mood = v; queue_redraw()
## Curled up on the ground instead of standing.
@export var lying := false:
	set(v): lying = v; queue_redraw()
@export var fur_color := Color("e9a24f"):
	set(v): fur_color = v; queue_redraw()
@export var plaid := false:
	set(v): plaid = v; queue_redraw()
## Horse disguise: saddle and straw hat.
@export var disguise := false:
	set(v): disguise = v; queue_redraw()
@export_range(1, 10, 0.5) var line_width := 4.0:
	set(v): line_width = v; queue_redraw()
## Tail sways on its own.
@export var sway := true

var _frame := -1


func _process(_delta: float) -> void:
	if visible and (sway or Ink.boil_frame() != _frame):
		queue_redraw()


func _draw() -> void:
	_frame = Ink.boil_frame()
	var rng := Ink.rng_for(hash(name) + 3)
	var k := size_scale
	var w := line_width
	var wob := 1.4
	var ink := Ink.INK
	var lift := 8.0 if lying else 22.0
	var body_c := Vector2(0, -(lift + 17)) * k
	var body_r := Vector2(38, 17) * k
	var head_c := body_c + Vector2(36, -16 if not lying else -6) * k
	var head_r := 16.0 * k

	# Tail
	var t := Time.get_ticks_msec() / 600.0 if sway else 0.0
	var swish := sin(t) * 10.0 if mood != Mood.WILD else sin(t * 5.0) * 25.0
	var tail_base := body_c + Vector2(-34, -4) * k
	var tail := PackedVector2Array([tail_base, tail_base + Vector2(-18, -12 + swish * 0.3) * k,
			tail_base + Vector2(-22 + swish * 0.4, -34) * k, tail_base + Vector2(-14 + swish, -46) * k])
	Ink.line(self, tail, ink, w + 2.0, wob, rng)
	Ink.line(self, tail, fur_color, maxf(w - 1.5, 1.0), wob * 0.5, rng)

	# Legs
	if not lying:
		for x in [-26.0, -14.0, 16.0, 28.0]:
			var top := body_c + Vector2(x, 8) * k
			var foot := Vector2(x * k + (sin(t * 6.0 + x) * 6.0 * k if mood == Mood.WILD else 0.0), 0)
			Ink.line(self, PackedVector2Array([top, foot]), ink, w, wob, rng)
			draw_line(foot, foot + Vector2(5, 0) * k, ink, w, true)

	# Body
	Ink.shape(self, Ink.ellipse_points(body_c, body_r), fur_color, ink, w, wob, rng)
	if plaid:
		var plaid_ink := Color(Ink.RED, 0.75)
		for i in range(-3, 4):
			var x := body_c.x + i * 10.0 * k
			var h := body_r.y * sqrt(maxf(0.0, 1.0 - pow((x - body_c.x) / body_r.x, 2))) * 0.9
			draw_line(Vector2(x, body_c.y - h), Vector2(x, body_c.y + h), plaid_ink, 2.0 * k, true)
		for i in range(-1, 2):
			var y := body_c.y + i * 8.0 * k
			draw_line(Vector2(body_c.x - body_r.x * 0.85, y), Vector2(body_c.x + body_r.x * 0.85, y),
					Color(Ink.GREEN, 0.75), 2.0 * k, true)
	else:
		for i in 3:
			var x := body_c.x + (-8 + i * 9) * k
			Ink.line(self, PackedVector2Array([Vector2(x, body_c.y - body_r.y * 0.9),
					Vector2(x + 3 * k, body_c.y - body_r.y * 0.4)]), Color(ink, 0.6), w * 0.6, wob * 0.5, rng)
	if disguise:
		Ink.shape(self, PackedVector2Array([body_c + Vector2(-14, -16) * k, body_c + Vector2(12, -16) * k,
				body_c + Vector2(16, 2) * k, body_c + Vector2(-18, 2) * k]), Color("8a5a3a"), ink, w * 0.8, wob, rng)

	# Head
	var ear_l := PackedVector2Array([head_c + Vector2(-13, -6) * k, head_c + Vector2(-10, -26) * k, head_c + Vector2(-1, -14) * k])
	var ear_r := PackedVector2Array([head_c + Vector2(2, -15) * k, head_c + Vector2(12, -25) * k, head_c + Vector2(14, -5) * k])
	Ink.shape(self, ear_l, fur_color, ink, w, wob, rng)
	Ink.shape(self, ear_r, fur_color, ink, w, wob, rng)
	Ink.circle(self, head_c, head_r, fur_color, ink, w, wob, rng)
	_draw_face(head_c, k, rng)
	if disguise:
		Ink.shape(self, Ink.ellipse_points(head_c + Vector2(0, -14) * k, Vector2(26, 5) * k), Color("e8cf6a"), ink, w * 0.7, wob, rng)
		Ink.shape(self, Ink.ellipse_points(head_c + Vector2(0, -21) * k, Vector2(13, 8) * k), Color("e8cf6a"), ink, w * 0.7, wob, rng)


func _draw_face(head: Vector2, k: float, rng: RandomNumberGenerator) -> void:
	var ink := Ink.INK
	var e1 := head + Vector2(3, -3) * k
	var e2 := head + Vector2(11, -3) * k
	match mood:
		Mood.SLEEPY:
			draw_line(e1 - Vector2(3, 0) * k, e1 + Vector2(3, 0) * k, ink, 2.0, true)
			draw_line(e2 - Vector2(3, 0) * k, e2 + Vector2(3, 0) * k, ink, 2.0, true)
		Mood.HAPPY:
			for e: Vector2 in [e1, e2]:
				Ink.line(self, PackedVector2Array([e + Vector2(-3, 1) * k, e + Vector2(0, -2) * k, e + Vector2(3, 1) * k]), ink, 2.0, 0.2, rng)
		Mood.WILD:
			Ink.circle(self, e1, 3.5 * k, Ink.PAPER_LIGHT, ink, 1.5, 0.3, rng)
			Ink.circle(self, e2, 3.5 * k, Ink.PAPER_LIGHT, ink, 1.5, 0.3, rng)
			draw_circle(e1, 1.5 * k, ink)
			draw_circle(e2, 1.5 * k, ink)
		_:
			draw_circle(e1, 2.0 * k, ink)
			draw_circle(e2, 2.0 * k, ink)
			if mood == Mood.ANGRY:
				draw_line(e1 + Vector2(-3, -5) * k, e1 + Vector2(3, -3) * k, ink, 2.0, true)
				draw_line(e2 + Vector2(-3, -3) * k, e2 + Vector2(3, -5) * k, ink, 2.0, true)
	var nose := head + Vector2(14, 4) * k
	draw_circle(nose, 1.8 * k, Ink.RED)
	Ink.line(self, PackedVector2Array([nose + Vector2(-4, 3) * k, nose + Vector2(-2, 5) * k, nose + Vector2(0, 3) * k]), ink, 1.5, 0.2, rng)
	for dy in [-1.0, 2.0]:
		draw_line(nose + Vector2(2, dy) * k, nose + Vector2(16, dy * 2.5) * k, Color(ink, 0.7), 1.2, true)
