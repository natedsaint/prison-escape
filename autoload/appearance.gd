extends Node
## How the player's player looks, chosen on the Customize screen and saved
## to user://settings.cfg. Every StickFigure in the "player" group picks
## this up when it enters the scene and updates live when it changes.

signal changed

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_COLOR := Color("e07b39")  # prison orange
## Swatches offered on the Customize screen (a color picker covers the rest).
const COLORS: Array[Color] = [Color("e07b39"), Color("6c5aa8"), Color("c8553d"), Color("4f8a55"), Color("4a6fa5"),
		Color("e0a526"), Color("2a2420"), Color("f8f6f0")]
const SHAPE_NAMES := ["Pointy", "Wide brim", "Floppy", "Top hat", "Beanie", "Cap"]

## Set false in tests so changes don't touch the real settings file.
var persist := true
var hat_shape: StickFigure.HatShape = StickFigure.HatShape.BEANIE
var hat_color := DEFAULT_COLOR


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		hat_shape = clampi(cfg.get_value("player", "hat_shape", StickFigure.HatShape.BEANIE), 0, SHAPE_NAMES.size() - 1)
		hat_color = cfg.get_value("player", "hat_color", DEFAULT_COLOR)


func set_hat_shape(shape: StickFigure.HatShape) -> void:
	hat_shape = shape
	_changed()


func set_hat_color(color: Color) -> void:
	hat_color = color
	_changed()


func apply_to(figure: StickFigure) -> void:
	if not is_instance_valid(figure):
		return
	figure.hat = true
	figure.hat_shape = hat_shape
	figure.hat_color = hat_color


func _changed() -> void:
	changed.emit()
	if not persist:
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("player", "hat_shape", int(hat_shape))
	cfg.set_value("player", "hat_color", hat_color)
	cfg.save(SETTINGS_PATH)
