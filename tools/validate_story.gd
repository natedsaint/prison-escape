@tool
extends EditorScript
## Checks the story graph. Open this file in the Script editor and use
## File > Run (Ctrl/Cmd+Shift+X). Results print to the Output panel.

func _run() -> void:
	var validator := StoryValidator.new()
	validator.validate(StoryIndex.start_beat_path())
	print(validator.report())
