class_name Fx
extends RefCounted
## Shared pacing and "juice" settings: text speed, transition and pop timings,
## and a sound helper that works from any script (including tools, where the
## Sfx autoload doesn't exist).
##
## Set Fx.instant = true to skip every animation, transition and text reveal.
## Tests do this; it's also on automatically when running headless.

static var instant := DisplayServer.get_name() == "headless"

## Typewriter speed for beat text, in characters per second.
const TEXT_CPS := 60.0
## Iris wipe between beats, each half (cover, then reveal).
const TRANSITION_TIME := 0.22
## Delay between choice buttons popping in.
const CHOICE_STAGGER := 0.07
## How long the "Chapter N" title card stays up before fading (click skips).
const CHAPTER_CARD_TIME := 1.6
## Pause after a fail/ending animation before the result card drops in.
const RESULT_DELAY := 0.25


## Plays a sound through the Sfx autoload if it's running.
static func sound(sound_name: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var sfx := tree.root.get_node_or_null("Sfx")
	if sfx:
		sfx.play(sound_name, volume_db, pitch)


## Shakes a CanvasItem's position around where it is now.
static func shake(item: CanvasItem, strength := 10.0, duration := 0.3) -> void:
	if instant or item == null or not item.is_inside_tree():
		return
	var origin: Vector2 = item.position
	var tween := item.create_tween()
	var steps := int(duration / 0.03)
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * falloff
		tween.tween_property(item, "position", origin + offset, 0.03)
	tween.tween_property(item, "position", origin, 0.03)
