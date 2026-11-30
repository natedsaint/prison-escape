extends Node
## Progress saved across runs: which fails and endings the player has found.
## Conditions can check it with seen('some_id') to unlock new options.

signal result_recorded(id: String, is_new: bool)

const SAVE_PATH := "user://progress.json"

## Set false (e.g. in tests) to keep progress in memory only.
var persist := true

var fails_seen: Dictionary = {}    # id -> true
var endings_seen: Dictionary = {}  # id -> true
## Where the player has entered each later chapter, so it can be replayed from
## the chapter menu with the flags they carried in:
## chapter id -> { ending id they came from -> flags at that moment }
var chapter_starts: Dictionary = {}


func _ready() -> void:
	load_progress()


func has_seen(id: String) -> bool:
	return fails_seen.has(id) or endings_seen.has(id)


## Returns true if this is the first time the fail was found.
func record_fail(id: String) -> bool:
	return _record(fails_seen, id)


## Returns true if this is the first time the ending was reached.
func record_ending(id: String) -> bool:
	return _record(endings_seen, id)


## Remembers the flags the player carried into a chapter from an ending.
func record_chapter_start(chapter_id: String, from_ending: String, flags: Dictionary) -> void:
	if not chapter_starts.has(chapter_id):
		chapter_starts[chapter_id] = {}
	chapter_starts[chapter_id][from_ending] = flags.duplicate(true)
	save_progress()


func clear() -> void:
	fails_seen.clear()
	endings_seen.clear()
	chapter_starts.clear()
	save_progress()


func save_progress() -> void:
	if not persist:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not save progress: %s" % error_string(FileAccess.get_open_error()))
		return
	var data := {"version": 2, "fails": fails_seen.keys(), "endings": endings_seen.keys(),
			"chapter_starts": chapter_starts}
	file.store_string(JSON.stringify(data, "\t"))


func load_progress() -> void:
	if not persist or not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary):
		push_warning("Progress file is unreadable; starting fresh.")
		return
	for id in data.get("fails", []):
		fails_seen[String(id)] = true
	for id in data.get("endings", []):
		endings_seen[String(id)] = true
	var starts: Variant = data.get("chapter_starts", {})
	if starts is Dictionary:
		for chapter_id: String in starts:
			chapter_starts[chapter_id] = {}
			for from_id: String in starts[chapter_id]:
				chapter_starts[chapter_id][from_id] = _from_json(starts[chapter_id][from_id])


func _record(into: Dictionary, id: String) -> bool:
	var is_new := not into.has(id)
	into[id] = true
	if is_new:
		save_progress()
	result_recorded.emit(id, is_new)
	return is_new


## JSON turns every number into a float; flags that were whole numbers
## (counters) come back as ints so count() and the debug panel treat them right.
static func _from_json(flags: Variant) -> Dictionary:
	var out := {}
	if flags is Dictionary:
		for key: String in flags:
			var v: Variant = flags[key]
			out[key] = int(v) if v is float and v == floorf(v) else v
	return out
