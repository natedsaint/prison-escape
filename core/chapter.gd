class_name Chapter
extends Resource
## One chapter of the story. Chapters are listed, in order, in
## Project Settings > game/story/chapters.
##
## A chapter flows into the next through an ENDING outcome that has next_beat
## set to the next chapter's start beat: the ending is recorded, then the
## player continues with every flag from the run so far. Later chapters read
## those flags (e.g. flag('ch1') == 'honest', has('broom')) in conditions.

@export var number := 1
@export var title := ""
@export_file("*.tres") var start_beat := ""


func get_id() -> String:
	return resource_path.get_base_dir().get_file() if resource_path != "" else "chapter%d" % number


func heading() -> String:
	return "Chapter %d: %s" % [number, title]
