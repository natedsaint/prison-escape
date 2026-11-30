extends CanvasLayer
## Ink iris wipe that covers the screen between beats and scenes.
##   await Transition.cover()    # closes to ink
##   await Transition.reveal()   # opens again
##   Transition.change_scene("res://ui/title_screen.tscn")
## Both are instant when Fx.instant is on (tests, headless).

const SHADER := """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ink_color : source_color = vec4(0.165, 0.141, 0.125, 1.0);
uniform float aspect = 1.7778;
void fragment() {
	vec2 d = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	float r = (1.0 - progress) * 1.1;
	float wobble = 0.012 * sin(atan(d.y, d.x) * 9.0 + TIME * 7.0);
	float covered = smoothstep(r - 0.006, r + 0.006, length(d) + wobble);
	if (progress >= 0.999) { covered = 1.0; }
	COLOR = vec4(ink_color.rgb, ink_color.a * covered);
}
"""

var _rect: ColorRect
var _material: ShaderMaterial
var _busy := false


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect.material = _material
	add_child(_rect)
	_set_progress(0.0)


func is_covered() -> bool:
	return _progress() >= 1.0


func cover(duration := Fx.TRANSITION_TIME) -> void:
	await _animate(1.0, duration)


func reveal(duration := Fx.TRANSITION_TIME) -> void:
	await _animate(0.0, duration)


func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	Fx.sound(&"whoosh", -6.0)
	await cover()
	get_tree().change_scene_to_file(path)
	if not Fx.instant:
		await get_tree().process_frame
		await get_tree().process_frame
	await reveal()
	_busy = false


func _animate(to: float, duration: float) -> void:
	if Fx.instant or duration <= 0.0:
		_set_progress(to)
		return
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween := create_tween()
	tween.tween_method(_set_progress, _progress(), to, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN if to > 0.5 else Tween.EASE_OUT)
	await tween.finished


func _progress() -> float:
	return _material.get_shader_parameter("progress")


func _set_progress(value: float) -> void:
	_material.set_shader_parameter("progress", value)
	_rect.visible = value > 0.0
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP if value > 0.0 else Control.MOUSE_FILTER_IGNORE
