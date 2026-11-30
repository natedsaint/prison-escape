@tool
class_name StickFigure
extends Node2D
## A posable stick figure drawn in wobbly ink. The origin is between the feet.
## It faces right; set scale.x = -1 to face left.
##
## Every angle is in degrees and can be keyed in an AnimationPlayer. Limbs
## point straight down at 0; positive swings them forward (toward the face).
## `pose` applies a preset.
##
## Child nodes named "HandL" / "HandR" are moved to the hands every frame, so
## props parented to them (a feather, a wand) are carried around.

enum Pose { CUSTOM, IDLE, WAVE, POINT, CHEER, PANIC, SHRUG, WALK_A, WALK_B, HOLD, SIT, FLAT, SIT_FLOOR }
enum Face { NEUTRAL, HAPPY, WORRIED, SHOCKED, DIZZY, SLEEPY, ANGRY }
enum HatShape { POINTY, WIDE_BRIM, FLOPPY, TOP_HAT, BEANIE, CAP }
enum Hair { NONE, BOB }

const THIGH := 28.0
const SHIN := 28.0
const TORSO := 52.0
const UPPER_ARM := 24.0
const FOREARM := 24.0
const HEAD_RADIUS := 16.0

@export var pose := Pose.IDLE:
	set(v):
		pose = v
		_apply_pose(v)
@export var face := Face.NEUTRAL:
	set(v): face = v; queue_redraw()

@export_group("Angles")
@export_range(-90, 90) var lean := 0.0:
	set(v): lean = v; queue_redraw()
@export_range(-60, 60) var head_tilt := 0.0:
	set(v): head_tilt = v; queue_redraw()
@export_range(-180, 180) var arm_l := -15.0:
	set(v): arm_l = v; queue_redraw()
@export_range(-180, 180) var elbow_l := 10.0:
	set(v): elbow_l = v; queue_redraw()
@export_range(-180, 180) var arm_r := 15.0:
	set(v): arm_r = v; queue_redraw()
@export_range(-180, 180) var elbow_r := 10.0:
	set(v): elbow_r = v; queue_redraw()
@export_range(-120, 120) var leg_l := -10.0:
	set(v): leg_l = v; queue_redraw()
@export_range(-150, 150) var knee_l := 0.0:
	set(v): knee_l = v; queue_redraw()
@export_range(-120, 120) var leg_r := 10.0:
	set(v): leg_r = v; queue_redraw()
@export_range(-150, 150) var knee_r := 0.0:
	set(v): knee_r = v; queue_redraw()

@export_group("Look")
@export var ink_color := Ink.INK:
	set(v): ink_color = v; queue_redraw()
@export var hat := false:
	set(v): hat = v; queue_redraw()
@export var hat_shape := HatShape.POINTY:
	set(v): hat_shape = v; queue_redraw()
@export var hat_color := Color("6c5aa8"):
	set(v): hat_color = v; queue_redraw()
## Hairstyle, drawn around the head and as bangs over the forehead.
@export var hair := Hair.NONE:
	set(v): hair = v; queue_redraw()
@export var hair_color := Color("26306b"):
	set(v): hair_color = v; queue_redraw()
@export var beard := false:
	set(v): beard = v; queue_redraw()
## Draws a robe over the legs.
@export var robe := false:
	set(v): robe = v; queue_redraw()
@export var robe_color := Color("6c5aa8"):
	set(v): robe_color = v; queue_redraw()
## Jumpsuit over the torso, legs and upper arms. Transparent = plain stick figure.
@export var jumpsuit_color := Color(0, 0, 0, 0):
	set(v): jumpsuit_color = v; queue_redraw()
@export_range(1, 10, 0.5) var line_width := 4.0:
	set(v): line_width = v; queue_redraw()
## Gentle breathing bob while idle.
@export var breathe := true

var _frame := -1
var _hand_l := Vector2.ZERO
var _hand_r := Vector2.ZERO


func _ready() -> void:
	# The player's player wears the hat chosen on the Customize screen.
	if Engine.is_editor_hint() or not is_in_group(&"player"):
		return
	var look := get_tree().root.get_node_or_null("Appearance")
	if look:
		look.changed.connect(_apply_look)  # disconnects itself when this figure is freed
		_apply_look()


func _apply_look() -> void:
	var look := get_tree().root.get_node_or_null("Appearance") if is_inside_tree() else null
	if look:
		look.apply_to(self)


func _process(_delta: float) -> void:
	if not visible:
		return
	if Ink.boil_frame() != _frame or breathe:
		queue_redraw()
	var hl := get_node_or_null("HandL") as Node2D
	if hl:
		hl.position = _hand_l
	var hr := get_node_or_null("HandR") as Node2D
	if hr:
		hr.position = _hand_r


func hand_position(right := true) -> Vector2:
	return _hand_r if right else _hand_l


func head_position() -> Vector2:
	return _joints().head


func _limb_dir(degrees: float) -> Vector2:
	# 0 = straight down, positive = forward (+x).
	var r := deg_to_rad(degrees)
	return Vector2(sin(r), cos(r))


func _joints() -> Dictionary:
	var bob := sin(Time.get_ticks_msec() / 450.0) * 1.2 if breathe and pose != Pose.FLAT else 0.0
	# Sitting on the floor puts the hips on the ground instead of on the legs.
	var hip_height := 4.0 if pose == Pose.SIT_FLOOR else THIGH + SHIN
	var hip := Vector2(0, -hip_height + bob)
	# Torso points up, leaning forward with +lean.
	var up := Vector2(sin(deg_to_rad(lean)), -cos(deg_to_rad(lean)))
	var neck := hip + up * TORSO
	var shoulder := hip + up * (TORSO - 6.0)
	var head_dir := up.rotated(deg_to_rad(head_tilt))
	var head := neck + head_dir * (HEAD_RADIUS + 2.0)
	var j := {"hip": hip, "neck": neck, "shoulder": shoulder, "head": head, "head_dir": head_dir}
	var torso_angle := lean
	j.elbow_l = shoulder + _limb_dir(arm_l + torso_angle) * UPPER_ARM
	j.hand_l = j.elbow_l + _limb_dir(arm_l + elbow_l + torso_angle) * FOREARM
	j.elbow_r = shoulder + _limb_dir(arm_r + torso_angle) * UPPER_ARM
	j.hand_r = j.elbow_r + _limb_dir(arm_r + elbow_r + torso_angle) * FOREARM
	j.knee_l = hip + _limb_dir(leg_l) * THIGH
	j.foot_l = j.knee_l + _limb_dir(leg_l - knee_l) * SHIN
	j.knee_r = hip + _limb_dir(leg_r) * THIGH
	j.foot_r = j.knee_r + _limb_dir(leg_r - knee_r) * SHIN
	return j


func _draw() -> void:
	_frame = Ink.boil_frame()
	var rng := Ink.rng_for(hash(name) + 7)
	var j := _joints()
	_hand_l = j.hand_l
	_hand_r = j.hand_r
	var w := line_width
	var wob := 1.2
	if robe:
		# The robe hides the torso and legs; only the neck shows above the collar.
		var hem := 6.0
		var collar: Vector2 = j.shoulder + Vector2(0, 4)
		Ink.shape(self, PackedVector2Array([collar + Vector2(-11, 0), collar + Vector2(11, 0),
				Vector2(26, -hem), Vector2(-26, -hem)]), robe_color, ink_color, w * 0.8, wob, rng)
		Ink.line(self, PackedVector2Array([collar, j.neck]), ink_color, w, wob, rng)
	elif jumpsuit_color.a > 0.0:
		# Thick inked limbs with the suit color inside, and a filled torso.
		for leg in [[j.hip, j.knee_l, j.foot_l], [j.hip, j.knee_r, j.foot_r]]:
			Ink.line(self, PackedVector2Array(leg), ink_color, w + 7.0, wob, rng)
			Ink.line(self, PackedVector2Array(leg), jumpsuit_color, w + 1.0, wob * 0.5, rng)
		var collar: Vector2 = j.shoulder + Vector2(0, 2)
		Ink.line(self, PackedVector2Array([collar, j.neck]), ink_color, w, wob, rng)
		Ink.shape(self, PackedVector2Array([collar + Vector2(-10, 0), collar + Vector2(10, 0),
				j.hip + Vector2(11, 4), j.hip + Vector2(-11, 4)]), jumpsuit_color, ink_color, w * 0.8, wob, rng)
	else:
		Ink.line(self, PackedVector2Array([j.hip, j.knee_l, j.foot_l]), ink_color, w, wob, rng)
		Ink.line(self, PackedVector2Array([j.hip, j.knee_r, j.foot_r]), ink_color, w, wob, rng)
		Ink.line(self, PackedVector2Array([j.hip, j.neck]), ink_color, w, wob, rng)
	Ink.line(self, PackedVector2Array([j.shoulder, j.elbow_l, j.hand_l]), ink_color, w, wob, rng)
	Ink.line(self, PackedVector2Array([j.shoulder, j.elbow_r, j.hand_r]), ink_color, w, wob, rng)
	if jumpsuit_color.a > 0.0 and not robe:
		for elbow: Vector2 in [j.elbow_l, j.elbow_r]:
			var cuff: Vector2 = j.shoulder.lerp(elbow, 0.75)
			Ink.line(self, PackedVector2Array([j.shoulder, cuff]), ink_color, w + 6.0, wob, rng)
			Ink.line(self, PackedVector2Array([j.shoulder, cuff]), jumpsuit_color, w + 0.5, wob * 0.5, rng)
	if hair == Hair.BOB:
		_draw_hair_back(j.head, j.head_dir, w, wob, rng)
	Ink.circle(self, j.head, HEAD_RADIUS, Ink.PAPER_LIGHT, ink_color, w, wob * 0.8, rng)
	_draw_face(j.head, j.head_dir, rng)
	if hair == Hair.BOB:
		_draw_bangs(j.head, j.head_dir, w, wob, rng)
	if beard:
		var down: Vector2 = -j.head_dir
		var side: Vector2 = j.head_dir.orthogonal()
		Ink.shape(self, PackedVector2Array([j.head + side * 12 + down * 6, j.head - side * 4 + down * 8,
				j.head + side * 4 + down * 34]), Ink.CHALK, ink_color, w * 0.7, wob, rng)
	if hat:
		var hd: Vector2 = j.head_dir
		var side: Vector2 = hd.orthogonal()
		var base: Vector2 = j.head + hd * (HEAD_RADIUS * 0.55)
		_draw_hat(base, hd, side, w * 0.8, wob, rng)


## Bob cut, the part behind the head: rounds over the top and falls to the jaw.
func _draw_hair_back(head: Vector2, up: Vector2, w: float, wob: float, rng: RandomNumberGenerator) -> void:
	var side := up.orthogonal()
	var r := HEAD_RADIUS
	var pts := PackedVector2Array()
	for uv: Vector2 in [Vector2(r + 4, -r * 0.65), Vector2(r + 5, 0), Vector2(r * 0.8, r * 0.85), Vector2(0, r + 5),
			Vector2(-r * 0.8, r * 0.85), Vector2(-r - 5, 0), Vector2(-r - 4, -r * 0.65)]:
		pts.append(head + side * uv.x + up * uv.y)
	Ink.shape(self, pts, hair_color, ink_color, w * 0.8, wob, rng)


## Bob cut bangs across the forehead, stopping just above the eyes.
func _draw_bangs(head: Vector2, up: Vector2, w: float, wob: float, rng: RandomNumberGenerator) -> void:
	var side := up.orthogonal()
	var r := HEAD_RADIUS
	var pts := PackedVector2Array()
	for uv: Vector2 in [Vector2(-r * 0.98, r * 0.32), Vector2(r * 0.98, r * 0.32), Vector2(r * 0.72, r * 0.86),
			Vector2(0, r + 1), Vector2(-r * 0.72, r * 0.86)]:
		pts.append(head + side * uv.x + up * uv.y)
	Ink.shape(self, pts, hair_color, ink_color, w * 0.7, wob * 0.6, rng)


## Hat in head space: `up` points out of the top of the head, `side` across it.
func _draw_hat(base: Vector2, up: Vector2, side: Vector2, w: float, wob: float,
		rng: RandomNumberGenerator) -> void:
	var c := hat_color
	var ink := ink_color
	match hat_shape:
		HatShape.WIDE_BRIM:
			Ink.shape(self, PackedVector2Array([base + side * 13 + up * 3, base - side * 13 + up * 3,
					base + up * 44 - side * 8]), c, ink, w, wob, rng)
			Ink.shape(self, PackedVector2Array([base + side * 32, base - side * 32,
					base - side * 28 + up * 6, base + side * 28 + up * 6]), c, ink, w, wob, rng)
		HatShape.FLOPPY:
			# Rises, then droops over the back of the head.
			Ink.shape(self, PackedVector2Array([base - side * 20, base + up * 32 - side * 2,
					base + up * 14 + side * 30, base + up * 7 + side * 22, base + side * 20]), c, ink, w, wob, rng)
			Ink.circle(self, base + up * 11 + side * 34, 5.0, Ink.PAPER_LIGHT, ink, w * 0.7, wob * 0.5, rng)
		HatShape.TOP_HAT:
			Ink.shape(self, PackedVector2Array([base + side * 13 + up * 3, base - side * 13 + up * 3,
					base - side * 13 + up * 36, base + side * 13 + up * 36]), c, ink, w, wob, rng)
			draw_line(base + side * 13 + up * 10, base - side * 13 + up * 10, c.darkened(0.45), 4.0, true)
			Ink.shape(self, PackedVector2Array([base + side * 24, base - side * 24,
					base - side * 22 + up * 5, base + side * 22 + up * 5]), c, ink, w, wob, rng)
		HatShape.CAP:
			# Peaked cap: a low crown with a stiff visor over the face.
			var crown := PackedVector2Array()
			for i in 9:
				var a := PI * i / 8.0
				crown.append(base + side * cos(a) * 18 + up * (sin(a) * 13 - 1))
			Ink.shape(self, crown, c, ink, w, wob, rng)
			Ink.shape(self, PackedVector2Array([base - side * 6, base - side * 30 - up * 3,
					base - side * 28 + up * 3, base - side * 4 + up * 4]), c.darkened(0.35), ink, w, wob, rng)
			Ink.circle(self, base + up * 7 - side * 2, 3.5, Ink.GOLD, ink, w * 0.5, wob * 0.3, rng)
		HatShape.BEANIE:
			var dome := PackedVector2Array()
			for i in 9:
				var a := PI * i / 8.0
				dome.append(base + side * cos(a) * 19 + up * (sin(a) * 18 - 2))
			Ink.shape(self, dome, c, ink, w, wob, rng)
			Ink.shape(self, PackedVector2Array([base + side * 20 - up * 3, base - side * 20 - up * 3,
					base - side * 20 + up * 4, base + side * 20 + up * 4]), c.darkened(0.2), ink, w, wob, rng)
			Ink.circle(self, base + up * 21, 6.0, c.lightened(0.35), ink, w * 0.7, wob * 0.5, rng)
		_:
			Ink.shape(self, PackedVector2Array([base + side * 22, base - side * 22,
					base + up * 46 - side * 10]), c, ink, w, wob, rng)


func _draw_face(head: Vector2, up: Vector2, rng: RandomNumberGenerator) -> void:
	# Features sit on the forward (+x) half of the head.
	var fwd := up.orthogonal() * -1.0
	if fwd.x < 0:
		fwd = -fwd
	var eye := head + fwd * 7.0 + up * 3.0
	var eye2 := head + fwd * 1.0 + up * 3.0
	var mouth := head + fwd * 5.0 - up * 7.0
	var c := ink_color
	match face:
		Face.SHOCKED:
			Ink.circle(self, eye, 3.0, Ink.PAPER_LIGHT, c, 1.5, 0.3, rng)
			Ink.circle(self, eye2, 3.0, Ink.PAPER_LIGHT, c, 1.5, 0.3, rng)
			Ink.circle(self, mouth, 3.5, c, c, 1.0, 0.4, rng)
		Face.DIZZY:
			for e: Vector2 in [eye, eye2]:
				draw_line(e + Vector2(-2.5, -2.5), e + Vector2(2.5, 2.5), c, 1.8, true)
				draw_line(e + Vector2(-2.5, 2.5), e + Vector2(2.5, -2.5), c, 1.8, true)
			Ink.line(self, PackedVector2Array([mouth - fwd * 4, mouth + up * 1.5, mouth + fwd * 4]), c, 1.8, 0.8, rng)
		Face.SLEEPY:
			draw_line(eye - fwd * 2.5, eye + fwd * 2.5, c, 1.8, true)
			draw_line(eye2 - fwd * 2.5, eye2 + fwd * 2.5, c, 1.8, true)
			draw_line(mouth - fwd * 2, mouth + fwd * 2, c, 1.6, true)
		_:
			draw_circle(eye, 2.2, c)
			draw_circle(eye2, 2.2, c)
			match face:
				Face.HAPPY:
					Ink.line(self, PackedVector2Array([mouth - fwd * 5 + up * 2, mouth - up * 2, mouth + fwd * 5 + up * 2]), c, 1.8, 0.4, rng)
				Face.WORRIED:
					Ink.line(self, PackedVector2Array([mouth - fwd * 5 - up * 1, mouth + up * 2, mouth + fwd * 5 - up * 1]), c, 1.8, 0.4, rng)
					draw_line(eye + up * 5 - fwd * 3, eye + up * 7 + fwd * 2, c, 1.5, true)
				Face.ANGRY:
					draw_line(eye + up * 7 - fwd * 3, eye + up * 4 + fwd * 3, c, 2.0, true)
					draw_line(eye2 + up * 4 - fwd * 3, eye2 + up * 7 + fwd * 3, c, 2.0, true)
					draw_line(mouth - fwd * 4, mouth + fwd * 4, c, 2.0, true)
				_:
					draw_line(mouth - fwd * 3, mouth + fwd * 3, c, 1.6, true)


func _apply_pose(p: Pose) -> void:
	var a: Array
	# lean, head, arm_l, elbow_l, arm_r, elbow_r, leg_l, knee_l, leg_r, knee_r
	match p:
		Pose.IDLE: a = [0, 0, -15, 10, 15, 10, -10, 0, 10, 0]
		Pose.WAVE: a = [0, 5, -15, 10, 125, 35, -10, 0, 10, 0]
		Pose.POINT: a = [5, 0, -15, 10, 90, 0, -10, 0, 10, 0]
		Pose.CHEER: a = [0, -10, -125, -25, 125, 25, -18, 0, 18, 0]
		Pose.PANIC: a = [-8, 10, -120, -45, 120, 45, -20, -15, 20, 15]
		Pose.SHRUG: a = [0, 10, -70, -90, 70, 90, -10, 0, 10, 0]
		Pose.WALK_A: a = [6, 0, 35, 20, -35, 20, 30, 0, -25, -30]
		Pose.WALK_B: a = [6, 0, -35, 20, 35, 20, -25, -30, 30, 0]
		Pose.HOLD: a = [0, 0, -15, 10, 60, 30, -10, 0, 10, 0]
		Pose.SIT: a = [-5, 0, 20, 30, 30, 30, 85, 90, 80, 90]
		Pose.FLAT: a = [0, 0, -100, 0, 100, 0, -25, 0, 25, 0]
		# Knees up, arms around them; the hips rest on the ground (see _joints).
		Pose.SIT_FLOOR: a = [12, 0, 55, 40, 65, 35, 112, 50, 118, 56]
		_: return
	lean = a[0]; head_tilt = a[1]; arm_l = a[2]; elbow_l = a[3]; arm_r = a[4]
	elbow_r = a[5]; leg_l = a[6]; knee_l = a[7]; leg_r = a[8]; knee_r = a[9]
