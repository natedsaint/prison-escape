extends Node
## Per-run state: flags set by outcome effects and read by condition strings.
##
## Conditions are evaluated with Godot's Expression class, using this node as the
## base instance, so they can call the helper functions below. Examples:
##   has('spoon')
##   has('banana') and count('alarm') < 2
##   not seen('fail_sneak')

signal flag_changed(key: String, value: Variant)

## The run in progress is autosaved here on every beat, so Continue on the
## title screen can resume it (also after quitting the game).
const RUN_PATH := "user://run.json"

## Set false (e.g. in tests) to keep the run save in memory only.
var persist := true
var _memory_save: Dictionary = {}

var flags: Dictionary = {}
var current_beat: Beat

## Where the current chapter began, and the flags carried into it. "Start
## over" on a fail returns here rather than to chapter 1.
var chapter_start_path := ""
var chapter_start_flags: Dictionary = {}
## Set by the chapter menu before the game scene loads ({"path", "flags"});
## the Director starts there instead of at chapter 1.
var pending_start: Dictionary = {}

## Every checkpoint beat entered this chapter, oldest first:
## {"beat": Beat, "flags": flags on entering it, "picked": label chosen there ("" if none yet)}.
## Retry returns to the last one; "Go back" can return to any of them.
var history: Array[Dictionary] = []


func reset() -> void:
	flags.clear()
	current_beat = null
	history.clear()
	chapter_start_path = ""
	chapter_start_flags.clear()


## Starts a chapter with flags carried in from earlier chapters.
func begin_chapter(path: String, carried: Dictionary) -> void:
	flags = carried.duplicate(true)
	chapter_start_path = path
	chapter_start_flags = carried.duplicate(true)
	history.clear()


# --- Condition helpers (callable from condition strings) --------------------

## True if the flag is set to a truthy value.
func has(key: String) -> bool:
	return FlagLogic.truthy(flags.get(key))


## Integer value of a counter flag (0 if unset).
func count(key: String) -> int:
	return FlagLogic.count_of(flags, key)


## Raw flag value (null if unset). Use for string flags: flag('mood') == 'angry'
func flag(key: String) -> Variant:
	return flags.get(key)


## True if this fail/ending id has been reached on any run. Persists across runs.
func seen(result_id: String) -> bool:
	return Progress.has_seen(result_id)


# --- Mutation ----------------------------------------------------------------

func set_flag(key: String, value: Variant) -> void:
	flags[key] = value
	flag_changed.emit(key, value)


## Applies outcome effects, e.g. {"spoon": true, "alarm": "+1", "mood": "angry"}.
## A string like "+N" or "-N" adds to a counter; any other value is assigned.
func apply_effects(effects: Dictionary) -> void:
	for key in effects:
		var k := String(key)
		set_flag(k, FlagLogic.effect_value(flags, k, effects[key]))


func evaluate(condition: String) -> bool:
	return FlagLogic.evaluate(condition, self)


## First outcome of the choice whose condition passes (null if none do).
func pick_outcome(choice: Choice) -> Outcome:
	return FlagLogic.pick_outcome(choice, self)


# --- Checkpoints and history -------------------------------------------------

## Called on entering a checkpoint beat: remembers it with the current flags.
func save_checkpoint(beat: Beat) -> void:
	history.append({"beat": beat, "flags": flags.duplicate(true), "picked": ""})


## Remembers which choice was picked at the most recent checkpoint.
func note_pick(label: String) -> void:
	if not history.is_empty():
		history[-1].picked = label


## Restores flags to the last checkpoint and returns its beat (null if none).
func restore_checkpoint() -> Beat:
	return rewind_to(history.size() - 1)


## Goes back to history[index]: restores the flags it had and forgets it and
## everything after (entering the beat again records it afresh). Returns the
## beat, or null if the index is out of range.
func rewind_to(index: int) -> Beat:
	if index < 0 or index >= history.size():
		return null
	var entry: Dictionary = history[index]
	flags = (entry.flags as Dictionary).duplicate(true)
	history.resize(index)
	return entry.beat


# --- Run save (Continue) --------------------------------------------------------

## Writes the chapter start and history, so the run can be resumed later.
func save_run() -> void:
	if history.is_empty():
		return
	var steps := []
	for entry in history:
		steps.append({"beat": (entry.beat as Beat).resource_path, "flags": entry.flags, "picked": entry.picked})
	var data := {"version": 1, "chapter_start": chapter_start_path,
			"chapter_flags": chapter_start_flags, "history": steps}
	if not persist:
		_memory_save = data.duplicate(true)
		return
	var file := FileAccess.open(RUN_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


func has_saved_run() -> bool:
	return not _read_run().is_empty()


## Where the saved run is: {"beat": Beat, "chapter_start": path}, or {} if none.
func saved_run_info() -> Dictionary:
	var data := _read_run()
	if data.is_empty():
		return {}
	return {"beat": load(data.history[-1].beat), "chapter_start": data.chapter_start}


## Restores the saved run's chapter start and history. Returns the beat to
## resume at (with its flags restored), or null if there's no usable save.
func load_run() -> Beat:
	var data := _read_run()
	if data.is_empty():
		return null
	reset()
	chapter_start_path = data.chapter_start
	chapter_start_flags = Progress._from_json(data.chapter_flags)
	for step: Dictionary in data.history:
		history.append({"beat": load(step.beat), "flags": Progress._from_json(step.flags),
				"picked": String(step.get("picked", ""))})
	return restore_checkpoint()


func clear_run() -> void:
	_memory_save = {}
	if persist and FileAccess.file_exists(RUN_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUN_PATH))


## The saved run as a dictionary, or {} if missing or unusable (e.g. a beat
## file it points to was renamed since).
func _read_run() -> Dictionary:
	var data: Variant = _memory_save
	if persist:
		if not FileAccess.file_exists(RUN_PATH):
			return {}
		data = JSON.parse_string(FileAccess.get_file_as_string(RUN_PATH))
	if not (data is Dictionary) or not (data.get("history") is Array) or data.history.is_empty():
		return {}
	for step: Variant in data.history:
		if not (step is Dictionary) or not ResourceLoader.exists(String(step.get("beat", ""))):
			return {}
	return data
