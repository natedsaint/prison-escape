@tool
extends EditorScript
## Writes docs/story_graph.html (open in a browser), .md and .dot.
## Open this file in the Script editor and use File > Run (Ctrl/Cmd+Shift+X).


func _run() -> void:
	for path in StoryGraph.export_all(StoryIndex.build()):
		print("Wrote ", ProjectSettings.globalize_path(path))
