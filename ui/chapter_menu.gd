class_name ChapterMenu
extends Control
## Chapter select. Chapter 1 always starts fresh. Each later chapter lists one
## entry per ending the player has continued from, so they can replay it with
## the flags that ending carried in (Progress.chapter_starts). Chapters nobody
## has reached yet show as locked.

signal start_requested(path: String, flags: Dictionary)
signal closed

@onready var _list: VBoxContainer = %List
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_close.pressed.connect(close)


func open(index: StoryIndex = null) -> void:
	if index == null:
		index = StoryIndex.build()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var titles := {}
	for entry in index.entries:
		titles[entry.id] = entry.title
	var chapters := StoryIndex.all_chapters()
	for i in chapters.size():
		var chapter := chapters[i]
		var heading := Label.new()
		heading.name = "Heading_" + chapter.get_id()
		heading.text = chapter.heading()
		heading.add_theme_font_size_override("font_size", 28)
		heading.add_theme_color_override("font_color", Ink.RED)
		_list.add_child(heading)
		var path := StoryIndex.normalize_path(chapter.start_beat)
		if i == 0:
			_add_button("Play from the start", path, {})
			continue
		var starts: Dictionary = Progress.chapter_starts.get(chapter.get_id(), {})
		if starts.is_empty():
			var locked := Label.new()
			locked.name = "Locked_" + chapter.get_id()
			locked.theme_type_variation = &"Faint"
			locked.text = "Locked. Reach an ending in %s and continue." % chapters[i - 1].heading().get_slice(":", 0)
			_list.add_child(locked)
			continue
		for from_id: String in starts:
			_add_button("After \"%s\"" % titles.get(from_id, from_id), path, starts[from_id])
	show()
	var buttons := _list.get_children().filter(func(n: Node) -> bool: return n is Button)
	var target: Control = buttons[0] if not buttons.is_empty() else _close
	# Deferred until laid out; the list may have been rebuilt again by then.
	(func() -> void:
		if is_instance_valid(target) and target.is_inside_tree():
			target.grab_focus()).call_deferred()


func close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _add_button(text: String, path: String, flags: Dictionary) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(520, 52)
	button.pressed.connect(func() -> void: start_requested.emit(path, flags))
	_list.add_child(button)
