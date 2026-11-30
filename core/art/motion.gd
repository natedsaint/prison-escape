@tool
class_name Motion
extends Node2D
## Simple endless movement for background art (ending sequences, ambience).
##   SCROLL: slides left at `speed` px/s and jumps back every `period` px. Lay
##           the children out over at least two periods so the loop is seamless.
##           A negative speed slides right.
##   SPIN:   turns at `speed` radians/s (wheel spokes).
##   BOB:    moves up and down by `amplitude` px, `speed` times a second.
##   SWAY:   rocks by `amplitude` radians, `speed` times a second.
##   STRIDE: makes every StickFigure child run in place: legs swing and knees
##           fold, arms pump, `speed` steps a second, with a bounce of
##           `amplitude` px per step. Pair it with SCROLL layers.
## Movement only runs in the game, not in the editor.

enum Mode { SCROLL, SPIN, BOB, SWAY, STRIDE }

@export var mode := Mode.SCROLL
@export var speed := 100.0
@export var period := 1280.0
@export var amplitude := 4.0

var _t := 0.0
var _origin := Vector2.ZERO
var _rot0 := 0.0


func _ready() -> void:
	_origin = position
	_rot0 = rotation


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	match mode:
		Mode.SCROLL:
			position.x = _origin.x - fposmod(_t * speed, period)
		Mode.SPIN:
			rotation = _rot0 + _t * speed
		Mode.BOB:
			position.y = _origin.y + sin(_t * TAU * speed) * amplitude
		Mode.SWAY:
			rotation = _rot0 + sin(_t * TAU * speed) * amplitude
		Mode.STRIDE:
			# One full cycle is two steps. Each runner is a quarter cycle apart.
			var phase := _t * PI * speed
			position.y = _origin.y - absf(sin(phase)) * amplitude
			for child in get_children():
				var f := child as StickFigure
				if f:
					_run_cycle(f, phase + f.get_index() * PI * 0.5)


## Smooth running: legs swing opposite each other and the knee folds as each
## leg swings forward; arms pump opposite the legs with bent elbows.
static func _run_cycle(f: StickFigure, phase: float) -> void:
	var s := sin(phase)
	f.lean = 14.0
	f.leg_l = 42.0 * s
	f.leg_r = -42.0 * s
	# The leg swinging forward (recovering) folds; the one pushing back stays long.
	f.knee_l = 10.0 + 70.0 * maxf(0.0, cos(phase))
	f.knee_r = 10.0 + 70.0 * maxf(0.0, -cos(phase))
	f.arm_l = -48.0 * s
	f.arm_r = 48.0 * s
	f.elbow_l = 75.0
	f.elbow_r = 75.0
