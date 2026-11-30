class_name DebugPanel
extends PanelContainer
## In-game debug tools (F1, debug builds only):
## - see and edit every flag the story uses (checkbox / number / text)
## - jump straight to any beat
## - unlock or clear all fails and endings, to test seen() gates
## - restart the run

signal jump_requested(beat: Beat)
signal restart_requested
## Flags or progress changed from the panel; visible choices may need refreshing.
signal state_edited

@onready var _beat_label: Label = %BeatLabel
@onready var _beat_picker: OptionButton = %BeatPicker
@onready var _jump: Button = %JumpButton
@onready var _flag_list: VBoxContainer = %FlagList
@onready var _new_flag: LineEdit = %NewFlagName
@onready var _add_flag: Button = %AddFlagButton
@onready var _progress_label: Label = %ProgressLabel
@onready var _unlock_all: Button = %UnlockAllButton
@onready var _clear_progress: Button = %ClearProgressButton
@onready var _restart: Button = %RestartButton

var _index: StoryIndex
## True while the panel itself is writing a flag, so it doesn't rebuild the row
## being edited (which would steal focus from a SpinBox mid-typing).
var _editing := false


func _ready() -> void:
	_jump.pressed.connect(_on_jump)
	_add_flag.pressed.connect(_on_add_flag)
	_new_flag.text_submitted.connect(func(_t: String) -> void: _on_add_flag())
	_unlock_all.pressed.connect(_on_unlock_all)
	_clear_progress.pressed.connect(_on_clear_progress)
	_restart.pressed.connect(restart_requested.emit)
	GameState.flag_changed.connect(func(_k: String, _v: Variant) -> void:
		if not _editing:
			refresh())
	Progress.result_recorded.connect(func(_id: String, _new: bool) -> void: _refresh_progress())
	visibility_changed.connect(refresh)


func setup(index: StoryIndex) -> void:
	_index = index
	_beat_picker.clear()
	for path in index.beat_paths:
		var beat: Beat = index.beats[path]
		_beat_picker.add_item("%s  (%s)" % [beat.title, beat.get_id()])
		_beat_picker.set_item_metadata(_beat_picker.item_count - 1, path)
	refresh()


func refresh() -> void:
	if not visible or _index == null:
		return
	var beat := GameState.current_beat
	_beat_label.text = "Beat: %s" % (beat.get_id() if beat else "-")
	if beat:
		for i in _beat_picker.item_count:
			if _index.beats.get(_beat_picker.get_item_metadata(i)) == beat:
				_beat_picker.select(i)
	_rebuild_flags()
	_refresh_progress()


func _rebuild_flags() -> void:
	for child in _flag_list.get_children():
		_flag_list.remove_child(child)
		child.queue_free()
	var names := {}
	for name in _index.flag_types:
		names[name] = true
	for name in GameState.flags:
		names[String(name)] = true
	var sorted := names.keys()
	sorted.sort()
	for name: String in sorted:
		_flag_list.add_child(_make_flag_row(name))


func _make_flag_row(name: String) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = name
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	var is_set := GameState.flags.has(name)
	if not is_set:
		label.modulate.a = 0.55
		label.tooltip_text = "Not set this run"
	row.add_child(label)

	var type: int = typeof(GameState.flags[name]) if is_set else _index.flag_types.get(name, TYPE_BOOL)
	match type:
		TYPE_BOOL:
			var check := CheckBox.new()
			check.button_pressed = GameState.has(name)
			check.toggled.connect(func(on: bool) -> void: _set_flag(name, on))
			row.add_child(check)
		TYPE_INT, TYPE_FLOAT:
			var spin := SpinBox.new()
			spin.min_value = -99
			spin.max_value = 999
			spin.value = GameState.count(name)
			spin.value_changed.connect(func(v: float) -> void: _set_flag(name, int(v)))
			row.add_child(spin)
		_:
			var edit := LineEdit.new()
			edit.custom_minimum_size.x = 120
			edit.text = str(GameState.flag(name)) if is_set else ""
			edit.text_submitted.connect(func(t: String) -> void: _set_flag(name, t))
			row.add_child(edit)
	row.name = name.validate_node_name()
	return row


func _set_flag(name: String, value: Variant) -> void:
	_editing = true
	GameState.set_flag(name, value)
	_editing = false
	# Un-dim the name now that it's set, without rebuilding the row.
	var row := _flag_list.get_node_or_null(NodePath(name.validate_node_name()))
	if row:
		(row.get_child(0) as Label).modulate.a = 1.0
	state_edited.emit()


func _refresh_progress() -> void:
	if _index == null:
		return
	var seen := _index.found_count(Outcome.Kind.FAIL, Progress.fails_seen) \
			+ _index.found_count(Outcome.Kind.ENDING, Progress.endings_seen)
	_progress_label.text = "Found %d / %d fails and endings" % [seen, _index.entries.size()]


func _on_jump() -> void:
	var path: String = _beat_picker.get_item_metadata(_beat_picker.selected)
	jump_requested.emit(_index.beats[path])


func _on_add_flag() -> void:
	var name := _new_flag.text.strip_edges()
	if name.is_empty():
		return
	_new_flag.clear()
	GameState.set_flag(name, true)  # Not via _set_flag: we want the rebuild.
	state_edited.emit()


func _on_unlock_all() -> void:
	for entry in _index.entries:
		if entry.kind == Outcome.Kind.FAIL:
			Progress.record_fail(entry.id)
		else:
			Progress.record_ending(entry.id)
	state_edited.emit()


func _on_clear_progress() -> void:
	Progress.clear()
	_refresh_progress()
	state_edited.emit()
