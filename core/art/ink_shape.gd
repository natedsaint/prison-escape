@tool
class_name InkShape
extends Node2D
## A hand-drawn prop: line, ellipse, rectangle or polygon with a wobbly, boiling
## ink outline. Build beat art out of these in the editor.
##
## Like every node in a BeatStage, it can carry a "show_if" metadata condition
## (e.g. "not has('fish')") to appear only when the flags allow.

enum Kind { LINE, ELLIPSE, RECT, POLYGON }

@export var kind := Kind.RECT:
	set(v): kind = v; queue_redraw()
## LINE: the polyline. POLYGON: the outline.
@export var points := PackedVector2Array([Vector2(-40, 0), Vector2(40, 0)]):
	set(v): points = v; queue_redraw()
## ELLIPSE and RECT: full size, centered on the node.
@export var size := Vector2(80, 80):
	set(v): size = v; queue_redraw()
@export var fill_color := Color(0, 0, 0, 0):
	set(v): fill_color = v; queue_redraw()
@export var line_color := Ink.INK:
	set(v): line_color = v; queue_redraw()
@export_range(0, 20, 0.5) var width := 3.0:
	set(v): width = v; queue_redraw()
@export_range(0, 10, 0.1) var wobble := 1.6:
	set(v): wobble = v; queue_redraw()
## LINE only: join the last point back to the first.
@export var closed := false:
	set(v): closed = v; queue_redraw()
## Redraw with fresh wobble a few times a second.
@export var boil := true

var _frame := -1


func _process(_delta: float) -> void:
	if boil and visible and Ink.boil_frame() != _frame:
		queue_redraw()


func _draw() -> void:
	_frame = Ink.boil_frame()
	var rng := Ink.rng_for(hash(name), boil)
	match kind:
		Kind.LINE:
			Ink.line(self, points, line_color, width, wobble, rng, closed)
		Kind.ELLIPSE:
			Ink.shape(self, Ink.ellipse_points(Vector2.ZERO, size / 2.0), fill_color, line_color, width, wobble, rng)
		Kind.RECT:
			var h := size / 2.0
			Ink.shape(self, PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y),
					Vector2(-h.x, h.y)]), fill_color, line_color, width, wobble, rng)
		Kind.POLYGON:
			Ink.shape(self, points, fill_color, line_color, width, wobble, rng)
