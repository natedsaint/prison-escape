class_name StoryValidator
extends RefCounted
## Walks the story graph from a start beat and reports problems:
## dead ends, broken links, bad conditions, flags that are read but never set,
## seen() ids that don't exist, and beat files nothing links to. If the
## structure is sound it also runs StoryExplorer, which plays every possible
## run to find results nobody can reach and situations with no way forward.
## Used by tools/validate_story.gd (editor) and tools/smoke_test.gd (headless).

var errors: PackedStringArray = []
var warnings: PackedStringArray = []
var beats: Dictionary = {}       # path -> Beat
var result_ids: Dictionary = {}  # id -> "FAIL" / "ENDING"
## Set after validate() when the structure was sound enough to simulate.
var explorer: StoryExplorer

var _flags_set: Dictionary = {}
var _flags_read: Dictionary = {}  # flag -> first place it was read
var _seen_read: Dictionary = {}   # id -> first place it was read


func validate(start_path: String) -> bool:
	errors.clear()
	warnings.clear()
	beats.clear()
	result_ids.clear()
	_flags_set.clear()
	_flags_read.clear()
	_seen_read.clear()

	var queue: Array[String] = [StoryIndex.normalize_path(start_path)]
	while not queue.is_empty():
		var path: String = queue.pop_front()
		if beats.has(path):
			continue
		var beat: Beat = load(path) as Beat if ResourceLoader.exists(path) else null
		if beat == null:
			errors.append("Missing beat, or the file isn't a Beat: %s" % path)
			continue
		beats[path] = beat
		_check_beat(beat, queue)

	for flag in _flags_read:
		if not _flags_set.has(flag):
			warnings.append("Flag '%s' is read (%s) but no outcome sets it." % [flag, _flags_read[flag]])
	for id in _seen_read:
		if not result_ids.has(id):
			errors.append("seen('%s') (%s) doesn't match any fail or ending id." % [id, _seen_read[id]])
	_check_unreachable()
	explorer = null
	if errors.is_empty():
		_check_runs(start_path)
	return errors.is_empty()


func _check_runs(start_path: String) -> void:
	explorer = StoryExplorer.new().explore(StoryIndex.build(start_path))
	for id in explorer.unreachable:
		warnings.append("'%s' can't be reached by any sequence of choices, even across runs." % id)
	for message in explorer.dead_ends:
		errors.append("Soft-lock: " + message)
	for message in explorer.stuck_choices:
		errors.append("Click does nothing: " + message)
	if explorer.hit_limit:
		warnings.append("Run simulation stopped at %d states; a counter may grow forever." % StoryExplorer.MAX_STATES)


func report() -> String:
	var lines: PackedStringArray = ["Story check: %d beats, %d fails/endings, %d errors, %d warnings"
			% [beats.size(), result_ids.size(), errors.size(), warnings.size()]]
	if explorer:
		lines.append("  (simulated %d situations)" % explorer.states_explored)
	for e in errors:
		lines.append("  ERROR: " + e)
	for w in warnings:
		lines.append("  warning: " + w)
	return "\n".join(lines)


func _check_beat(beat: Beat, queue: Array[String]) -> void:
	var where := beat.get_id()
	_check_art(beat)
	for condition: String in beat.text_if:
		_check_condition(condition, where + " text_if")
	if beat.choices.is_empty():
		errors.append("[%s] has no choices (dead end)." % where)
	for choice in beat.choices:
		if choice == null:
			errors.append("[%s] has an empty choice slot." % where)
			continue
		var cw := "%s > \"%s\"" % [where, choice.label]
		_check_condition(choice.condition, cw)
		if choice.outcomes.is_empty():
			errors.append("[%s] has no outcomes." % cw)
			continue
		var last := choice.outcomes[-1]
		if last != null and not last.condition.strip_edges().is_empty():
			warnings.append("[%s] last outcome has a condition; if none pass, clicking does nothing." % cw)
		for outcome in choice.outcomes:
			if outcome == null:
				errors.append("[%s] has an empty outcome slot." % cw)
				continue
			_check_condition(outcome.condition, cw)
			for key in outcome.effects:
				_flags_set[String(key)] = true
			match outcome.kind:
				Outcome.Kind.NEXT:
					var next := StoryIndex.normalize_path(outcome.next_beat)
					if next.is_empty():
						errors.append("[%s] NEXT outcome has no next_beat." % cw)
					elif not ResourceLoader.exists(next):
						errors.append("[%s] next_beat doesn't exist: %s" % [cw, outcome.next_beat])
					else:
						queue.append(next)
				_:
					if outcome.kind == Outcome.Kind.ENDING and not outcome.next_beat.is_empty():
						var onward := StoryIndex.normalize_path(outcome.next_beat)
						if not ResourceLoader.exists(onward):
							errors.append("[%s] ending's next_beat (next chapter) doesn't exist: %s" % [cw, outcome.next_beat])
						else:
							queue.append(onward)
					elif outcome.kind == Outcome.Kind.FAIL and not outcome.next_beat.is_empty():
						warnings.append("[%s] FAIL outcome has a next_beat; it's ignored." % cw)
					var kind_name: String = Outcome.Kind.keys()[outcome.kind]
					if outcome.result_id == &"":
						errors.append("[%s] %s outcome has no result_id." % [cw, kind_name])
					else:
						result_ids[String(outcome.result_id)] = kind_name
						if outcome.result_title.is_empty():
							warnings.append("[%s] %s '%s' has no result_title; the collection will show its id."
									% [cw, kind_name, outcome.result_id])


## Art checks: every outcome animation exists (on the AnimationPlayer or as a
## BeatStage reaction), and "show_if" conditions on scene nodes parse. Flags
## those conditions read count as reads for the "never set" warning.
func _check_art(beat: Beat) -> void:
	var where := beat.get_id()
	var stage: Node = beat.scene.instantiate() if beat.scene else null
	var anims: Array = []
	if beat.intro_anim != &"intro":
		anims.append([beat.intro_anim, "intro_anim"])
	for choice in beat.choices:
		if choice == null:
			continue
		for outcome in choice.outcomes:
			if outcome != null and outcome.anim != &"":
				anims.append([outcome.anim, "\"%s\"" % choice.label])
	for pair in anims:
		if stage == null:
			warnings.append("[%s] %s uses animation '%s' but the beat has no scene." % [where, pair[1], pair[0]])
		elif not _scene_has_anim(stage, pair[0]):
			warnings.append("[%s] %s uses animation '%s', which isn't on the scene's AnimationPlayer or a BeatStage reaction."
					% [where, pair[1], pair[0]])
	if stage:
		for node in BeatStage.conditional_nodes(stage):
			_check_condition(String(node.get_meta("show_if")), "%s scene: %s" % [where, stage.get_path_to(node)])
		stage.free()


static func _scene_has_anim(stage: Node, anim: StringName) -> bool:
	if stage.has_method("has_anim"):
		return stage.has_anim(anim)
	var player := stage.get_node_or_null("AnimationPlayer") as AnimationPlayer
	return player != null and player.has_animation(anim)


func _check_condition(condition: String, where: String) -> void:
	if condition.strip_edges().is_empty():
		return
	var expr := Expression.new()
	if expr.parse(condition) != OK:
		errors.append("[%s] condition doesn't parse: %s (%s)" % [where, condition, expr.get_error_text()])
		return
	for read in StoryIndex.reads_in(condition):
		var into := _seen_read if read.fn == "seen" else _flags_read
		if not into.has(read.name):
			into[read.name] = where


func _check_unreachable() -> void:
	var dirs := {}
	for path: String in beats:
		dirs[path.get_base_dir()] = true
	for dir: String in dirs:
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".tres"):
				continue
			var path := dir.path_join(file)
			if not beats.has(path) and load(path) is Beat:
				warnings.append("Beat %s is never reached from the start beat." % path)
