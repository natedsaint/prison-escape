class_name ChoiceMenu
extends HBoxContainer
## Row of choice buttons. They pop in one after another. Keys 1-9 pick the
## matching button.

signal choice_picked(choice: Choice)

@export var button_size := Vector2(250, 76)


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func show_choices(choices: Array[Choice]) -> void:
	clear()
	if choices.is_empty():
		push_warning("ChoiceMenu: no visible choices (dead end).")
	for choice in choices:
		var button := _make_button(choice.label, choice.icon)
		button.pressed.connect(func() -> void: choice_picked.emit(choice))
	_pop_in()
	_focus_first()


## Shows a single Continue button and waits until it's pressed.
func wait_for_continue() -> void:
	clear()
	var button := _make_button("Continue  >", null)
	button.custom_minimum_size.x = 200
	_pop_in()
	_focus_first()
	await button.pressed


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var index := key.keycode - KEY_1
	if index >= 0 and index < get_child_count() and index < 9:
		(get_child(index) as Button).pressed.emit()
		get_viewport().set_input_as_handled()


func _make_button(text: String, icon: Texture2D) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = icon
	button.custom_minimum_size = button_size
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pivot_offset = button_size / 2.0
	add_child(button)
	return button


func _pop_in() -> void:
	if Fx.instant:
		return
	var i := 0
	for button: Button in get_children():
		button.scale = Vector2(0.6, 0.6)
		button.modulate.a = 0.0
		var t := button.create_tween().set_parallel()
		var delay := i * Fx.CHOICE_STAGGER
		t.tween_property(button, "scale", Vector2.ONE, 0.28).set_delay(delay) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(button, "modulate:a", 1.0, 0.12).set_delay(delay)
		t.tween_callback(Fx.sound.bind(&"pop", -10.0, 1.0 + i * 0.08)).set_delay(delay)
		i += 1


func _focus_first() -> void:
	if get_child_count() == 0:
		return
	var button := get_child(0) as Button
	# Deferred so the button is laid out first; it may be gone by then if the
	# menu was rebuilt again in the same frame.
	(func() -> void:
		if is_instance_valid(button) and button.is_inside_tree():
			button.pivot_offset = button.size / 2.0
			button.grab_focus()
	).call_deferred()
