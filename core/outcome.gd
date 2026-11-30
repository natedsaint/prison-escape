class_name Outcome
extends Resource
## What happens when a choice is picked: effects, an animation, then the next
## beat, a fail, or an ending.

enum Kind { NEXT, FAIL, ENDING }

## Used only when this outcome is one of several on a choice. Empty = always.
@export var condition := ""
## Narration, typed out while `anim` plays. For NEXT outcomes the player then
## clicks Continue; for fails and endings it's also on the result card.
@export_multiline var text := ""
## Animation on the beat scene's AnimationPlayer, or a BeatStage reaction
## name (e.g. "zoomies"). Must not loop.
@export var anim: StringName
## e.g. {"spoon": true, "alarm": "+1"}. See GameState.apply_effects.
@export var effects: Dictionary = {}

@export var kind: Kind = Kind.NEXT
## Path to the next Beat .tres. For NEXT, where the story goes. For an ENDING,
## optional: the next chapter's start beat, offered as "Continue". A path rather than a Beat reference so
## beats can loop back to each other without cyclic resource loading.
@export_file("*.tres") var next_beat := ""

@export_group("Fail / Ending")
## Unique id, recorded in Progress and checkable with seen('id').
@export var result_id: StringName
@export var result_title := ""
## Optional full-screen looping animation shown behind the result card, like a
## chapter-ending sequence. Its root should be an EndingScene (1280x720).
@export var ending_scene: PackedScene
## Optional music (Sfx.play_music name) that loops while the card is up.
@export var music: StringName


func load_next_beat() -> Beat:
	if next_beat.is_empty():
		return null
	return load(next_beat) as Beat
