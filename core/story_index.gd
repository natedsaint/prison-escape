class_name StoryIndex
extends RefCounted
## Walks the story from the start beat and records what it finds: every beat,
## every fail and ending (in story order), and every flag with its likely type.
## Feeds the collection screen, the "found X / Y" counters, the debug panel and
## the graph export.
## Also works out which chapter each beat and result belongs to.
## Doesn't reference autoloads, so editor tools can use it too: callers pass in
## Progress.fails_seen / Progress.endings_seen when counting.

const DEFAULT_START := "res://content/ch1/beats/01_cell.tres"
const CHAPTERS_SETTING := "game/story/chapters"

static var _read_regex := RegEx.create_from_string(
		"\\b(has|count|flag|seen)\\(\\s*['\"]([^'\"]+)['\"]\\s*\\)")


class Entry:
	var id: String
	var kind: Outcome.Kind
	var title: String
	var text: String
	var beat_title: String   ## Where it happens; used as the hint for unfound ones.
	var choice_label: String
	var beat_path: String
	var chapter: Chapter     ## null if the story has no chapter covering it.
	## For an ending that continues into another chapter: that chapter's start beat.
	var next_beat := ""


var start_path := ""
var entries: Array[Entry] = []
## Beat paths in the order they were reached from the start.
var beat_paths: Array[String] = []
var beats: Dictionary = {}       # path -> Beat
## Every flag the story writes or reads -> TYPE_BOOL, TYPE_INT or TYPE_STRING.
var flag_types: Dictionary = {}
## Chapters whose start beat is part of this index, in order.
var chapters: Array[Chapter] = []
var _beat_chapter: Dictionary = {}  # path -> Chapter


## Every chapter listed in Project Settings > game/story/chapters, in order.
static func all_chapters() -> Array[Chapter]:
	var out: Array[Chapter] = []
	for path: String in ProjectSettings.get_setting(CHAPTERS_SETTING, PackedStringArray()):
		var chapter := load(path) as Chapter if ResourceLoader.exists(path) else null
		if chapter:
			out.append(chapter)
	return out


## Where a new game starts: the first chapter's start beat.
static func start_beat_path() -> String:
	var list := all_chapters()
	return normalize_path(list[0].start_beat) if not list.is_empty() else DEFAULT_START


static func normalize_path(path: String) -> String:
	if path.begins_with("uid://"):
		var id := ResourceUID.text_to_id(path)
		if ResourceUID.has_id(id):
			return ResourceUID.get_id_path(id)
	return path


## Helper calls in a condition string, e.g. "has('a') and seen('b')" ->
## [{"fn": "has", "name": "a"}, {"fn": "seen", "name": "b"}].
static func reads_in(condition: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in _read_regex.search_all(condition):
		out.append({"fn": m.get_string(1), "name": m.get_string(2)})
	return out


static func build(from_path := "") -> StoryIndex:
	var index := StoryIndex.new()
	index.start_path = normalize_path(from_path if not from_path.is_empty() else start_beat_path())
	var queue: Array[String] = [index.start_path]
	while not queue.is_empty():
		var path: String = queue.pop_front()
		if index.beats.has(path) or not ResourceLoader.exists(path):
			continue
		var beat := load(path) as Beat
		if beat == null:
			continue
		index.beats[path] = beat
		index.beat_paths.append(path)
		index._scan_beat(beat, queue)
	index._assign_chapters()
	return index


func chapter_of(path: String) -> Chapter:
	return _beat_chapter.get(normalize_path(path))


## Fills each beat's chapter: everything reachable from a chapter's start beat
## without passing through an ending belongs to that chapter.
func _assign_chapters() -> void:
	for chapter in all_chapters():
		var start := normalize_path(chapter.start_beat)
		if not beats.has(start):
			continue
		chapters.append(chapter)
		var queue: Array[String] = [start]
		while not queue.is_empty():
			var path: String = queue.pop_front()
			if _beat_chapter.has(path) or not beats.has(path):
				continue
			_beat_chapter[path] = chapter
			for choice in (beats[path] as Beat).choices:
				for outcome in (choice.outcomes if choice else []):
					if outcome and outcome.kind == Outcome.Kind.NEXT:
						queue.append(normalize_path(outcome.next_beat))
	for entry in entries:
		entry.chapter = _beat_chapter.get(entry.beat_path)


## Entries of one kind in one chapter (null chapter = entries with none).
func of_chapter(chapter: Chapter, kind: Outcome.Kind) -> Array[Entry]:
	var out: Array[Entry] = []
	for entry in of_kind(kind):
		if entry.chapter == chapter:
			out.append(entry)
	return out


func of_kind(kind: Outcome.Kind) -> Array[Entry]:
	var out: Array[Entry] = []
	for entry in entries:
		if entry.kind == kind:
			out.append(entry)
	return out


## How many entries of this kind are in `seen` (an id -> true dictionary).
func found_count(kind: Outcome.Kind, seen: Dictionary) -> int:
	var n := 0
	for entry in entries:
		if entry.kind == kind and seen.has(entry.id):
			n += 1
	return n


func _scan_beat(beat: Beat, queue: Array[String]) -> void:
	for condition: String in beat.text_if:
		_scan_condition(condition)
	for choice in beat.choices:
		if choice == null:
			continue
		_scan_condition(choice.condition)
		for outcome in choice.outcomes:
			if outcome == null:
				continue
			_scan_condition(outcome.condition)
			for key in outcome.effects:
				_note_flag(String(key), _type_of_effect(outcome.effects[key]), true)
			# NEXT links, and endings that continue into the next chapter.
			if not outcome.next_beat.is_empty() and outcome.kind != Outcome.Kind.FAIL:
				queue.append(normalize_path(outcome.next_beat))
			if outcome.kind != Outcome.Kind.NEXT:
				_add_entry(beat, choice, outcome)


func _add_entry(beat: Beat, choice: Choice, outcome: Outcome) -> void:
	var id := String(outcome.result_id)
	if id.is_empty():
		return
	for existing in entries:
		if existing.id == id:
			return
	var entry := Entry.new()
	entry.id = id
	entry.kind = outcome.kind
	entry.title = outcome.result_title if not outcome.result_title.is_empty() else id
	entry.text = outcome.text
	entry.beat_title = beat.title if not beat.title.is_empty() else beat.get_id()
	entry.choice_label = choice.label
	entry.beat_path = normalize_path(beat.resource_path)
	if outcome.kind == Outcome.Kind.ENDING:
		entry.next_beat = normalize_path(outcome.next_beat)
	entries.append(entry)


func _scan_condition(condition: String) -> void:
	for read in reads_in(condition):
		match read.fn:
			"has":
				_note_flag(read.name, TYPE_BOOL)
			"count":
				_note_flag(read.name, TYPE_INT)
			"flag":
				_note_flag(read.name, TYPE_STRING)


## Effects decide a flag's type over reads: a flag set to "+1" is an int even
## if a condition only checks has() on it.
func _note_flag(name: String, type: int, from_effect := false) -> void:
	if not flag_types.has(name) or from_effect:
		flag_types[name] = type


func _type_of_effect(value: Variant) -> int:
	if value is String and (value.begins_with("+") or value.begins_with("-")) \
			and value.substr(1).is_valid_int():
		return TYPE_INT
	if value is bool or value is int:
		return typeof(value)
	return TYPE_STRING
