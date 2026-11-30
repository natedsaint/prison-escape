class_name CustomizeScreen
extends Control
## Customize the player: hat shape and hat color, with a live preview.
## Changes save immediately (Appearance autoload) and show everywhere.

signal closed

@onready var _preview: StickFigure = %Preview
@onready var _shapes: HBoxContainer = %Shapes
@onready var _colors: HBoxContainer = %Colors
@onready var _custom: Button = %CustomColor
@onready var _color_modal: ColorModal = %ColorModal
@onready var _close: Button = %CloseButton

var _shape_group := ButtonGroup.new()
var _color_group := ButtonGroup.new()


func _ready() -> void:
	_close.pressed.connect(close)
	for i in Appearance.SHAPE_NAMES.size():
		var button := Button.new()
		button.name = "Shape%d" % i
		button.text = Appearance.SHAPE_NAMES[i]
		button.toggle_mode = true
		button.button_group = _shape_group
		button.custom_minimum_size = Vector2(0, 48)
		button.pressed.connect(Appearance.set_hat_shape.bind(i))
		_shapes.add_child(button)
	for i in Appearance.COLORS.size():
		var swatch := _make_swatch(Appearance.COLORS[i])
		swatch.name = "Color%d" % i
		swatch.pressed.connect(Appearance.set_hat_color.bind(Appearance.COLORS[i]))
		_colors.add_child(swatch)
	_custom.pressed.connect(func() -> void: _color_modal.open(Appearance.hat_color))
	_color_modal.color_changed.connect(Appearance.set_hat_color)
	_color_modal.finished.connect(func(_ok: bool) -> void: _custom.grab_focus())
	Appearance.changed.connect(_sync)


func open() -> void:
	_sync()
	show()
	(func() -> void:
		if is_inside_tree():
			_close.grab_focus()).call_deferred()


func close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _color_modal.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Shows the current look as selected.
func _sync() -> void:
	for i in _shapes.get_child_count():
		(_shapes.get_child(i) as Button).set_pressed_no_signal(i == Appearance.hat_shape)
	var match_index := Appearance.COLORS.find(Appearance.hat_color)
	for i in _colors.get_child_count():
		(_colors.get_child(i) as Button).set_pressed_no_signal(i == match_index)
	# The Custom button lights up (in the chosen color) when no swatch matches.
	var custom_on := match_index < 0
	var box := StyleBoxFlat.new()
	box.bg_color = Appearance.hat_color if custom_on else Ink.PAPER_LIGHT
	box.border_color = Ink.RED if custom_on else Ink.INK
	box.set_border_width_all(5 if custom_on else 3)
	box.set_corner_radius_all(10)
	box.anti_aliasing = true
	for state in ["normal", "hover", "pressed"]:
		_custom.add_theme_stylebox_override(state, box)
	var text_color := Ink.PAPER_LIGHT if custom_on and Appearance.hat_color.get_luminance() < 0.5 else Ink.INK
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_custom.add_theme_color_override(key, text_color)


func _make_swatch(color: Color) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.button_group = _color_group
	button.custom_minimum_size = Vector2(48, 48)
	button.tooltip_text = "#" + color.to_html(false)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color
		box.set_corner_radius_all(24)
		box.border_color = Ink.RED if state.contains("pressed") else Ink.INK
		box.set_border_width_all(5 if state.contains("pressed") else 3)
		box.anti_aliasing = true
		if state == "focus":
			box.draw_center = false
			box.border_color = Ink.GOLD
			box.set_expand_margin_all(3)
		button.add_theme_stylebox_override(state, box)
	return button
