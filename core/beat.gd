class_name Beat
extends Resource
## One decision moment: optional art scene, an intro animation, then choices.

@export var id: StringName
@export var title := ""
## Narration shown under the art (typed out as the beat opens).
@export_multiline var text := ""
## Alternate narration chosen by flags, e.g. {"flag('ch1') == 'cover'": "..."}.
## The first condition that passes replaces `text`. Handy for showing what an
## earlier chapter changed.
@export var text_if: Dictionary = {}
@export var placeholder_color := Color(0.16, 0.17, 0.22)

## Art for this beat, usually with a BeatStage root (see core/art/beat_stage.gd).
## Optional: without it the stage shows the title on placeholder_color.
@export var scene: PackedScene
## Played on enter (AnimationPlayer first, then BeatStage reactions); choices
## appear when it and the text reveal finish. Must not loop.
@export var intro_anim: StringName = &"intro"

## Shown in order. Each choice's condition decides whether it's visible.
@export var choices: Array[Choice] = []

## Retrying after a fail returns to the most recent checkpoint beat, with flags
## restored to what they were when the player entered it.
@export var is_checkpoint := true


## The narration to show for these flags (`helpers` is GameState or similar).
func text_for(helpers: Object) -> String:
	for condition: String in text_if:
		if FlagLogic.evaluate(condition, helpers):
			return text_if[condition]
	return text


func get_id() -> String:
	return String(id) if id != &"" else resource_path.get_file().get_basename()
