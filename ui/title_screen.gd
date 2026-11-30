extends Control
## Main menu: continue the autosaved run, play, pick a chapter, open the collection,
## customize the player, reset saved progress, toggle sound, quit.

const GAME_SCENE := "res://core/director.tscn"

@onready var _title: Label = %GameTitle
@onready var _progress: Label = %ProgressLabel
@onready var _continue: Button = %ContinueButton
@onready var _play: Button = %PlayButton
@onready var _chapters_button: Button = %ChaptersButton
@onready var _collection: Button = %CollectionButton
@onready var _reset: Button = %ResetButton
@onready var _sound: Button = %SoundButton
@onready var _quit: Button = %QuitButton
@onready var _confirm: ConfirmationDialog = %ResetConfirm
@onready var _gallery: Gallery = %Gallery
@onready var _customize_button: Button = %CustomizeButton
@onready var _customize: CustomizeScreen = %Customize
@onready var _chapter_menu: ChapterMenu = %ChapterMenu

var _index: StoryIndex


func _ready() -> void:
	_index = StoryIndex.build()
	_title.text = ProjectSettings.get_setting("application/config/name", "")
	_continue.pressed.connect(func() -> void:
		GameState.pending_start = {"resume": true}
		Transition.change_scene(GAME_SCENE))
	_play.pressed.connect(func() -> void:
		GameState.pending_start = {}
		Transition.change_scene(GAME_SCENE))
	_chapters_button.pressed.connect(func() -> void: _chapter_menu.open(_index))
	_chapter_menu.closed.connect(_chapters_button.grab_focus)
	_chapter_menu.start_requested.connect(func(path: String, flags: Dictionary) -> void:
		GameState.pending_start = {"path": path, "flags": flags}
		Transition.change_scene(GAME_SCENE))
	_chapters_button.visible = StoryIndex.all_chapters().size() > 1
	_collection.pressed.connect(func() -> void: _gallery.open(_index))
	_reset.pressed.connect(_confirm.popup_centered)
	_confirm.confirmed.connect(_on_reset_confirmed)
	_sound.pressed.connect(func() -> void: Sfx.set_muted(not Sfx.muted))
	Sfx.muted_changed.connect(_update_sound_label.unbind(1))
	_update_sound_label()
	_quit.pressed.connect(get_tree().quit)
	_quit.visible = not OS.has_feature("web")
	_gallery.closed.connect(_collection.grab_focus)
	_customize_button.pressed.connect(_customize.open)
	_customize.closed.connect(_customize_button.grab_focus)
	_refresh()
	_refresh_continue()
	(_continue if _continue.visible else _play).grab_focus.call_deferred()


func _refresh() -> void:
	var found := _index.found_count(Outcome.Kind.ENDING, Progress.endings_seen) \
			+ _index.found_count(Outcome.Kind.FAIL, Progress.fails_seen)
	_progress.text = "Found %d / %d" % [found, _index.entries.size()]
	_reset.disabled = Progress.fails_seen.is_empty() and Progress.endings_seen.is_empty()


func _on_reset_confirmed() -> void:
	Progress.clear()
	_refresh()
	_play.grab_focus()


func _update_sound_label() -> void:
	_sound.text = "Sound: Off" if Sfx.muted else "Sound: On"


## Shows Continue (with where you'll resume) when there's an autosaved run.
func _refresh_continue() -> void:
	var info := GameState.saved_run_info()
	_continue.visible = not info.is_empty()
	_play.text = "New game" if _continue.visible else "Play"
	if info.is_empty():
		return
	var beat: Beat = info.beat
	var chapter: Chapter = _index.chapter_of(info.chapter_start)
	var where := beat.title if not beat.title.is_empty() else beat.get_id()
	if chapter and _index.chapters.size() > 1:
		where = "Ch. %d, %s" % [chapter.number, where]
	_continue.text = "Continue: %s" % where
