class_name ResultScreen
extends Control
## Overlay shown on a fail or an ending. Buttons: Continue (an ending that
## leads into the next chapter), Retry (fails: back to the last beat), Go back…
## (pick any earlier beat this chapter, see RewindMenu) and Menu.
## The card drops in, the FAIL/ENDING stamp slams down, and "New!" sparkles.

signal retry_pressed
signal go_back_pressed
signal continue_pressed
signal menu_pressed

@onready var _dim: ColorRect = $Dim
@onready var _center: Control = $Center
@onready var _panel: Control = %Panel
@onready var _kind: Label = %KindLabel
@onready var _title: Label = %ResultTitle
@onready var _body: Label = %ResultBody
@onready var _new: Label = %NewLabel
@onready var _count: Label = %CountLabel
@onready var _continue: Button = %ContinueButton
@onready var _retry: Button = %RetryButton
@onready var _go_back: Button = %GoBackButton
@onready var _menu: Button = %MenuButton


func _ready() -> void:
	_retry.pressed.connect(retry_pressed.emit)
	_continue.pressed.connect(continue_pressed.emit)
	_go_back.pressed.connect(go_back_pressed.emit)
	_menu.pressed.connect(menu_pressed.emit)


## count_text is e.g. "Fails found: 3 / 5" (hidden when empty).
## continue_text labels the Continue button; empty hides it.
## over_scene: an ending sequence is playing behind, so skip the dim and sit
## the card in the lower part of the screen, leaving the animation visible.
func show_result(outcome: Outcome, is_new: bool, count_text := "", continue_text := "", over_scene := false) -> void:
	_dim.visible = not over_scene
	_center.anchor_top = 0.5 if over_scene else 0.0
	_count.text = count_text
	_count.visible = not count_text.is_empty()
	var is_fail := outcome.kind == Outcome.Kind.FAIL
	_kind.text = "FAIL" if is_fail else "ENDING"
	_kind.add_theme_color_override("font_color", Ink.RED if is_fail else Ink.GREEN)
	_title.text = outcome.result_title if not outcome.result_title.is_empty() else String(outcome.result_id)
	_body.text = outcome.text
	_new.visible = is_new
	_retry.visible = is_fail
	_continue.visible = not continue_text.is_empty()
	_continue.text = continue_text
	show()
	var first := _retry if is_fail else (_continue if _continue.visible else _go_back)
	first.grab_focus.call_deferred()
	Fx.sound(&"fail" if is_fail else &"ending", -2.0)
	if not Fx.instant:
		_animate_in(is_new)


func _animate_in(is_new: bool) -> void:
	await get_tree().process_frame  # let the containers size the card
	_panel.pivot_offset = _panel.size / 2.0
	_kind.pivot_offset = _kind.size / 2.0
	_new.pivot_offset = _new.size / 2.0
	var t := create_tween().set_parallel()
	_dim.modulate.a = 0.0
	t.tween_property(_dim, "modulate:a", 1.0, 0.2)
	_panel.scale = Vector2(0.7, 0.7)
	_panel.rotation = -0.06
	_panel.modulate.a = 0.0
	t.tween_property(_panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_panel, "rotation", -0.012, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_panel, "modulate:a", 1.0, 0.15)
	_kind.scale = Vector2(3, 3)
	_kind.modulate.a = 0.0
	t.tween_property(_kind, "scale", Vector2.ONE, 0.22).set_delay(0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_kind, "modulate:a", 1.0, 0.1).set_delay(0.25)
	t.tween_callback(func() -> void:
		Fx.sound(&"thud", -6.0)
		Fx.shake(self, 6.0, 0.15)).set_delay(0.47)
	if is_new:
		_new.scale = Vector2.ZERO
		t.tween_property(_new, "scale", Vector2.ONE, 0.3).set_delay(0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_callback(Fx.sound.bind(&"new", -4.0)).set_delay(0.6)
