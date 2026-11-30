class_name StoryExplorer
extends RefCounted
## Simulates every possible run of the story, using the same rules as the game
## (FlagLogic), to find problems that only show up when choices interact:
## - fails/endings no sequence of choices can reach
## - beats that can end up with no visible choices (a soft-lock)
## - choices where, for some flags, no outcome's condition passes
## It also records the shortest route to every result, and which run it can
## first happen on: run 1 = a fresh save, run 2 = needs a result found on an
## earlier run (via seen()), and so on.
##
## Runs are explored breadth-first, one "run number" at a time: each pass
## treats every result found by earlier passes as seen.
##
## It also finds doomed spots: choices that lead somewhere from which every
## path fails, even for a player who has unlocked everything. Those are often
## intentional (forgetting the fish dooms the ritual), so they're reported for
## the author to review, not treated as errors.

## Safety cap so a story with an unbounded counter can't explore forever.
const MAX_STATES := 50000


## Stand-in for GameState inside the simulation: same helper names.
class Sim:
	var flags: Dictionary = {}
	var seen_ids: Dictionary = {}

	func has(key: String) -> bool:
		return FlagLogic.truthy(flags.get(key))

	func count(key: String) -> int:
		return FlagLogic.count_of(flags, key)

	func flag(key: String) -> Variant:
		return flags.get(key)

	func seen(id: String) -> bool:
		return seen_ids.has(id)


## result id -> shortest list of choice labels from the start beat.
var routes: Dictionary = {}
## result id -> the first run number on which it can happen.
var first_run: Dictionary = {}
var unreachable: PackedStringArray = []
var dead_ends: PackedStringArray = []
var stuck_choices: PackedStringArray = []
var states_explored := 0
var hit_limit := false
## Choices that doom the run: [{"beat", "choice", "flags", "route"}], one per
## beat + choice, shortest example first.
var doomed: Array[Dictionary] = []

## State graph of the latest pass: key -> {"beat", "flags", "route", "edges": [[key, label]], "ends"}.
var _graph: Dictionary = {}


func explore(index: StoryIndex) -> StoryExplorer:
	var seen := {}
	var run := 0
	while true:
		run += 1
		var found := _explore_run(index, seen)
		var new_any := false
		for id: String in found:
			if not routes.has(id):
				routes[id] = found[id]
				first_run[id] = run
				new_any = true
			seen[id] = true
		if not new_any or hit_limit:
			break
	for entry in index.entries:
		if not routes.has(entry.id):
			unreachable.append(entry.id)
	if not hit_limit:
		_find_doomed()
	return self


## A state is safe if some path from it reaches an ending. A choice from a safe
## state into an unsafe one is where the player gets doomed.
func _find_doomed() -> void:
	var safe := {}
	for key: String in _graph:
		if _graph[key].ends:
			safe[key] = true
	var changed := true
	while changed:
		changed = false
		for key: String in _graph:
			if safe.has(key):
				continue
			for edge in _graph[key].edges:
				if safe.has(edge[0]):
					safe[key] = true
					changed = true
					break
	var noted := {}
	for key: String in _graph:
		if not safe.has(key):
			continue
		var node: Dictionary = _graph[key]
		for edge in node.edges:
			if safe.has(edge[0]) or not _graph.has(edge[0]):
				continue
			var id := "%s|%s" % [node.beat, edge[1]]
			if noted.has(id) and (noted[id].route as PackedStringArray).size() <= node.route.size():
				continue
			noted[id] = {"beat": node.beat, "choice": edge[1], "flags": node.flags, "route": node.route}
	for id: String in noted:
		doomed.append(noted[id])
	doomed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.route.size() < b.route.size() if a.route.size() != b.route.size() else String(a.choice) < String(b.choice))


## One line per result: id, run number and the route to it.
func route_report(index: StoryIndex) -> String:
	var lines: PackedStringArray = []
	for entry in index.entries:
		var kind := "ENDING" if entry.kind == Outcome.Kind.ENDING else "fail"
		if not routes.has(entry.id):
			lines.append("%-7s %-22s UNREACHABLE" % [kind, entry.id])
			continue
		var route: PackedStringArray = routes[entry.id]
		lines.append("%-7s %-22s run %d: %s" % [kind, entry.id, first_run[entry.id], " > ".join(route)])
	lines.append("")
	lines.append(doomed_report())
	return "\n".join(lines)


## Every choice that dooms the run, with the flags that make it so and one way
## to get there. Assumes the player has unlocked everything.
func doomed_report() -> String:
	if doomed.is_empty():
		return "Doomed spots: none. Every reachable situation can still reach an ending."
	var lines: PackedStringArray = ["Doomed spots (%d): after these choices every path fails, even with everything unlocked."
			% doomed.size()]
	for d in doomed:
		lines.append("  [%s] \"%s\" when %s" % [d.beat, d.choice, _describe(d.flags)])
		lines.append("      e.g. %s" % (" > ".join(d.route) if not d.route.is_empty() else "(at the start)"))
	return "\n".join(lines)


static func _describe(flags: Dictionary) -> String:
	if flags.is_empty():
		return "no flags are set"
	var keys := flags.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for key in keys:
		parts.append("%s=%s" % [key, flags[key]])
	return ", ".join(parts)


func _explore_run(index: StoryIndex, seen: Dictionary) -> Dictionary:
	var found := {}
	var sim := Sim.new()
	sim.seen_ids = seen
	var visited := {}
	_graph = {}
	var queue: Array[Dictionary] = [{"path": index.start_path, "flags": {}, "route": PackedStringArray()}]
	while not queue.is_empty():
		if states_explored >= MAX_STATES:
			hit_limit = true
			break
		var state: Dictionary = queue.pop_front()
		var beat: Beat = index.beats.get(state.path)
		if beat == null:
			continue
		states_explored += 1
		var node := {"beat": beat.get_id(), "flags": state.flags, "route": state.route, "edges": [], "ends": false}
		_graph[state.path + "|" + _flags_key(state.flags)] = node
		sim.flags = state.flags
		var choices := FlagLogic.visible_choices(beat, sim)
		if choices.is_empty():
			_note(dead_ends, "[%s] has no visible choices when flags are %s" % [beat.get_id(), state.flags])
			continue
		for choice in choices:
			var outcome := FlagLogic.pick_outcome(choice, sim)
			if outcome == null:
				_note(stuck_choices, "[%s > \"%s\"] no outcome passes when flags are %s"
						% [beat.get_id(), choice.label, state.flags])
				continue
			var flags: Dictionary = state.flags.duplicate()
			for key in outcome.effects:
				flags[String(key)] = FlagLogic.effect_value(flags, String(key), outcome.effects[key])
			var route: PackedStringArray = state.route.duplicate()
			route.append(choice.label)
			if outcome.kind != Outcome.Kind.NEXT and not found.has(String(outcome.result_id)):
				found[String(outcome.result_id)] = route
			if outcome.kind == Outcome.Kind.ENDING:
				node.ends = true
			# NEXT moves on; an ENDING with next_beat continues into the next chapter.
			if outcome.kind != Outcome.Kind.FAIL and not outcome.next_beat.is_empty():
				var next := StoryIndex.normalize_path(outcome.next_beat)
				var key := next + "|" + _flags_key(flags)
				if outcome.kind == Outcome.Kind.NEXT:
					node.edges.append([key, choice.label])
				if not visited.has(key):
					visited[key] = true
					var onward := route.duplicate()
					if outcome.kind == Outcome.Kind.ENDING:
						onward.append("(continue)")
					queue.append({"path": next, "flags": flags, "route": onward})
	return found


static func _flags_key(flags: Dictionary) -> String:
	var keys := flags.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for key in keys:
		parts.append("%s=%s" % [key, var_to_str(flags[key])])
	return ",".join(parts)


static func _note(into: PackedStringArray, message: String) -> void:
	# Keep the first example per beat/choice; one is enough to find the problem.
	var prefix := message.substr(0, message.find("]") + 1)
	for existing in into:
		if existing.begins_with(prefix):
			return
	into.append(message)
