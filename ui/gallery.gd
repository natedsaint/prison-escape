class_name Gallery
extends Control
## Collection screen: every ending and fail in the story, grouped by chapter.
## Found ones show their
## title and text; unfound ones show "???" and a hint about where to look.

signal closed

@export var card_size := Vector2(360, 140)

@onready var _content: VBoxContainer = %Content
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_close.pressed.connect(close)


func open(index: StoryIndex = null) -> void:
	if index == null:
		index = StoryIndex.build()
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var groups: Array = index.chapters.duplicate()
	if groups.is_empty() or not index.of_chapter(null, Outcome.Kind.ENDING).is_empty() \
			or not index.of_chapter(null, Outcome.Kind.FAIL).is_empty():
		groups.append(null)
	for chapter: Chapter in groups:
		var id := chapter.get_id() if chapter else "all"
		if chapter and groups.size() > 1:
			var heading := Label.new()
			heading.name = "Chapter_" + id
			heading.text = chapter.heading()
			heading.add_theme_font_size_override("font_size", 32)
			heading.add_theme_color_override("font_color", Ink.RED)
			_content.add_child(heading)
		_add_section(index, chapter, id, "Endings", Outcome.Kind.ENDING, Progress.endings_seen)
		_add_section(index, chapter, id, "Fails", Outcome.Kind.FAIL, Progress.fails_seen)
		var spacer := Control.new()
		spacer.custom_minimum_size.y = 24
		_content.add_child(spacer)
	show()
	_close.grab_focus.call_deferred()


func close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## One "Endings 1 / 3" (or Fails) header plus its grid of cards. Nodes are
## named e.g. "FailsHeader_ch1" / "FailsGrid_ch1" ("_all" without chapters).
func _add_section(index: StoryIndex, chapter: Chapter, id: String, heading: String,
		kind: Outcome.Kind, seen: Dictionary) -> void:
	var list := index.of_chapter(chapter, kind)
	if list.is_empty():
		return
	var found := 0
	for entry in list:
		if seen.has(entry.id):
			found += 1
	var header := Label.new()
	header.name = "%sHeader_%s" % [heading, id]
	header.text = "%s   %d / %d" % [heading, found, list.size()]
	header.add_theme_font_size_override("font_size", 26)
	_content.add_child(header)
	var grid := GridContainer.new()
	grid.name = "%sGrid_%s" % [heading, id]
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_content.add_child(grid)
	for entry in list:
		grid.add_child(_make_card(entry, seen.has(entry.id)))


func _make_card(entry: StoryIndex.Entry, found: bool) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = card_size
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	card.add_child(margin)
	var box := VBoxContainer.new()
	margin.add_child(box)

	var title := Label.new()
	title.name = "Title"
	title.add_theme_font_size_override("font_size", 22)
	var body := Label.new()
	body.name = "Body"
	body.add_theme_font_size_override("font_size", 16)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = card_size.x - 28
	box.add_child(title)
	box.add_child(body)

	if found:
		title.text = entry.title
		body.text = entry.text
	else:
		title.text = "???"
		title.modulate = Color(1, 1, 1, 0.5)
		body.text = "Hidden somewhere in: %s" % entry.beat_title
		body.modulate = Color(1, 1, 1, 0.5)
	return card
