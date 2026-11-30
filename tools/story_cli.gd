extends SceneTree
## Story tools from the command line (no editor needed):
##   godot --headless --path . --script res://tools/story_cli.gd -- validate
##   godot --headless --path . --script res://tools/story_cli.gd -- graph
##   godot --headless --path . --script res://tools/story_cli.gd -- routes
## "routes" prints the shortest way to reach every fail and ending.
## With no command it runs validate and graph. Exits 1 if validation finds errors.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var do_all := args.is_empty()
	var code := 0
	if do_all or "validate" in args:
		var validator := StoryValidator.new()
		if not validator.validate(StoryIndex.start_beat_path()):
			code = 1
		print(validator.report())
	if do_all or "graph" in args:
		for path in StoryGraph.export_all(StoryIndex.build()):
			print("Wrote ", ProjectSettings.globalize_path(path))
	if "routes" in args:
		var index := StoryIndex.build()
		print(StoryExplorer.new().explore(index).route_report(index))
	quit(code)
