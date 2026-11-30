extends Control
## Plays the story: enters a beat, shows its visible choices, resolves the
## picked choice's outcome, and moves on to the next beat, a fail, or an ending.
##
## Pacing: beats open with an ink iris wipe, the beat's intro animation and a
## typewriter text reveal (side by side), then the choices pop in. Clicking
## the stage or pressing Enter/Space skips the reveal and animation.
## Chapters: an ending with a next_beat offers "Continue", which carries every
## flag into the next chapter (and remembers that start for the chapter menu).
## After a fail, Retry returns to the last beat; "Go back…" lists every beat
## passed this chapter and rewinds to any of them, flags and all.
## The run is autosaved on every beat, so the Menu button (top-right) or Esc
## goes straight to the title screen, where Continue resumes it.
## F1 toggles the debug panel (debug builds only).

const MENU_SCENE := "res://ui/title_screen.tscn"

## Leave empty to use Project Settings > game/story/start_beat.
@export_file("*.tres") var start_beat := ""

@onready var _stage_frame: Control = %StageFrame
@onready var _stage_fill: ColorRect = %StageFill
@onready var _placeholder: Label = %PlaceholderLabel
@onready var _stage: Control = %Stage
@onready var _title: Label = %TitleLabel
@onready var _body: Label = %BodyLabel
@onready var _choices: ChoiceMenu = %ChoiceMenu
@onready var _result: ResultScreen = %ResultScreen
@onready var _debug: DebugPanel = %DebugPanel
@onready var _rewind: RewindMenu = %RewindMenu
@onready var _ending_layer: Control = %EndingLayer
@onready var _home: Button = %HomeButton
@onready var _chapter_card: Control = %ChapterCard
@onready var _chapter_number: Label = %ChapterNumber
@onready var _chapter_title: Label = %ChapterTitle

var _beat: Beat
var _beat_scene: Node
var _index: StoryIndex
var _resolving := false
var _reveal: Tween
## Increments on every beat change, so coroutines left waiting on an old beat's
## animation can tell they're stale and stop.
var _visit := 0
var _has_shown := false
var _last_outcome: Outcome
var _card_tween: Tween


func _ready() -> void:
	_choices.choice_picked.connect(_on_choice_picked)
	_result.retry_pressed.connect(_on_retry)
	_result.go_back_pressed.connect(func() -> void: _rewind.open(GameState.history))
	_rewind.rewind_requested.connect(rewind_to)
	_result.continue_pressed.connect(_on_continue)
	_result.menu_pressed.connect(go_to_menu)
	_home.pressed.connect(go_to_menu)
	_chapter_card.hide()
	_ending_layer.hide()
	_ending_layer.resized.connect(_center_ending)
	_chapter_card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_hide_chapter_card())
	_index = StoryIndex.build(_start_path())
	_debug.hide()
	_debug.setup(_index)
	_debug.jump_requested.connect(go_to)
	_debug.restart_requested.connect(start_new_run)
	_debug.state_edited.connect(refresh_choices)
	if not GameState.pending_start.is_empty():
		var start: Dictionary = GameState.pending_start
		GameState.pending_start = {}
		if start.get("resume", false):
			resume_run()
		else:
			start_chapter(start.path, start.get("flags", {}))
	else:
		start_new_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		go_to_menu()
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F1 and OS.is_debug_build():
		_debug.visible = not _debug.visible
		return
	var click := event as InputEventMouseButton
	if (click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept"):
		if skip():
			get_viewport().set_input_as_handled()


## New game from the first chapter with no flags.
func start_new_run() -> void:
	start_chapter(_start_path(), {})


## Picks up the autosaved run (Continue on the title screen) at the start of
## the beat it was on, with its flags and Go back history.
func resume_run() -> void:
	var beat := GameState.load_run()
	if beat == null:
		start_new_run()
		return
	_beat = null
	go_to(beat)


## Starts a chapter's first beat with the given carried-in flags.
func start_chapter(path: String, carried: Dictionary) -> void:
	carried = carried.duplicate(true)  # may be GameState.flags itself, which reset() clears
	GameState.reset()
	GameState.begin_chapter(path, carried)
	_beat = null
	_show_chapter_card(_index.chapter_of(path))
	go_to(load(path) as Beat)


## Back to the start of the current chapter, with the flags it began with.
func restart_chapter() -> void:
	if GameState.chapter_start_path.is_empty():
		start_new_run()
		return
	var path := GameState.chapter_start_path
	var carried := GameState.chapter_start_flags.duplicate(true)
	GameState.reset()
	GameState.begin_chapter(path, carried)
	_beat = null
	go_to(load(path) as Beat)


func go_to_menu() -> void:
	Sfx.stop_music()
	Transition.change_scene(MENU_SCENE)


func go_to(beat: Beat) -> void:
	if beat == null:
		push_error("Director: tried to go to a missing beat.")
		return
	_visit += 1
	var visit := _visit
	# Looping back to the same beat (e.g. after grabbing an item) stays in
	# place: no wipe, no intro, just updated props and choices.
	var same := beat == _beat
	_beat = beat
	_resolving = false
	GameState.current_beat = beat
	if beat.is_checkpoint:
		GameState.save_checkpoint(beat)
		GameState.save_run()  # autosave for Continue on the title screen

	_choices.clear()
	if not same and _has_shown:
		await Transition.cover()
		if visit != _visit:
			return
	_result.hide()
	_clear_ending()
	_prepare_music(beat)
	if not same:
		_swap_scene(beat)
	_apply_stage_flags()
	_debug.refresh()
	_has_shown = true
	_title.text = beat.title
	if not same:
		Transition.reveal()
	var text := beat.text_for(GameState)

	var intro_done := [same]
	if not same:
		(func() -> void:
			await _play(beat.intro_anim)
			intro_done[0] = true).call()
	await _reveal_text(text, not same)
	while not intro_done[0]:
		await get_tree().process_frame
		if visit != _visit:
			return
	if visit != _visit:
		return
	_choices.show_choices(visible_choices(beat))


## Re-checks which choices are visible, e.g. after flags change in the debug
## panel. Does nothing while a choice is resolving or a result is showing.
func refresh_choices() -> void:
	if _beat == null or _resolving or _result.visible:
		return
	_apply_stage_flags()
	_choices.show_choices(visible_choices(_beat))


func visible_choices(beat: Beat) -> Array[Choice]:
	return FlagLogic.visible_choices(beat, GameState)


## Finishes the text reveal and any playing animation. Returns true if there
## was anything to skip.
func skip() -> bool:
	var skipped := false
	if _reveal and _reveal.is_valid() and _reveal.is_running():
		_reveal.custom_step(1000.0)
		skipped = true
	if _beat_scene and _beat_scene.has_method("skip"):
		_beat_scene.skip()
	return skipped


func _on_choice_picked(choice: Choice) -> void:
	if _resolving:
		return
	_resolving = true
	var visit := _visit
	_choices.clear()

	var outcome := GameState.pick_outcome(choice)
	if outcome == null:
		push_error("Choice '%s' in beat '%s' has no outcome whose condition passes."
				% [choice.label, _beat.get_id()])
		_resolving = false
		_choices.show_choices(visible_choices(_beat))
		return

	GameState.note_pick(choice.label)
	GameState.save_run()
	GameState.apply_effects(outcome.effects)
	_title.text = choice.label
	var anim_done := [false]
	(func() -> void:
		await _play(outcome.anim)
		anim_done[0] = true).call()
	await _reveal_text(outcome.text)
	while not anim_done[0]:
		await get_tree().process_frame
		if visit != _visit:
			return
	if visit != _visit:
		return
	_apply_stage_flags()  # e.g. a picked-up item moves from the shelf to a hand
	if outcome.kind == Outcome.Kind.NEXT and not outcome.text.is_empty():
		await _choices.wait_for_continue()
		if visit != _visit:
			return

	match outcome.kind:
		Outcome.Kind.NEXT:
			go_to(outcome.load_next_beat())
		Outcome.Kind.FAIL, Outcome.Kind.ENDING:
			_last_outcome = outcome
			if not Fx.instant:
				await get_tree().create_timer(Fx.RESULT_DELAY).timeout
				if visit != _visit:
					return
			var is_fail := outcome.kind == Outcome.Kind.FAIL
			if not is_fail and outcome.next_beat.is_empty():
				GameState.clear_run()  # the story is finished; nothing to continue
			var is_new := Progress.record_fail(String(outcome.result_id)) if is_fail \
					else Progress.record_ending(String(outcome.result_id))
			var count := _count_text("Fails", outcome.kind, Progress.fails_seen) if is_fail \
					else _count_text("Endings", outcome.kind, Progress.endings_seen)
			if is_fail:
				Fx.shake(_stage_frame, 14.0, 0.35)
			var over_scene := outcome.ending_scene != null
			if over_scene:
				await Transition.cover()
				if visit != _visit:
					return
				_show_ending(outcome)
			_result.show_result(outcome, is_new, count, _continue_label(outcome), over_scene)
			if over_scene:
				Transition.reveal()


## Fills the screen with the outcome's ending sequence and starts its music.
func _show_ending(outcome: Outcome) -> void:
	_clear_ending()
	var scene := outcome.ending_scene.instantiate() as Node2D
	_ending_layer.add_child(scene)
	_center_ending()
	_ending_layer.show()
	if outcome.music != &"":
		Sfx.play_music(outcome.music)


func _clear_ending() -> void:
	for child in _ending_layer.get_children():
		_ending_layer.remove_child(child)
		child.queue_free()
	if _ending_layer.visible:
		_ending_layer.hide()
		Sfx.stop_music()


## Keeps the 1280-wide ending scene centered when the window is wider.
func _center_ending() -> void:
	for child in _ending_layer.get_children():
		(child as Node2D).position.x = (_ending_layer.size.x - EndingScene.SIZE.x) / 2.0


## Builds the music for this beat's endings ahead of time, off the main thread.
func _prepare_music(beat: Beat) -> void:
	for choice in beat.choices:
		for outcome in (choice.outcomes if choice else []):
			if outcome and outcome.music != &"":
				Sfx.prepare_music(outcome.music)


## "Continue to Chapter 2" for an ending that leads on; "" otherwise.
func _continue_label(outcome: Outcome) -> String:
	if outcome.kind != Outcome.Kind.ENDING or outcome.next_beat.is_empty():
		return ""
	var chapter := _index.chapter_of(outcome.next_beat)
	return "Continue to Chapter %d" % chapter.number if chapter else "Continue"


func _on_continue() -> void:
	var outcome := _last_outcome
	if outcome == null or outcome.next_beat.is_empty():
		return
	var path := StoryIndex.normalize_path(outcome.next_beat)
	var chapter := _index.chapter_of(path)
	if chapter:
		Progress.record_chapter_start(chapter.get_id(), String(outcome.result_id), GameState.flags)
	_visit += 1
	await Transition.cover()
	start_chapter(path, GameState.flags)


func _show_chapter_card(chapter: Chapter) -> void:
	if chapter == null or Fx.instant:
		return
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	_chapter_number.text = "Chapter %d" % chapter.number
	_chapter_title.text = chapter.title
	_chapter_card.modulate.a = 1.0
	_chapter_card.show()
	Fx.sound(&"ending", -10.0, 0.8)
	_card_tween = create_tween()
	_card_tween.tween_interval(Fx.CHAPTER_CARD_TIME)
	_card_tween.tween_callback(_hide_chapter_card)


func _hide_chapter_card() -> void:
	if not _chapter_card.visible or _chapter_card.modulate.a < 1.0:
		return
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_property(_chapter_card, "modulate:a", 0.0, 0.35)
	_card_tween.tween_callback(_chapter_card.hide)


## e.g. "Fails found: 3 / 18", counted within the current beat's chapter.
func _count_text(heading: String, kind: Outcome.Kind, seen: Dictionary) -> String:
	var chapter := _index.chapter_of(_beat.resource_path) if _beat else null
	var list := _index.of_chapter(chapter, kind) if chapter else _index.of_kind(kind)
	var found := list.filter(func(e: StoryIndex.Entry) -> bool: return seen.has(e.id)).size()
	var prefix := "Chapter %d %s" % [chapter.number, heading.to_lower()] if chapter and _index.chapters.size() > 1 else heading
	return "%s found: %d / %d" % [prefix, found, list.size()]


func _start_path() -> String:
	return start_beat if not start_beat.is_empty() else StoryIndex.start_beat_path()


## Rewinds to GameState.history[index] (from the Go back… picker).
func rewind_to(index: int) -> void:
	var beat := GameState.rewind_to(index)
	_rewind.hide()
	if beat == null:
		return
	_beat = null  # Always rebuild the scene, even for the beat you're on.
	go_to(beat)


func _on_retry() -> void:
	var beat := GameState.restore_checkpoint()
	if beat == null:
		start_new_run()
	else:
		_beat = null  # Always rebuild the scene, even when retrying the same beat.
		go_to(beat)


## Typewriter reveal of the body text. Instant in tests or when `animate` is off.
func _reveal_text(text: String, animate := true) -> void:
	_body.text = text
	if _reveal and _reveal.is_valid():
		_reveal.kill()
	if Fx.instant or not animate or text.is_empty():
		_body.visible_ratio = 1.0
		return
	_body.visible_ratio = 0.0
	_reveal = create_tween()
	_reveal.tween_property(_body, "visible_ratio", 1.0, text.length() / Fx.TEXT_CPS)
	await _reveal.finished


## Plays an animation on the beat scene and waits for it: a BeatStage looks it
## up on its AnimationPlayer and then in its built-in reactions; any other
## scene just uses its AnimationPlayer. Returns false if there was nothing.
func _play(anim: StringName) -> bool:
	if anim == &"" or _beat_scene == null:
		return false
	if _beat_scene.has_method("play_anim"):
		return await _beat_scene.play_anim(anim)
	var player := _beat_scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null or not player.has_animation(anim):
		return false
	if Fx.instant:
		return true
	player.play(anim)
	await player.animation_finished
	return true


func _swap_scene(beat: Beat) -> void:
	if _beat_scene != null:
		_beat_scene.queue_free()
		_beat_scene = null
	_stage_fill.color = beat.placeholder_color.lightened(0.55) if beat.scene == null else Ink.PAPER_LIGHT
	_placeholder.text = beat.title
	_placeholder.visible = beat.scene == null
	if beat.scene != null:
		_beat_scene = beat.scene.instantiate()
		_stage.add_child(_beat_scene)


func _apply_stage_flags() -> void:
	if _beat_scene and _beat_scene.has_method("apply_flags"):
		_beat_scene.apply_flags(GameState)
