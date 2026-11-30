class_name Ink
extends RefCounted
## Hand-drawn look: palette plus wobbly line/shape drawing used by InkShape,
## StickFigure and CatFigure. Lines "boil" (redraw with fresh wobble) a few
## times per second, like hand-animated linework.

const PAPER := Color("f4ecd8")
const PAPER_LIGHT := Color("fbf6ea")
const INK := Color("2a2420")
const RED := Color("c8553d")
const GREEN := Color("4f8a55")
const GOLD := Color("e0a526")
const SKY := Color("dfe8ec")
const CHALK := Color("f8f6f0")

## Redraws per second for boiling lines.
const BOIL_FPS := 8.0


static func boil_frame() -> int:
	return int(Time.get_ticks_msec() * BOIL_FPS / 1000.0)


## A seeded RNG for one draw call: same seed + frame = same wobble.
static func rng_for(seed_value: int, boil := true) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value * 31 + (boil_frame() if boil else 0))
	return rng


## Points along a polyline, subdivided and nudged sideways.
static func wobble_points(points: PackedVector2Array, wobble: float, rng: RandomNumberGenerator,
		closed := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := points.size()
	if count < 2:
		return points
	var segments := count if closed else count - 1
	for i in segments:
		var a := points[i]
		var b := points[(i + 1) % count]
		var steps := maxi(1, int(a.distance_to(b) / 22.0))
		var normal := (b - a).orthogonal().normalized()
		for s in steps:
			var t := float(s) / steps
			var jitter := rng.randf_range(-wobble, wobble) if s > 0 else rng.randf_range(-wobble, wobble) * 0.5
			out.append(a.lerp(b, t) + normal * jitter)
	if closed:
		out.append(out[0])
	else:
		out.append(points[count - 1] + Vector2(rng.randf_range(-wobble, wobble), rng.randf_range(-wobble, wobble)) * 0.5)
	return out


static func ellipse_points(center: Vector2, radii: Vector2, segments := 0) -> PackedVector2Array:
	if segments <= 0:
		segments = clampi(int((radii.x + radii.y) / 4.0), 10, 48)
	var pts := PackedVector2Array()
	for i in segments:
		var a := TAU * i / segments
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return pts


static func line(canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float,
		wobble: float, rng: RandomNumberGenerator, closed := false) -> void:
	if points.size() < 2:
		return
	canvas.draw_polyline(wobble_points(points, wobble, rng, closed), color, width, true)


## Filled shape with a wobbly outline. fill.a == 0 draws only the outline.
static func shape(canvas: CanvasItem, points: PackedVector2Array, fill: Color, outline: Color,
		width: float, wobble: float, rng: RandomNumberGenerator) -> void:
	if points.size() < 3:
		return
	var wobbly := wobble_points(points, wobble, rng, true)
	if fill.a > 0.0:
		var poly := wobbly.slice(0, wobbly.size() - 1)
		if Geometry2D.triangulate_polygon(poly).size() > 0:
			canvas.draw_colored_polygon(poly, fill)
	if outline.a > 0.0 and width > 0.0:
		canvas.draw_polyline(wobbly, outline, width, true)


static func circle(canvas: CanvasItem, center: Vector2, radius: float, fill: Color, outline: Color,
		width: float, wobble: float, rng: RandomNumberGenerator) -> void:
	shape(canvas, ellipse_points(center, Vector2(radius, radius)), fill, outline, width, wobble, rng)
