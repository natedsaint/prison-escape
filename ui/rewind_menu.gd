class_name RewindMenu
extends Control
## "Go back…" picker shown from the result screen: every beat passed through
## this chapter, newest first, with what you picked there. Choosing one rewinds
## to it with the flags exactly as they were (GameState.rewind_to).

signal rewind_requested(index: int)
signal closed

@onready var _list: VBoxContainer = %List
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_close.pressed.connect(close)


## `history` is GameState.history.
func open(history: Array[Dictionary]) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for i in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[i]
		var beat: Beat = entry.beat
		var title := beat.title if not beat.title.is_empty() else beat.get_id()
		var button := Button.new()
		button.name = "Step%d" % i
		button.custom_minimum_size = Vector2(560, 0)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var picked: String = entry.picked
		button.text = "%d. %s" % [i + 1, title]
		if i == 0:
			button.text += "  (start of chapter)"
		if not picked.is_empty():
			button.text += "\n     you picked \"%s\"" % picked
		button.pressed.connect(func() -> void: rewind_requested.emit(i))
		_list.add_child(button)
	show()
	var first: Control = _list.get_child(0) if _list.get_child_count() > 0 else _close
	(func() -> void:
		if is_instance_valid(first) and first.is_inside_tree():
			first.grab_focus()).call_deferred()


func close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
