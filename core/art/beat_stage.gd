@tool
class_name BeatStage
extends Node2D
## Root of a beat's art scene. 1200x400 stage, drawn behind the beat text.
##
## Flags: any node with a "show_if" metadata condition (same syntax as choice
## conditions) is shown only while it passes. The director re-checks them on
## entering the beat and whenever flags change, so props can disappear once
## taken, Biscuit can look calmer after being fed, and so on.
##
## Animations: Outcome.anim and Beat.intro_anim are looked up first on a child
## AnimationPlayer, then in the built-in reactions below (the _r_* functions).
## Reactions act on the first visible node in the "player", "biscuit" and
## "wizard" groups (and "breakable" for crash), so most beats need no
## hand-made animation at all.

const SIZE := Vector2(1200, 400)

@export var background := Ink.PAPER_LIGHT:
	set(v): background = v; queue_redraw()
@export var floor_y := 340.0:
	set(v): floor_y = v; queue_redraw()
@export var floor_color := Color(0, 0, 0, 0):
	set(v): floor_color = v; queue_redraw()

var _tweens: Array[Tween] = []
var _skipping := false
var _frame := -1


func _process(_delta: float) -> void:
	if Ink.boil_frame() != _frame:
		queue_redraw()


func _draw() -> void:
	_frame = Ink.boil_frame()
	draw_rect(Rect2(Vector2.ZERO, SIZE), background)
	if floor_color.a > 0:
		draw_rect(Rect2(0, floor_y, SIZE.x, SIZE.y - floor_y), floor_color)
	Ink.line(self, PackedVector2Array([Vector2(-10, floor_y), Vector2(SIZE.x + 10, floor_y)]),
			Ink.INK, 3.0, 1.5, Ink.rng_for(11))


# --- Flags -------------------------------------------------------------------

## Shows/hides nodes by their "show_if" metadata. `helpers` is GameState (or
## anything with has/count/flag/seen).
func apply_flags(helpers: Object) -> void:
	for node in conditional_nodes(self):
		(node as CanvasItem).visible = FlagLogic.evaluate(String(node.get_meta("show_if")), helpers)


## Every CanvasItem under `root` that has a "show_if" condition.
static func conditional_nodes(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child in root.get_children():
		if child is CanvasItem and child.has_meta("show_if"):
			out.append(child)
		out.append_array(conditional_nodes(child))
	return out


# --- Animations --------------------------------------------------------------

## True if `anim_name` is on the AnimationPlayer or is a built-in reaction.
func has_anim(anim_name: StringName) -> bool:
	var player := get_node_or_null("AnimationPlayer") as AnimationPlayer
	return (player != null and player.has_animation(anim_name)) or has_method("_r_" + anim_name)


## Built-in reaction names, for the validator and docs.
static func reaction_names() -> PackedStringArray:
	var out: PackedStringArray = []
	for m in (BeatStage as Script).get_script_method_list():
		if String(m.name).begins_with("_r_"):
			out.append(String(m.name).substr(3))
	return out


## Plays an animation and waits for it. Returns false if there's none by that name.
func play_anim(anim_name: StringName) -> bool:
	if anim_name == &"":
		return false
	_skipping = false
	var player := get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player != null and player.has_animation(anim_name):
		if Fx.instant:
			return true
		player.play(anim_name)
		await player.animation_finished
		return true
	if has_method("_r_" + anim_name):
		if Fx.instant:
			return true
		await call("_r_" + anim_name)
		return true
	return false


## Hurries whatever is playing to its end (the player clicked to skip).
func skip() -> void:
	_skipping = true
	for t in _tweens:
		if t.is_valid() and t.is_running():
			t.set_speed_scale(40.0)
	var player := get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player and player.is_playing():
		player.speed_scale = 40.0


func actor(group: StringName) -> Node2D:
	for node in get_tree().get_nodes_in_group(group):
		if node is Node2D and is_ancestor_of(node) and node.is_visible_in_tree():
			return node
	return null


# --- Reaction building blocks -------------------------------------------------

func _tween() -> Tween:
	_tweens = _tweens.filter(func(t: Tween) -> bool: return t.is_valid())
	var t := create_tween()
	if _skipping:
		t.set_speed_scale(40.0)
	_tweens.append(t)
	return t


func _wait(seconds: float) -> void:
	await _tween().tween_interval(seconds).finished


func _walk(fig: Node2D, to_x: float, duration: float, run := false) -> void:
	if fig == null:
		return
	if not is_equal_approx(to_x, fig.position.x):
		fig.scale.x = absf(fig.scale.x) * signf(to_x - fig.position.x)  # face the way they walk
	var t := _tween()
	t.tween_property(fig, "position:x", to_x, duration)
	var steps := maxi(1, int(duration / (0.09 if run else 0.13)))
	if fig is StickFigure:
		var legs := _tween()
		for i in steps:
			legs.tween_callback(func() -> void:
				if is_instance_valid(fig):
					fig.pose = StickFigure.Pose.WALK_A if i % 2 == 0 else StickFigure.Pose.WALK_B)
			legs.tween_interval(0.09 if run else 0.13)
		legs.tween_callback(func() -> void:
			if is_instance_valid(fig):
				fig.pose = StickFigure.Pose.IDLE)
	await t.finished


func _jump(fig: Node2D, height := 40.0, duration := 0.35) -> void:
	if fig == null:
		return
	var y := fig.position.y
	var t := _tween()
	t.tween_property(fig, "position:y", y - height, duration / 2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(fig, "position:y", y, duration / 2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished


func _props(fig: Node, props: Dictionary) -> void:
	if fig == null:
		return
	for key in props:
		fig.set(key, props[key])


## Puff of chalky smoke at a point.
func _poof(at: Vector2, radius := 90.0) -> void:
	Fx.sound(&"poof")
	var t := _tween().set_parallel()
	for i in 7:
		var puff := InkShape.new()
		puff.name = "Puff%d" % i
		puff.kind = InkShape.Kind.ELLIPSE
		puff.size = Vector2.ONE * radius * randf_range(0.6, 1.0)
		puff.fill_color = Ink.CHALK
		puff.position = at + Vector2.from_angle(TAU * i / 7.0) * radius * 0.45
		puff.scale = Vector2.ONE * 0.2
		add_child(puff)
		t.tween_property(puff, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(puff, "modulate:a", 0.0, 0.35).set_delay(0.35)
		t.tween_callback(puff.queue_free).set_delay(0.75)
	await _wait(0.3)


## Floating text (e.g. "!" or "Zzz") that rises and fades.
func _pop_text(text: String, at: Vector2, color := Ink.INK, font_size := 40) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Ink.PAPER_LIGHT)
	label.add_theme_constant_override("outline_size", 8)
	label.position = at - Vector2(font_size * 0.3 * text.length(), font_size)
	add_child(label)
	var t := _tween()
	t.tween_property(label, "position:y", label.position.y - 40, 0.8)
	t.parallel().tween_property(label, "modulate:a", 0.0, 0.3).set_delay(0.6)
	t.tween_callback(label.queue_free)


func _flash(color := Color.WHITE) -> void:
	var rect := Polygon2D.new()
	rect.polygon = PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, 0), SIZE, Vector2(0, SIZE.y)])
	rect.color = color
	add_child(rect)
	var t := _tween()
	t.tween_property(rect, "modulate:a", 0.0, 0.3)
	t.tween_callback(rect.queue_free)


func _head(fig: Node2D) -> Vector2:
	if fig is StickFigure:
		return fig.position + (fig as StickFigure).head_position() * fig.scale
	if fig is CatFigure:
		return fig.position + Vector2(36, -70) * (fig as CatFigure).size_scale * fig.scale
	return fig.position if fig else SIZE / 2


func _middle(fig: Node2D) -> Vector2:
	if fig is CatFigure:
		return fig.position + Vector2(0, -40) * (fig as CatFigure).size_scale
	if fig is StickFigure:
		return fig.position + Vector2(0, -80)
	return fig.position if fig else SIZE / 2


func _shake() -> void:
	Fx.shake(self, 12.0, 0.3)


# --- Reactions (use these names in Outcome.anim / Beat.intro_anim) -------------

## Default intro: the player walks in from the left.
func _r_intro() -> void:
	var a := actor(&"player")
	if a == null:
		return
	var x := a.position.x
	a.position.x = x - 180
	await _walk(a, x, 0.45)


func _r_walk_off() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if b and not (b is CatFigure and b.lying):
		_walk(b, SIZE.x + 400, 1.2)
	await _walk(a, SIZE.x + 80, 0.9)


## Walking off without Biscuit: he stays behind and settles in for a nap.
func _r_walk_off_alone() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	_props(b, {"mood": CatFigure.Mood.SLEEPY})
	await _walk(a, SIZE.x + 80, 0.9)
	if b is CatFigure and not b.lying:
		_props(b, {"lying": true})
		_pop_text("zzz", _head(b), Ink.INK, 28)
		await _wait(0.3)


## Picks up the basket (a node named "Basket" in the scene) and walks off
## carrying it in the player's left hand.
func _r_carry_off() -> void:
	var a := actor(&"player") as StickFigure
	var basket := get_node_or_null("Basket") as Node2D
	if a == null or basket == null:
		await _r_walk_off()
		return
	await _walk(a, basket.position.x - 40.0 * signf(basket.position.x - a.position.x), 0.5)
	var hand := a.get_node_or_null("HandL") as Node2D
	if hand:
		Fx.sound(&"boing", -8.0, 1.3)
		var lift := _tween()
		lift.tween_property(basket, "position", a.position + a.hand_position(false) * a.scale + Vector2(0, 38), 0.2)
		await lift.finished
		basket.reparent(hand)
		basket.position = Vector2(0, 38)
		basket.scale = Vector2(0.75, 0.75)
	await _walk(a, SIZE.x + 80, 0.8)


func _r_hop() -> void:
	var a := actor(&"player")
	Fx.sound(&"boing", -6.0)
	_props(a, {"face": StickFigure.Face.HAPPY})
	await _jump(a, 30, 0.3)
	await _wait(0.15)


func _r_feed() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	_props(a, {"pose": StickFigure.Pose.HOLD})
	await _wait(0.3)
	Fx.sound(&"meow")
	_props(b, {"mood": CatFigure.Mood.HAPPY})
	_pop_text("<3", _head(b), Ink.RED, 44)
	await _wait(0.6)
	_props(b, {"lying": true, "mood": CatFigure.Mood.SLEEPY})
	_pop_text("purrr", _head(b) + Vector2(0, 30), Ink.INK, 28)
	await _wait(0.6)


func _r_ride() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if a == null or b == null:
		return
	var seat := b.position + Vector2(-10, -60 * (b as CatFigure).size_scale + 20)
	Fx.sound(&"boing")
	var t := _tween()
	t.tween_property(a, "position", seat, 0.35).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(func() -> void: _props(a, {"pose": StickFigure.Pose.SIT, "face": StickFigure.Face.SHOCKED}))
	await t.finished
	_props(b, {"mood": CatFigure.Mood.WILD})
	await _wait(0.2)
	b.scale.x = absf(b.scale.x)  # face the way he's about to bolt
	a.scale.x = absf(a.scale.x)
	Fx.sound(&"whoosh")
	var dash := _tween().set_parallel()
	dash.tween_property(b, "position:x", SIZE.x + 500, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	dash.tween_property(a, "position:x", SIZE.x + 500 + (seat.x - b.position.x), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await dash.finished
	await _wait(0.2)
	Fx.sound(&"splash")
	_shake()
	await _wait(0.4)


func _r_double() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if b == null:
		return
	Fx.sound(&"zap")
	_flash(Color(Ink.GOLD, 0.6))
	await _poof(_middle(b) + Vector2(-260, 0), 120)
	var twin := b.duplicate() as Node2D
	twin.name = "BiscuitTwin"
	twin.position.x -= 260
	add_child(twin)
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	Fx.sound(&"meow", 0.0, 0.8)
	await _wait(0.8)


func _r_dizzy() -> void:
	var a := actor(&"player")
	if a == null:
		return
	_props(a, {"face": StickFigure.Face.DIZZY})
	Fx.sound(&"zap", -4.0)
	var colors := [Ink.RED, Ink.GOLD, Ink.GREEN, Color("6c5aa8")]
	for i in 4:
		_pop_text("*", _head(a) + Vector2(randf_range(-40, 40), randf_range(-30, 10)), colors[i], 48)
	var t := _tween()
	t.tween_property(a, "rotation", TAU, 0.6)
	t.tween_callback(func() -> void: a.rotation = 0)
	await t.finished
	var fall := _tween()
	fall.tween_property(a, "rotation", -PI / 2, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await fall.finished
	Fx.sound(&"thud")
	await _wait(0.4)


func _r_swat() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if a == null:
		return
	_props(b, {"mood": CatFigure.Mood.WILD})
	if b:
		var lunge := _tween()
		lunge.tween_property(b, "position:x", a.position.x + 220, 0.25).set_trans(Tween.TRANS_BACK)
		await lunge.finished
	Fx.sound(&"thud")
	_shake()
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	var fly := _tween().set_parallel()
	fly.tween_property(a, "position", Vector2(-120, a.position.y - 160), 0.5).set_trans(Tween.TRANS_QUAD)
	fly.tween_property(a, "rotation", -TAU * 1.5, 0.5)
	await fly.finished
	for i in 3:
		Fx.sound(&"thud", -6.0 - i * 3, 1.3)
		await _wait(0.18)


func _r_launch() -> void:
	var a := actor(&"player")
	if a == null:
		return
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	Fx.sound(&"whoosh")
	var fly := _tween().set_parallel()
	fly.tween_property(a, "position", Vector2(SIZE.x + 150, -200), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fly.tween_property(a, "rotation", TAU * 2, 0.7)
	await fly.finished
	await _wait(0.3)


func _r_squash() -> void:
	var a := actor(&"player")
	if a == null:
		return
	_flash(Color(Ink.GOLD, 0.7))
	Fx.sound(&"zap")
	await _wait(0.15)
	var t := _tween()
	t.tween_property(a, "scale:y", 0.12, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(a, "scale:x", 1.4 * signf(a.scale.x), 0.2)
	await t.finished
	_props(a, {"face": StickFigure.Face.DIZZY, "ink_color": Color("7a4a2a")})
	Fx.sound(&"thud")
	_shake()
	await _wait(0.5)


func _r_zoomies() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if b == null:
		return
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	_props(b, {"mood": CatFigure.Mood.WILD})
	var home := b.position
	var facing := b.scale.x
	for x in [180.0, 1020.0, 300.0, 900.0]:
		Fx.sound(&"boing", -4.0, randf_range(0.9, 1.3))
		var t := _tween().set_parallel()
		t.tween_property(b, "position:x", x, 0.28)
		t.tween_property(b, "scale:x", signf(x - b.position.x) * absf(b.scale.x), 0.01)
		_jump(b, 60, 0.28)
		await t.finished
	b.scale.x = facing
	var back := _tween()
	back.tween_property(b, "position", home, 0.2)
	await back.finished


func _r_grow() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit") as CatFigure
	if b == null:
		return
	await _poof(_middle(b), 160)
	_props(b, {"lying": false, "mood": CatFigure.Mood.WILD})
	Fx.sound(&"zap", 0.0, 0.6)
	var t := _tween()
	t.tween_property(b, "size_scale", b.size_scale * 2.2, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	await t.finished
	_shake()
	Fx.sound(&"meow", 0.0, 0.6)
	await _wait(0.5)


func _r_plaid() -> void:
	var a := actor(&"player")
	var b := actor(&"biscuit")
	if b == null:
		return
	Fx.sound(&"zap")
	await _poof(_middle(b), 150)
	_props(b, {"plaid": true, "mood": CatFigure.Mood.HAPPY})
	_props(a, {"pose": StickFigure.Pose.SHRUG, "face": StickFigure.Face.WORRIED})
	await _wait(0.7)


func _r_shrink() -> void:
	await _shrink_to(1.0)
	var a := actor(&"player")
	_props(a, {"pose": StickFigure.Pose.CHEER, "face": StickFigure.Face.HAPPY})
	Fx.sound(&"new")
	await _jump(a, 40, 0.35)


func _r_half_shrink() -> void:
	await _shrink_to(1.8)
	_props(actor(&"player"), {"pose": StickFigure.Pose.SHRUG, "face": StickFigure.Face.WORRIED})
	await _wait(0.5)


func _shrink_to(target: float) -> void:
	var b := actor(&"biscuit") as CatFigure
	if b == null:
		return
	Fx.sound(&"zap")
	_flash(Color(Ink.GOLD, 0.5))
	await _poof(_middle(b), 150)
	var t := _tween()
	t.tween_property(b, "size_scale", target, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.mood = CatFigure.Mood.CALM
	await t.finished
	Fx.sound(&"meow", -2.0, 1.4)
	_pop_text("?", _head(b), Ink.INK, 40)
	await _wait(0.4)


func _r_disguise() -> void:
	var b := actor(&"biscuit")
	if b == null:
		return
	await _poof(_middle(b), 140)
	_props(b, {"disguise": true, "lying": false, "mood": CatFigure.Mood.HAPPY})
	await _wait(0.5)


func _r_hide_cat() -> void:
	var b := actor(&"biscuit")
	if b == null:
		return
	_props(b, {"lying": false})
	await _walk(b, SIZE.x + 400, 0.9)


func _r_crash() -> void:
	var b := actor(&"biscuit")
	if b == null:
		return
	var target: Node2D = null
	for node in get_tree().get_nodes_in_group(&"breakable"):
		if node is Node2D and is_ancestor_of(node) and node.is_visible_in_tree():
			target = node
			break
	if target == null:
		target = get_node_or_null("Shed") as Node2D
	var to := target.position if target else Vector2(SIZE.x - 200, b.position.y)
	_props(b, {"lying": false, "mood": CatFigure.Mood.WILD})
	var t := _tween()
	t.tween_property(b, "position", Vector2(to.x, b.position.y), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await t.finished
	Fx.sound(&"crash")
	_shake()
	await _poof(to + Vector2(0, -70), 180)
	if target:
		target.hide()
	_props(actor(&"player"), {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	await _wait(0.6)


func _r_startle() -> void:
	var a := actor(&"player")
	if a == null:
		return
	Fx.sound(&"thud", 0.0, 1.4)
	_pop_text("CHOMP", _middle(a) + Vector2(60, -40), Ink.RED, 34)
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	var t := _tween()
	t.tween_property(a, "position:x", a.position.x - 120, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_jump(a, 50, 0.3)
	_shake()
	await t.finished
	await _wait(0.4)


func _r_flee() -> void:
	var a := actor(&"player")
	if a == null:
		return
	a.scale.x = -absf(a.scale.x)
	_props(a, {"face": StickFigure.Face.WORRIED})
	Fx.sound(&"whoosh")
	await _walk(a, -120, 0.6, true)
	await _wait(0.3)


func _r_busted() -> void:
	var w := actor(&"wizard")
	var a := actor(&"player")
	_props(a, {"face": StickFigure.Face.WORRIED, "pose": StickFigure.Pose.SHRUG})
	await _wait(0.2)
	if w:
		_props(w, {"face": StickFigure.Face.ANGRY, "pose": StickFigure.Pose.POINT})
		_pop_text("!", _head(w) + Vector2(0, -50), Ink.RED, 72)
	Fx.sound(&"thud")
	_shake()
	await _wait(0.8)


func _r_cheer() -> void:
	var a := actor(&"player")
	_props(a, {"pose": StickFigure.Pose.CHEER, "face": StickFigure.Face.HAPPY})
	_props(actor(&"biscuit"), {"mood": CatFigure.Mood.HAPPY})
	for i in 2:
		Fx.sound(&"boing", -4.0, 1.0 + i * 0.2)
		await _jump(a, 40, 0.32)
	await _wait(0.3)


func _r_storm_off() -> void:
	var w := actor(&"wizard")
	if w == null:
		return
	_props(w, {"face": StickFigure.Face.ANGRY})
	_pop_text("!!", _head(w) + Vector2(0, -50), Ink.RED, 64)
	Fx.sound(&"thud")
	await _wait(0.3)
	await _walk(w, SIZE.x + 120, 0.6, true)
	_props(actor(&"player"), {"face": StickFigure.Face.HAPPY, "pose": StickFigure.Pose.SHRUG})
	await _wait(0.4)


func _r_laugh() -> void:
	var w := actor(&"wizard")
	if w == null:
		return
	_props(w, {"face": StickFigure.Face.HAPPY, "pose": StickFigure.Pose.CHEER})
	_props(actor(&"biscuit"), {"mood": CatFigure.Mood.HAPPY})
	for i in 3:
		_pop_text("HA", _head(w) + Vector2(randf_range(-40, 40), -40), Ink.INK, 36)
		Fx.sound(&"boing", -8.0, 1.4 + i * 0.1)
		await _jump(w, 20, 0.25)
	await _wait(0.3)


func _r_toad() -> void:
	var a := actor(&"player")
	if a == null:
		return
	Fx.sound(&"zap")
	_flash(Color(Ink.GREEN, 0.5))
	await _poof(_middle(a), 90)
	a.hide()
	var toad := Node2D.new()
	toad.name = "Toad"
	toad.position = a.position
	add_child(toad)
	var body := InkShape.new()
	body.kind = InkShape.Kind.ELLIPSE
	body.size = Vector2(46, 28)
	body.position = Vector2(0, -14)
	body.fill_color = Color("7fae5a")
	toad.add_child(body)
	for x in [-9.0, 9.0]:
		var eye := InkShape.new()
		eye.name = "Eye%d" % x
		eye.kind = InkShape.Kind.ELLIPSE
		eye.size = Vector2(12, 12)
		eye.position = Vector2(x, -30)
		eye.fill_color = Ink.PAPER_LIGHT
		eye.width = 2.0
		toad.add_child(eye)
	_pop_text("ribbit", _middle(a) + Vector2(0, 20), Ink.GREEN, 30)
	Fx.sound(&"boing", -6.0, 0.6)
	await _jump(toad, 24, 0.3)
	await _wait(0.4)


func _r_burn() -> void:
	var a := actor(&"player")
	if a == null:
		return
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	_flash(Color(Ink.RED, 0.45))
	Fx.sound(&"zap", 0.0, 0.5)
	_pop_text("HOT", _head(a) + Vector2(0, -30), Ink.RED, 52)
	for i in 3:
		Fx.sound(&"boing", -6.0, 1.2 + i * 0.15)
		await _jump(a, 34, 0.24)
	_pop_text("~", _head(a) + Vector2(10, -10), Color(Ink.INK, 0.5), 40)
	await _wait(0.3)


func _r_slip() -> void:
	var a := actor(&"player")
	if a == null:
		return
	var soap := InkShape.new()
	soap.name = "Soap"
	soap.kind = InkShape.Kind.RECT
	soap.size = Vector2(28, 16)
	soap.fill_color = Color("c9e3f0")
	soap.position = _middle(a)
	add_child(soap)
	var fly := _tween().set_parallel()
	fly.tween_property(soap, "position", Vector2(SIZE.x + 60, 60), 0.6)
	fly.tween_property(soap, "rotation", TAU * 3, 0.6)
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	Fx.sound(&"whoosh", -4.0, 1.4)
	var fall := _tween()
	fall.tween_property(a, "rotation", -PI / 2 * signf(a.scale.x), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await fall.finished
	Fx.sound(&"thud")
	_shake()
	await fly.finished
	Fx.sound(&"splash", -6.0)
	await _wait(0.3)


func _r_sweat() -> void:
	var a := actor(&"player")
	_props(a, {"pose": StickFigure.Pose.SHRUG, "face": StickFigure.Face.WORRIED})
	if a:
		_pop_text("...", _head(a) + Vector2(10, -30), Ink.INK, 44)
	Fx.sound(&"thud", -10.0, 0.7)
	await _wait(0.9)


func _r_nest() -> void:
	var b := actor(&"biscuit")
	if b == null:
		return
	Fx.sound(&"meow", 0.0, 1.2)
	await _jump(b, 30, 0.3)
	_props(b, {"lying": true, "mood": CatFigure.Mood.HAPPY})
	_pop_text("<3", _head(b), Ink.RED, 40)
	_props(actor(&"player"), {"face": StickFigure.Face.WORRIED, "pose": StickFigure.Pose.SHRUG})
	await _wait(0.8)


func _r_hatch() -> void:
	var a := actor(&"player")
	if a == null:
		return
	var at := a.position + (a as StickFigure).hand_position() * a.scale if a is StickFigure else _middle(a)
	await _poof(at, 50)
	var chick := InkShape.new()
	chick.name = "Chick"
	chick.kind = InkShape.Kind.ELLIPSE
	chick.size = Vector2(26, 24)
	chick.fill_color = Color("f7e08a")
	chick.position = at + Vector2(0, -16)
	add_child(chick)
	Fx.sound(&"new")
	_pop_text("peep!", at + Vector2(0, -30), Ink.GOLD, 30)
	await _jump(chick, 26, 0.3)
	_props(a, {"pose": StickFigure.Pose.CHEER, "face": StickFigure.Face.HAPPY})
	await _jump(chick, 20, 0.25)
	await _wait(0.4)


# --- Chapter 3: the moon lantern ----------------------------------------------
# These look for a node named "Lantern" (with an optional "Glow" child that
# fades in as it lights), "MoonChick" and "Grizelda".

func _lantern() -> Node2D:
	return get_node_or_null("Lantern") as Node2D


func _light_lantern(alpha: float, duration := 0.5) -> void:
	var glow := _lantern().get_node_or_null("Glow") as CanvasItem if _lantern() else null
	if glow:
		_tween().tween_property(glow, "modulate:a", alpha, duration)


## Lantern floats up out of sight, fully lit, to cheers.
func _r_lantern_rise() -> void:
	var l := _lantern()
	if l == null:
		return
	Fx.sound(&"new")
	_light_lantern(1.0, 0.4)
	await _wait(0.3)
	var t := _tween().set_parallel()
	t.tween_property(l, "position:y", -160.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_property(l, "rotation", 0.0, 0.4)
	_props(actor(&"player"), {"pose": StickFigure.Pose.CHEER, "face": StickFigure.Face.HAPPY})
	Fx.sound(&"ending", -6.0)
	for i in 3:
		_pop_text("hooray", Vector2(randf_range(80, 400), 230), Ink.INK, 26)
		await _wait(0.3)
	await t.finished


## Lifts halfway, then hangs there wobbling.
func _r_lantern_half() -> void:
	var l := _lantern()
	if l == null:
		return
	Fx.sound(&"whoosh", -6.0, 0.8)
	_light_lantern(0.35)
	var t := _tween()
	t.tween_property(l, "position:y", l.position.y - 60.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await t.finished
	var wobble := _tween()
	for i in 3:
		wobble.tween_property(l, "rotation", 0.12 * (1 if i % 2 == 0 else -1), 0.15)
	wobble.tween_property(l, "rotation", 0.0, 0.15)
	await wobble.finished


func _sing(singers: Array, rounds := 4) -> void:
	for i in rounds:
		var who: Node2D = singers[i % singers.size()]
		if who:
			_pop_text("~", _head(who) + Vector2(randf_range(-10, 30), -30), Ink.RED if i % 2 else Ink.GOLD, 40)
		Fx.sound(&"pop", -6.0, 1.0 + 0.12 * (i % 4))
		await _wait(0.25)


func _r_lantern_song() -> void:
	var a := actor(&"player")
	_props(a, {"pose": StickFigure.Pose.CHEER, "face": StickFigure.Face.HAPPY})
	await _sing([a], 5)
	await _r_lantern_rise()


func _r_duet() -> void:
	var a := actor(&"player")
	var g := get_node_or_null("Grizelda") as Node2D
	_props(a, {"face": StickFigure.Face.HAPPY})
	_props(g, {"face": StickFigure.Face.HAPPY, "pose": StickFigure.Pose.CHEER})
	await _sing([a, g], 6)
	await _r_lantern_rise()


func _r_chick_rise() -> void:
	var chick := get_node_or_null("MoonChick") as Node2D
	var l := _lantern()
	if chick and l:
		Fx.sound(&"new", -4.0, 1.3)
		_pop_text("peep!", chick.position + Vector2(0, -20), Ink.GOLD, 28)
		var fly := _tween()
		fly.tween_property(chick, "position", l.position, 0.8).set_trans(Tween.TRANS_SINE)
		fly.tween_callback(chick.hide)
		await fly.finished
	await _r_lantern_rise()


func _r_lantern_shrink() -> void:
	var l := _lantern()
	if l == null:
		return
	Fx.sound(&"zap")
	await _poof(l.position, 120)
	var t := _tween()
	t.tween_property(l, "scale", Vector2(0.08, 0.08), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await t.finished
	_props(actor(&"player"), {"face": StickFigure.Face.SHOCKED, "pose": StickFigure.Pose.SHRUG})
	_pop_text("oops", l.position + Vector2(0, -30), Ink.INK, 30)
	await _wait(0.6)


## The wizard's sneeze: a blast of fire at the curtains.
func _r_achoo() -> void:
	var w := actor(&"wizard")
	var a := actor(&"player")
	if w == null:
		return
	var lean := _tween()
	lean.tween_property(w, "rotation", -0.15 * signf(w.scale.x), 0.4)
	await lean.finished
	_pop_text("ACHOO!", _head(w) + Vector2(0, -40), Ink.RED, 56)
	Fx.sound(&"thud")
	Fx.sound(&"zap", 0.0, 0.5)
	_flash(Color(Ink.GOLD, 0.6))
	_shake()
	_tween().tween_property(w, "rotation", 0.1 * signf(w.scale.x), 0.15)
	var target := get_node_or_null("Window") as Node2D
	var at := target.position if target else _head(w) + Vector2(-200 * signf(w.scale.x), 0)
	for i in 4:
		var flame := InkShape.new()
		flame.name = "Flame%d" % i
		flame.kind = InkShape.Kind.ELLIPSE
		flame.size = Vector2(36, 54)
		flame.fill_color = Ink.RED if i % 2 else Ink.GOLD
		flame.position = at + Vector2(-60 + i * 40, 40)
		flame.scale = Vector2(0.2, 0.2)
		add_child(flame)
		_tween().tween_property(flame, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	_props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED})
	await _wait(0.8)


# --- Prison --------------------------------------------------------------------
# These act on scene nodes named "Vent", "Window" (with a "Bars" child) and
# "Door" (with a "Panel" child that swings open).

func _laser(from: Vector2, to: Vector2) -> InkShape:
	var beam := InkShape.new()
	beam.name = "Laser"
	beam.kind = InkShape.Kind.LINE
	beam.points = PackedVector2Array([from, to])
	beam.line_color = Color("ff3b30")
	beam.width = 4.0
	beam.wobble = 0.3
	add_child(beam)
	return beam


## Crawls into the vent and meets the laser grid. Leaves a small pile of ash.
func _r_vent_lasers() -> void:
	var a := actor(&"player")
	var vent := get_node_or_null("Vent") as Node2D
	if a == null or vent == null:
		return
	await _walk(a, vent.position.x - 30.0, 0.6)
	_props(a, {"lean": 70.0, "pose": StickFigure.Pose.CUSTOM})
	var crawl := _tween()
	crawl.tween_property(a, "position", vent.position + Vector2(10, 60), 0.35)
	await crawl.finished
	Fx.sound(&"zap", 0.0, 1.4)
	var beams: Array[InkShape] = []
	for i in 5:
		var y := vent.position.y - 30 + i * 14
		beams.append(_laser(Vector2(vent.position.x - 70, y), Vector2(vent.position.x + 70, y + (12 if i % 2 else -12))))
		await _wait(0.06)
	_flash(Color("ff3b30", 0.55))
	_props(a, {"ink_color": Color("7a7470"), "jumpsuit_color": Color("9b948e"), "face": StickFigure.Face.DIZZY})
	_pop_text("fzzzt", vent.position + Vector2(0, -50), Color("ff3b30"), 34)
	await _wait(0.4)
	var ash := InkShape.new()
	ash.name = "Ash"
	ash.kind = InkShape.Kind.ELLIPSE
	ash.size = Vector2(46, 16)
	ash.fill_color = Color("6f6a66")
	ash.line_color = Color("4a4542")
	ash.position = Vector2(a.position.x, floor_y - 6)
	ash.scale = Vector2(0.2, 0.2)
	add_child(ash)
	var crumble := _tween().set_parallel()
	crumble.tween_property(a, "scale:y", 0.05, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	crumble.tween_property(ash, "scale", Vector2.ONE, 0.35)
	for beam in beams:
		crumble.tween_property(beam, "modulate:a", 0.0, 0.3).set_delay(0.2)
	await crumble.finished
	a.hide()
	Fx.sound(&"poof", -6.0, 0.7)
	await _wait(0.5)


## Pries the window bars, squeezes out... and it's the third floor.
func _r_window_drop() -> void:
	var a := actor(&"player")
	var window := get_node_or_null("Window") as Node2D
	if a == null or window == null:
		return
	await _walk(a, window.position.x + 50.0, 0.5)
	_props(a, {"pose": StickFigure.Pose.HOLD, "face": StickFigure.Face.WORRIED})
	Fx.sound(&"thud", -4.0, 1.6)
	_pop_text("CREAK", window.position + Vector2(0, -80), Ink.INK, 30)
	await _wait(0.35)
	var bars := window.get_node_or_null("Bars") as CanvasItem
	if bars:
		bars.hide()
	Fx.sound(&"boing", -6.0, 1.2)
	var climb := _tween()
	climb.tween_property(a, "position", window.position + Vector2(0, 50), 0.3).set_trans(Tween.TRANS_QUAD)
	climb.tween_callback(func() -> void: _props(a, {"pose": StickFigure.Pose.PANIC, "face": StickFigure.Face.SHOCKED}))
	await climb.finished
	_pop_text("...third floor?", window.position + Vector2(40, -70), Ink.RED, 28)
	await _wait(0.5)
	Fx.sound(&"whoosh")
	var fall := _tween().set_parallel()
	fall.tween_property(a, "position:y", SIZE.y + 220.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(a, "rotation", PI * 0.8, 0.45)
	await fall.finished
	await _wait(0.25)
	Fx.sound(&"thud")
	Fx.sound(&"crash", -8.0)
	_shake()
	_pop_text("OOF", Vector2(window.position.x, SIZE.y - 50), Ink.RED, 56)
	await _wait(0.6)


## Pries the cell door open and walks out through it.
func _r_pry_door() -> void:
	var a := actor(&"player")
	var door := get_node_or_null("Door") as Node2D
	if a == null or door == null:
		return
	await _walk(a, door.position.x - 90.0, 0.5)
	_props(a, {"pose": StickFigure.Pose.HOLD, "face": StickFigure.Face.WORRIED})
	for i in 2:
		Fx.sound(&"thud", -6.0, 1.3 + i * 0.2)
		_tween().tween_property(a, "lean", 12.0 if i % 2 == 0 else -6.0, 0.15)
		await _wait(0.25)
	Fx.sound(&"thud", 0.0, 0.9)
	_pop_text("CLUNK", door.position + Vector2(0, -150), Ink.INK, 36)
	_props(a, {"lean": 0.0, "face": StickFigure.Face.HAPPY})
	var panel := door.get_node_or_null("Panel") as Node2D
	if panel:
		var swing := _tween()
		swing.tween_property(panel, "scale:x", 0.18, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await swing.finished
	await _walk(a, SIZE.x + 80.0, 0.8)
