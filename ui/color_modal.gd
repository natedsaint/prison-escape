class_name ColorModal
extends Control
## Custom hat color picker in one of the game's paper cards. A compact picker
## (color square, hue strip, hex) with no screen eyedropper, which on macOS
## needs screen-recording permission. Changes preview live on the player
## to the left (the dim leaves it uncovered); Cancel restores the old color.

signal color_changed(color: Color)
signal finished(confirmed: bool)

@onready var _picker: ColorPicker = %Picker
@onready var _cancel: Button = %CancelButton
@onready var _use: Button = %UseButton

var _original := Color.WHITE


func _ready() -> void:
	_picker.edit_alpha = false
	_picker.edit_intensity = false
	_picker.color_mode = ColorPicker.MODE_HSV
	_picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	_picker.sampler_visible = false
	_picker.color_modes_visible = false
	_picker.sliders_visible = false
	_picker.presets_visible = false
	_picker.can_add_swatches = false
	_picker.hex_visible = true
	_picker.color_changed.connect(color_changed.emit)
	_cancel.pressed.connect(_close.bind(false))
	_use.pressed.connect(_close.bind(true))


func open(color: Color) -> void:
	_original = color
	_picker.color = color
	show()
	(func() -> void:
		if is_inside_tree():
			_use.grab_focus()).call_deferred()


func _close(confirmed: bool) -> void:
	if not confirmed:
		color_changed.emit(_original)
	hide()
	finished.emit(confirmed)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_close(false)
		get_viewport().set_input_as_handled()
