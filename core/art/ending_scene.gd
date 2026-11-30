@tool
class_name EndingScene
extends Node2D
## Root of an ending sequence: a full-screen (1280x720) looping animation shown
## behind the result card. Build it from InkShapes, StickFigures and Motion
## nodes. Keep the action in the top ~320px; the card covers the lower part.
## The background color is painted well past the edges, so wider windows
## don't show gaps.

const SIZE := Vector2(1280, 720)

@export var background := Ink.PAPER_LIGHT:
	set(v): background = v; queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2(-2000, -2000), SIZE + Vector2(4000, 4000)), background)
