extends Node
## Headless checks for the story engine and demo content. Run:
##   godot --headless --path . res://tools/smoke_test.tscn
## Exits with code 0 if everything passed, 1 otherwise. Doesn't touch your save.

## Engine tests use the small demo story so they don't break when chapter
## content changes. Chapter 1 gets its own checks below.
const START := "res://content/demo/beats/01_cell.tres"
const CH1 := "res://content/ch1/beats/01_cell.tres"
const CORRIDOR := "res://content/ch1/beats/03_corridor.tres"
const YARD := "res://content/ch1/beats/04_yard.tres"
const DIRECTOR := "res://core/director.tscn"
const TITLE := "res://ui/title_screen.tscn"

var _failures := 0


func _ready() -> void:
	Progress.persist = false
	Sfx.persist = false
	GameState.persist = false
	Appearance.persist = false
	Fx.instant = true
	_reset_progress()

	_check_story_graph()
	_check_conditions_and_effects()
	_check_paths()
	_check_story_index()
	_check_graph_export()
	_check_chapter1()
	await _check_director()
	await _check_debug_panel()
	await _check_title_and_gallery()
	_check_sfx_and_transition()
	_check_art()
	await _check_director_art()
	await _check_continue()
	await _check_customize()
	await _check_endings()

	print("\n" + ("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _check_story_graph() -> void:
	var validator := StoryValidator.new()
	var ok := validator.validate(START)
	print(validator.report())
	_expect(ok and validator.warnings.is_empty(), true, "story graph has no errors or warnings")


func _check_conditions_and_effects() -> void:
	GameState.reset()
	GameState.apply_effects({"key": true, "alarm": "+2", "mood": "angry"})
	GameState.apply_effects({"alarm": "-1"})
	_expect(GameState.count("alarm"), 1, "counter +2 then -1")
	_expect(GameState.evaluate(""), true, "empty condition passes")
	_expect(GameState.evaluate("has('key') and count('alarm') >= 1"), true, "and + counter")
	_expect(GameState.evaluate("not has('missing')"), true, "not + unset flag")
	_expect(GameState.evaluate("flag('mood') == 'angry'"), true, "string flag")
	_expect(GameState.evaluate("seen('nope') or has('missing')"), false, "or, both false")


func _check_paths() -> void:
	_reset_progress()
	_expect(_play(["Take the banana", "Throw the banana", "Guess the code"]), "ending_quiet", "banana -> quiet ending")
	_expect(_play(["Take the spoon", "Dig under the floor", "Guess the code"]), "fail_lockdown", "digging trips the alarm")
	_expect(_play(["Take the spoon", "Dig under the floor", "Smash the keypad"]), "ending_loud", "spoon -> loud ending")
	_expect(_play(["Take the spoon", "Throw the banana"]), "hidden: Throw the banana", "banana choice hidden without banana")
	_expect(_play(["Take the banana", "Throw the banana", "Eat the banana"]), "hidden: Eat the banana", "thrown banana can't be eaten")
	_expect(_play(["Yell for help"]), "fail_yell", "yell fails")

	_reset_progress()
	_expect(_play(["Take the banana", "Sneak past"]), "fail_sneak", "first sneak fails")
	_expect(_play(["Take the banana", "Sneak past"]), "beat:exit", "sneak works once you've seen that fail")
	_expect(_play(["Take the banana", "Sneak past", "Eat the banana"]), "fail_snack", "kept banana -> snack fail")


func _check_continue() -> void:
	_reset_progress()
	GameState.clear_run()
	var director: Control = (load(DIRECTOR) as PackedScene).instantiate()
	director.start_beat = START
	add_child(director)
	await get_tree().process_frame
	var menu: ChoiceMenu = director.get_node("%ChoiceMenu")
	(menu.get_child(0) as Button).pressed.emit()  # Take the spoon
	(menu.get_child(0) as Button).pressed.emit()  # Continue
	await get_tree().process_frame
	_expect(GameState.current_beat.get_id(), "corridor", "played to the corridor")
	director.queue_free()
	await get_tree().process_frame
	_expect(GameState.has_saved_run(), true, "the run is autosaved")

	var title: Control = (load(TITLE) as PackedScene).instantiate()
	add_child(title)
	await get_tree().process_frame
	var cont := title.get_node("%ContinueButton") as Button
	_expect([cont.visible, cont.text, (title.get_node("%PlayButton") as Button).text],
			[true, "Continue: The Corridor", "New game"], "title offers Continue with where you'll resume")
	title.queue_free()
	await get_tree().process_frame

	GameState.reset()
	GameState.pending_start = {"resume": true}
	director = (load(DIRECTOR) as PackedScene).instantiate()
	add_child(director)
	await get_tree().process_frame
	_expect([GameState.current_beat.get_id(), GameState.has("spoon"), GameState.history.size(), GameState.history[0].picked],
			["corridor", true, 2, "Take the spoon"], "Continue resumes at the beat with flags and Go back history")

	# Finishing the story clears the save.
	director.start_chapter(YARD, {})
	(director.get_node("%ChoiceMenu").get_child(0) as Button).pressed.emit()  # Take the motorcycle
	await get_tree().process_frame
	_expect(GameState.has_saved_run(), false, "reaching a final ending clears the saved run")
	director.queue_free()
	await get_tree().process_frame
	title = (load(TITLE) as PackedScene).instantiate()
	add_child(title)
	await get_tree().process_frame
	_expect([(title.get_node("%ContinueButton") as Button).visible, (title.get_node("%PlayButton") as Button).text],
			[false, "Play"], "no saved run: no Continue")
	title.queue_free()
	await get_tree().process_frame


func _check_director() -> void:
	_reset_progress()
	var director: Control = (load(DIRECTOR) as PackedScene).instantiate()
	director.start_beat = START
	add_child(director)
	await get_tree().process_frame
	var menu: ChoiceMenu = director.get_node("%ChoiceMenu")
	_expect(menu.get_child_count(), 3, "director shows 3 choices in the cell")

	(menu.get_child(0) as Button).pressed.emit()  # Take the spoon
	await get_tree().process_frame
	_expect(menu.get_child_count(), 1, "outcome text shows a Continue button")
	(menu.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	_expect(GameState.current_beat.get_id(), "corridor", "Continue goes to the corridor")
	_expect(menu.get_child_count(), 3, "corridor shows 3 choices with the spoon")

	(menu.get_child(2) as Button).pressed.emit()  # Challenge him to a duel
	await get_tree().process_frame
	var result: ResultScreen = director.get_node("%ResultScreen")
	_expect(result.visible, true, "fail shows the result screen")
	_expect((result.get_node("%CountLabel") as Label).text, "Fails found: 1 / 5", "result screen shows fail count")
	_expect((result.get_node("%NewLabel") as Label).visible, true, "first time shows New!")
	(result.get_node("%RetryButton") as Button).pressed.emit()
	await get_tree().process_frame
	_expect(result.visible, false, "retry hides the result screen")
	_expect(GameState.current_beat.get_id(), "corridor", "retry returns to the corridor checkpoint")
	_expect(GameState.has("spoon"), true, "retry keeps the spoon")
	_expect(GameState.history.map(func(h: Dictionary) -> String: return h.picked), ["Take the spoon", ""], "history remembers the pick at each beat")
	var home := director.get_node("%HomeButton") as Button
	_expect([home.visible, home.pressed.is_connected(director.go_to_menu)], [true, true], "Menu button shows during play and leads to the title")
	(menu.get_child(2) as Button).pressed.emit()  # duel again
	await get_tree().process_frame
	director.rewind_to(0)
	await get_tree().process_frame
	_expect([GameState.current_beat.get_id(), GameState.has("spoon")], ["cell", false], "rewinding two beats back drops the spoon")
	director.queue_free()


func _check_story_index() -> void:
	var index := StoryIndex.build(START)
	_expect(index.entries.size(), 7, "index finds 7 results")
	_expect(index.of_kind(Outcome.Kind.FAIL).size(), 5, "index finds 5 fails")
	_expect(index.of_kind(Outcome.Kind.ENDING).size(), 2, "index finds 2 endings")
	var sneak: StoryIndex.Entry = null
	for e in index.entries:
		if e.id == "fail_sneak":
			sneak = e
	_expect(sneak != null and sneak.beat_title == "The Corridor", true, "fail_sneak hint is The Corridor")
	_reset_progress()
	Progress.record_fail("fail_yell")
	Progress.record_fail("not_in_story")
	_expect(index.found_count(Outcome.Kind.FAIL, Progress.fails_seen), 1, "found count ignores unknown ids")


func _check_graph_export() -> void:
	var index := StoryIndex.build(START)
	_expect(index.beat_paths.size(), 3, "index finds 3 beats")
	_expect(index.flag_types, {"spoon": TYPE_BOOL, "banana": TYPE_BOOL, "alarm": TYPE_INT}, "index infers flag types")
	var mermaid := StoryGraph.to_mermaid(index)
	var dot := StoryGraph.to_dot(index)
	_expect(mermaid.count(" -->|") + mermaid.count(" -.->|"), 12, "mermaid has one arrow per outcome")
	_expect(dot.count(" -> "), 12, "dot has one arrow per outcome")
	_expect("count('alarm') #gt;= 1" in mermaid, true, "mermaid escapes >")
	_expect("Sneak past · otherwise" in mermaid, true, "fallback outcome says otherwise")
	_expect("START: Holding Cell" in dot, true, "start beat is marked")
	var page := StoryGraph._html(mermaid)
	_expect(["flowchart LR" in page, "min-width: 100%;" in page], [true, true], "the HTML page holds the diagram and its styles")


func _check_debug_panel() -> void:
	_reset_progress()
	var director: Control = (load(DIRECTOR) as PackedScene).instantiate()
	director.start_beat = START
	add_child(director)
	await get_tree().process_frame
	var panel: DebugPanel = director.get_node("%DebugPanel")
	var menu: ChoiceMenu = director.get_node("%ChoiceMenu")
	panel.show()
	_expect((panel.get_node("%BeatPicker") as OptionButton).item_count, 3, "debug picker lists 3 beats")
	_expect((panel.get_node("%FlagList") as VBoxContainer).get_child_count(), 3, "debug lists 3 story flags")

	var picker: OptionButton = panel.get_node("%BeatPicker")
	picker.select(1)
	(panel.get_node("%JumpButton") as Button).pressed.emit()
	await get_tree().process_frame
	_expect(GameState.current_beat.get_id(), "corridor", "debug jump goes to the corridor")
	_expect(_labels(menu), ["Sneak past", "Challenge him to a duel"], "corridor with no items: 2 choices")

	var banana_row := panel.get_node("%FlagList").get_node("banana")
	(banana_row.get_child(1) as CheckBox).button_pressed = true
	await get_tree().process_frame
	_expect(GameState.has("banana"), true, "debug checkbox sets the flag")
	_expect(_labels(menu)[0], "Throw the banana", "setting a flag refreshes the visible choices")

	var alarm_row := panel.get_node("%FlagList").get_node("alarm")
	(alarm_row.get_child(1) as SpinBox).value = 2
	_expect(GameState.count("alarm"), 2, "debug spinbox sets a counter")

	(panel.get_node("%UnlockAllButton") as Button).pressed.emit()
	_expect(Progress.fails_seen.size() + Progress.endings_seen.size(), 7, "unlock all marks everything seen")
	(panel.get_node("%ClearProgressButton") as Button).pressed.emit()
	_expect(Progress.fails_seen.is_empty(), true, "clear empties progress")
	director.queue_free()
	await get_tree().process_frame


func _labels(menu: ChoiceMenu) -> Array:
	return menu.get_children().map(func(b: Node) -> String: return (b as Button).text)


func _check_sfx_and_transition() -> void:
	var missing: Array = []
	for sound in Sfx.NAMES:
		var stream := Sfx.get_stream(sound) as AudioStreamWAV
		if stream == null or stream.data.size() < 100:
			missing.append(sound)
	_expect(missing, [], "every built-in sound synthesizes")
	var was_muted := Sfx.muted
	Sfx.set_muted(not was_muted)
	_expect(AudioServer.is_bus_mute(0), not was_muted, "mute toggles the master bus")
	Sfx.set_muted(was_muted)
	Transition.cover()
	_expect(Transition.is_covered(), true, "transition covers (instant mode)")
	Transition.reveal()
	_expect(Transition.is_covered(), false, "transition reveals (instant mode)")


func _check_chapter1() -> void:
	var validator := StoryValidator.new()
	var ok := validator.validate(CH1)
	print(validator.report())
	_expect(ok and validator.warnings.is_empty(), true, "the story has no errors or warnings")
	var index := StoryIndex.build(CH1)
	_expect([index.chapters.size(), index.chapters[0].title], [1, "Breakout"], "one chapter: Breakout")
	_expect([index.beat_paths.size(), index.of_kind(Outcome.Kind.FAIL).size(), index.of_kind(Outcome.Kind.ENDING).size()],
			[4, 6, 2], "chapter 1: cell, open door, corridor and yard; 6 fails; 2 endings")
	_expect(index.of_kind(Outcome.Kind.ENDING).map(func(e: StoryIndex.Entry) -> String: return e.title),
			["Escape Allies", "Solo Escape"], "the endings are about who you escaped with")
	_expect(validator.explorer.unreachable.size(), 0, "every result is reachable")
	_expect(validator.explorer.doomed.size(), 0, "no doomed spots yet")

	_reset_progress()
	_expect(_play(["Use the crowbar on the vent"], CH1), "fail_vent", "the vent has a laser defense system")
	_expect(_play(["Use the crowbar on the window"], CH1), "fail_window", "the window is on the third floor")
	_expect(_play(["Use the crowbar on the door"], CH1), "beat:02_open_door", "the door opens")
	_expect(_play(["Use the crowbar on the door", "Take them with you"], CH1), "beat:03_corridor", "taking your cellmate leads on")
	_expect(GameState.flag("cellmate"), "with", "...and remembers they came")
	_expect(_play(["Use the crowbar on the door", "Leave them behind"], CH1), "beat:03_corridor", "leaving them leads on too")
	_expect(GameState.flag("cellmate"), "left", "...and remembers you left them")
	var out := ["Use the crowbar on the door", "Leave them behind"]
	_expect(_play(out + ["Door 1 (left)"], CH1), "fail_laundry", "door 1: storage bay, vent, laundry, guards")
	_expect(_play(out + ["Door 2 (middle)"], CH1), "fail_warden", "door 2: the warden's office")
	_expect(_play(out + ["Door 3 (right)"], CH1), "beat:04_yard", "door 3: out to the yard")
	var alone := out + ["Door 3 (right)"]
	var together := ["Use the crowbar on the door", "Take them with you", "Door 3 (right)"]
	_expect(_play(alone + ["Take the motorcycle"], CH1), "ending_solo", "riding off alone: Solo Escape")
	_expect(_play(together + ["Take the motorcycle"], CH1), "ending_allies", "riding off with your cellmate: Escape Allies")
	_expect(_play(alone + ["Climb the fence"], CH1), "fail_climb", "climbing alone: stuck in the razor wire")
	_expect(_play(together + ["Climb the fence"], CH1), "ending_allies", "climbing over with your cellmate: Escape Allies too")
	_expect(_play(alone + ["Slam into the fence as hard as you can"], CH1), "fail_slam", "slamming the fence never works")
	_expect(_play(together + ["Slam into the fence as hard as you can"], CH1), "fail_slam", "...not even with an audience")
	_reset_progress()


func _check_title_and_gallery() -> void:
	_reset_progress()
	Progress.record_fail("fail_vent")
	var title: Control = (load(TITLE) as PackedScene).instantiate()
	add_child(title)
	await get_tree().process_frame
	_expect((title.get_node("%ProgressLabel") as Label).text, "Found 1 / 8", "title shows found count")
	_expect((title.get_node("%ChaptersButton") as Button).visible, false, "no Chapters button with a single chapter")
	(title.get_node("%CollectionButton") as Button).pressed.emit()
	await get_tree().process_frame
	var gallery: Gallery = title.get_node("%Gallery")
	var fails := gallery.find_child("FailsGrid_ch1", true, false) as GridContainer
	_expect(fails.get_child_count(), 6, "gallery shows 6 fail cards")
	var hidden := 0
	for card in fails.get_children():
		if (card.find_child("Title", true, false) as Label).text == "???":
			hidden += 1
	_expect(hidden, 5, "unfound fails show ???")
	(gallery.get_node("%CloseButton") as Button).pressed.emit()
	_expect(gallery.visible, false, "Back closes the gallery")
	(title.get_node("%ResetConfirm") as ConfirmationDialog).confirmed.emit()
	_expect((title.get_node("%ProgressLabel") as Label).text, "Found 0 / 8", "title count updates after reset")
	title.queue_free()


func _check_art() -> void:
	var cell: BeatStage = (load("res://content/ch1/scenes/01_cell.tscn") as PackedScene).instantiate()
	_expect([cell.get_node_or_null("Vent") != null, cell.get_node_or_null("Window/Bars") != null,
			cell.get_node_or_null("Door/Panel") != null], [true, true, true], "the cell has a vent, a barred window and a door")
	_expect(cell.get_node_or_null("Player/HandR/Crowbar") != null, true, "the player holds the crowbar")
	var mate := cell.get_node("Cellmate") as StickFigure
	_expect([mate.hair, mate.pose, mate.is_in_group(&"watcher"), mate.is_in_group(&"player")],
			[StickFigure.Hair.BOB, StickFigure.Pose.SIT_FLOOR, true, false], "the cellmate: bob cut, sitting on the floor, watching")
	_expect(mate.hair_color, Color("26306b"), "with dark blue hair")
	var open_door: BeatStage = (load("res://content/ch1/scenes/02_open_door.tscn") as PackedScene).instantiate()
	var speech := open_door.get_node("Speech")
	_expect([speech.is_in_group(&"speech"), (speech.get_node("Line") as Label).text], [true, "Hey, take me with you!"],
			"the cellmate asks to come along")
	_expect([(load("res://content/ch1/beats/02_open_door.tres") as Beat).intro_anim, open_door.has_anim(&"speak")],
			[&"speak", true], "the bubble pops in as the beat opens")
	open_door.free()
	var hall: BeatStage = (load("res://content/ch1/scenes/03_corridor.tscn") as PackedScene).instantiate()
	_expect([hall.get_node_or_null("Door1/Doorway") != null, hall.get_node_or_null("Door2/Warden") != null,
			hall.get_node_or_null("Door3/Panel") != null], [true, true, true], "the corridor has doors 1, 2 (with the warden) and 3")
	_expect((hall.get_node("Door2/Warden") as CanvasItem).visible, false, "the warden stays hidden until the door opens")
	for anim in [&"door_laundry", &"door_warden", &"door_yard"]:
		_expect(hall.has_anim(anim), true, "corridor can play %s" % anim)
	var yard: BeatStage = (load("res://content/ch1/scenes/04_yard.tscn") as PackedScene).instantiate()
	_expect([yard.get_node_or_null("Motorcycle") != null, yard.get_node_or_null("FenceGate") != null,
			yard.get_tree() == null], [true, true, true], "the yard has a motorcycle and a fence to get past")
	var guards := yard.get_children().filter(func(n: Node) -> bool: return n.is_in_group(&"guard"))
	_expect(guards.map(func(g: StickFigure) -> Array: return [g.visible, g.hat_shape]),
			[[false, StickFigure.HatShape.CAP], [false, StickFigure.HatShape.CAP]], "two guards in caps wait out of sight")
	for anim in [&"motorcycle", &"climb_fence", &"slam_fence"]:
		_expect(yard.has_anim(anim), true, "yard can play %s" % anim)
	yard.free()
	var follower := hall.get_node("Cellmate") as CanvasItem
	GameState.begin_chapter(CH1, {"cellmate": "with"})
	hall.apply_flags(GameState)
	_expect(follower.visible, true, "a cellmate you took is in the corridor with you")
	GameState.begin_chapter(CH1, {"cellmate": "left"})
	hall.apply_flags(GameState)
	_expect(follower.visible, false, "one you left isn't")
	hall.free()
	for anim in [&"vent_lasers", &"window_drop", &"pry_door", &"bring_cellmate", &"leave_cellmate"]:
		_expect(cell.has_anim(anim), true, "cell can play %s" % anim)
	_expect(StoryValidator._scene_has_anim(cell, &"no_such_anim"), false, "unknown animation is reported missing")
	cell.free()
	var missing_art: Array = []
	for path in StoryIndex.build(CH1).beat_paths:
		if (load(path) as Beat).scene == null:
			missing_art.append(path.get_file())
	_expect(missing_art, [], "every beat has art")


func _check_director_art() -> void:
	_reset_progress()
	var director: Control = (load(DIRECTOR) as PackedScene).instantiate()
	director.start_beat = CH1
	add_child(director)
	await get_tree().process_frame
	var stage := director.get_node("%Stage")
	_expect(stage.get_child(stage.get_child_count() - 1).get_node_or_null("Vent") != null, true, "director shows the cell")
	var menu: ChoiceMenu = director.get_node("%ChoiceMenu")
	_expect(_labels(menu), ["Use the crowbar on the vent", "Use the crowbar on the window", "Use the crowbar on the door"],
			"the cell offers the vent, window and door")
	(menu.get_child(2) as Button).pressed.emit()  # door
	(menu.get_child(0) as Button).pressed.emit()  # Continue
	await get_tree().process_frame
	_expect([GameState.current_beat.get_id(), _labels(menu)], ["02_open_door", ["Take them with you", "Leave them behind"]],
			"once the door is open: take your cellmate or leave them")
	(menu.get_child(0) as Button).pressed.emit()  # Take them with you
	(menu.get_child(0) as Button).pressed.emit()  # Continue
	await get_tree().process_frame
	_expect([GameState.current_beat.get_id(), _labels(menu)], ["03_corridor", ["Door 1 (left)", "Door 2 (middle)", "Door 3 (right)"]],
			"then the corridor, with three doors")
	(menu.get_child(2) as Button).pressed.emit()  # Door 3
	(menu.get_child(0) as Button).pressed.emit()  # Continue
	await get_tree().process_frame
	_expect(GameState.current_beat.get_id(), "04_yard", "door 3 leads to the yard")
	_expect(_labels(menu), ["Take the motorcycle", "Climb the fence", "Slam into the fence as hard as you can"],
			"the yard: motorcycle, climb, or slam")
	(menu.get_child(0) as Button).pressed.emit()  # Take the motorcycle
	await get_tree().process_frame
	_expect((director.get_node("%ResultScreen").get_node("%KindLabel") as Label).text, "ENDING", "the motorcycle is an escape")
	(director.get_node("%ResultScreen").get_node("%GoBackButton") as Button).pressed.emit()
	var rewind: RewindMenu = director.get_node("%RewindMenu")
	_expect(rewind.get_node("%List").get_child_count(), 4, "Go back lists the cell, the open door, the corridor and the yard")
	director.rewind_to(0)
	await get_tree().process_frame
	_expect(GameState.current_beat.get_id(), "01_cell", "rewinding returns to the cell")
	director.queue_free()
	await get_tree().process_frame


func _check_endings() -> void:
	var yard := load(YARD) as Beat
	var endings := []
	for choice in yard.choices:
		for o in choice.outcomes:
			if o.kind == Outcome.Kind.ENDING:
				endings.append([choice.label, String(o.result_id), o.ending_scene.instantiate().name if o.ending_scene else "", o.music])
	_expect(endings, [["Take the motorcycle", "ending_allies", &"EscapeAllies", &"escape_allies"],
			["Take the motorcycle", "ending_solo", &"SoloEscape", &"escape_allies"],
			["Climb the fence", "ending_allies", &"RunningAway", &"escape_allies"]],
			"each escape has its own sequence: riding together, riding solo, or running away together")
	for song in Sfx.SONGS:
		var wav := Sfx.get_music(song) as AudioStreamWAV
		_expect([wav != null and wav.data.size() > 100000, wav.loop_mode if wav else -1], [true, AudioStreamWAV.LOOP_FORWARD],
				"song %s synthesizes and loops" % song)

	_reset_progress()
	var director: Control = (load(DIRECTOR) as PackedScene).instantiate()
	add_child(director)
	await get_tree().process_frame
	director.start_chapter(YARD, {"cellmate": "with"})
	(director.get_node("%ChoiceMenu").get_child(0) as Button).pressed.emit()  # Take the motorcycle
	await get_tree().process_frame
	var layer := director.get_node("%EndingLayer") as Control
	var result := director.get_node("%ResultScreen") as Control
	_expect([layer.visible, layer.get_child(0).name if layer.get_child_count() else "", Sfx.current_music],
			[true, &"EscapeAllies", &"escape_allies"], "Escape Allies plays its sequence and music")
	_expect([(result.get_node("Dim") as CanvasItem).visible, result.visible], [false, true], "the card sits over the sequence, undimmed")
	director.rewind_to(0)
	await get_tree().process_frame
	_expect([layer.visible, Sfx.current_music], [false, &""], "going back clears the sequence and stops the music")
	director.start_chapter(YARD, {"cellmate": "left"})
	(director.get_node("%ChoiceMenu").get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	_expect([layer.get_child(layer.get_child_count() - 1).name, Sfx.current_music], [&"SoloEscape", &"escape_allies"],
			"Solo Escape rides off alone to the same music")
	var solo_scene := layer.get_child(layer.get_child_count() - 1)
	_expect([solo_scene.get_node_or_null("Bike/Player") != null, solo_scene.get_node_or_null("Bike/Cellmate") == null], [true, true],
			"just you on the bike")
	director.start_chapter(YARD, {"cellmate": "with"})
	(director.get_node("%ChoiceMenu").get_child(1) as Button).pressed.emit()  # Climb the fence
	await get_tree().process_frame
	var run_scene := layer.get_child(layer.get_child_count() - 1)
	_expect([run_scene.name, (run_scene.get_node("Runners") as Motion).mode, run_scene.get_node("Runners").get_child_count()],
			[&"RunningAway", Motion.Mode.STRIDE, 2], "climbing over together ends with the two of you running away")
	director.queue_free()
	await get_tree().process_frame
	Sfx.stop_music()


func _check_customize() -> void:
	var saved := [Appearance.hat_shape, Appearance.hat_color]
	_expect([Appearance.DEFAULT_COLOR, StickFigure.HatShape.BEANIE == Appearance.hat_shape or not Appearance.persist],
			[Color("e07b39"), true], "default look: orange beanie")
	var title: Control = (load(TITLE) as PackedScene).instantiate()
	add_child(title)
	await get_tree().process_frame
	(title.get_node("%CustomizeButton") as Button).pressed.emit()
	var screen: CustomizeScreen = title.get_node("%Customize")
	(screen.find_child("Shape3", true, false) as Button).pressed.emit()
	(screen.find_child("Color2", true, false) as Button).pressed.emit()
	var cell: BeatStage = (load("res://content/ch1/scenes/01_cell.tscn") as PackedScene).instantiate()
	add_child(cell)
	var player := cell.get_node("Player") as StickFigure
	_expect([player.hat_shape, player.hat_color], [StickFigure.HatShape.TOP_HAT, Appearance.COLORS[2]],
			"the player in the story wears the chosen hat")
	_expect(player.jumpsuit_color, Color("e07b39"), "and the prison jumpsuit")
	cell.queue_free()
	var modal: ColorModal = screen.get_node("%ColorModal")
	(screen.get_node("%CustomColor") as Button).pressed.emit()
	_expect([modal.visible, (modal.get_node("%Picker") as ColorPicker).sampler_visible], [true, false], "custom color card has no eyedropper")
	(modal.get_node("%CancelButton") as Button).pressed.emit()
	Appearance.set_hat_shape(saved[0])
	Appearance.set_hat_color(saved[1])
	title.queue_free()
	await get_tree().process_frame


## Plays choice labels from the start without UI. Returns the fail/ending id,
## "beat:<id>" if the path stops mid-story, or "hidden: <label>".
## "(continue)" after an ending carries on into the next chapter.
func _play(labels: Array, start := START, flags := {}) -> String:
	GameState.reset()
	GameState.begin_chapter(start, flags)
	var beat := load(start) as Beat
	var i := -1
	for label in labels:
		i += 1
		if label == "(continue)":
			continue
		var choice: Choice = null
		for c in beat.choices:
			if c.label == label and GameState.evaluate(c.condition):
				choice = c
		if choice == null:
			return "hidden: " + label
		var outcome := GameState.pick_outcome(choice)
		GameState.apply_effects(outcome.effects)
		match outcome.kind:
			Outcome.Kind.NEXT:
				beat = outcome.load_next_beat()
			Outcome.Kind.FAIL:
				Progress.record_fail(String(outcome.result_id))
				return String(outcome.result_id)
			Outcome.Kind.ENDING:
				Progress.record_ending(String(outcome.result_id))
				if i + 1 < labels.size() and labels[i + 1] == "(continue)" and not outcome.next_beat.is_empty():
					beat = outcome.load_next_beat()
				else:
					return String(outcome.result_id)
	return "beat:" + beat.get_id()


func _reset_progress() -> void:
	Progress.fails_seen.clear()
	Progress.endings_seen.clear()


func _expect(actual: Variant, expected: Variant, name: String) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("  ok    %s" % name)
	else:
		_failures += 1
		print("  FAIL  %s: expected %s, got %s" % [name, expected, actual])
