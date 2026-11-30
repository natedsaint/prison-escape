# Mistaken Identity

You're in prison for something someone with your face did. Click your way out.
A choose-your-path comedy built on the engine from *Choice Game* (the wizard's
apprentice game). Godot 4.7 (standard editor, not .NET), GDScript.

## How it works

The story is data. Each **Beat** (`core/beat.gd`) is one decision moment with a
list of **Choices**; each Choice has one or more **Outcomes**. The
**Director** (`core/director.tscn`) plays them. The game opens on the title
screen (`ui/title_screen.tscn`), which has Play, Chapters, Collection, Reset progress and Sound.

The story is split into **Chapters** (`core/chapter.gd`), listed in order in
**Project Settings → game/story/chapters**. A new game starts at the first
chapter's `start_beat`.

| Where state lives | What it does |
|---|---|
| `FlagLogic` | The rules for conditions and effects. The game and the run simulator both use it, so they can't disagree. |
| `GameState` autoload | Flags for this run. Outcome `effects` write them; `condition` strings read them. Also keeps the chapter's history (for Retry and Go back) and autosaves the run to `user://run.json`. |
| `Progress` autoload | Fails and endings found across all runs, plus the flags carried into each later chapter (for the chapter menu). Saved to `user://progress.json`. |
| `Sfx` autoload | Sound effects and looping music, synthesized in code (no audio files needed). Mute is saved to `user://settings.cfg`. |
| `Transition` autoload | The ink iris wipe between beats and screens. |
| `Appearance` autoload | The player's look (hat shape and color), saved to `user://settings.cfg`. |
| `Fx` | Pacing (text speed, wipe and pop timings) and `Fx.instant`, which skips all of it (tests, headless). |
| `StoryIndex` | Walks the whole story from the start beat, lists every fail and ending, and works out which chapter each belongs to. Used by the collection, chapter menu, debug panel and "found X / Y" counts. |

### Chapters
- **How a chapter continues.** An ENDING outcome whose `next_beat` is set leads into the next chapter.
  - The result card shows **Continue to Chapter N**.
  - The run keeps every flag, so later chapters can read what happened: `flag('ch1') == 'honest'`, `has('broom')`.
  - Chapter 1's endings record how it went with an effect like `{"ch1": "cover"}`.
- **After a fail or ending:**
  - **Retry** (fails only) returns to the beat you failed at.
  - **Go back…** lists every beat you've passed through this chapter, newest first, with what you picked at each, and rewinds to any of them with the flags exactly as they were then.
  - The oldest entry is the chapter start, so it also covers "start over".
  - This is how players get out of a doomed spot without replaying the whole chapter. `GameState.history` keeps the list.
- **The Chapters menu** on the title screen lists every chapter.
  - Each later chapter has one entry per ending the player has continued from, so you can replay it with exactly those flags.
  - A chapter nobody has reached yet shows as locked.
- **The chapter title card** shows when a chapter starts. Click to skip it.
- **`Beat.text_if`** swaps a beat's narration by condition, e.g. `{"flag('ch1') == 'cover'": "Grizelda is here, glaring..."}`.
  - The first condition that passes wins; otherwise `text` is used.
  - It's the simplest way to show an earlier choice paying off.

To add a chapter:
1. Make `content/chN/chapter.tres` (**New Resource → Chapter**) with its number, title and `start_beat`.
2. Add it to `game/story/chapters`.
3. Point the previous chapter's endings at the new start beat with `next_beat`.

### Continue
The run autosaves to `user://run.json` every time you enter a beat. When there's
a save, the title screen shows **Continue: Ch. 2, The Pepper Stall** (or wherever
you are), and Play becomes **New game**.
- **Continue** resumes at the start of that beat, with the flags you had on
  entering it and the full Go back history.
- **New game** starts over and replaces the save.
- **Reaching a final ending** (one that doesn't lead into another chapter)
  clears the save.
- **A save that points at a beat file that's since been renamed or removed** is
  ignored rather than crashing.

### Customize
**Customize** on the title screen lets the player pick their hat. The
default is a prison-orange beanie; the shapes are pointy, wide brim, floppy, top
hat, beanie or cap, in any color, with a live preview. There are nine swatches, and **Custom…** opens a paper-card color picker
(`ui/color_modal.tscn`). It has no screen eyedropper, so macOS never asks for
screen-recording permission.
- **Where it's stored:** the `Appearance` autoload saves it to `user://settings.cfg`.
- **Where it shows:** every `StickFigure` in the `player` group wears it,
  in the story, on the title screen and in the preview, and updates as soon as
  it changes.
- **Other characters:** guards and other prisoners aren't in that group, so
  they keep their own hats.
- **For your own scenes:** `StickFigure.hat_shape` sets the hat shape on any figure.

### Collection
Every fail and ending reachable from the start beat gets a card in the
collection, grouped by chapter. Unfound ones show `???` and the beat title as a hint, so give
every beat a `title` and every fail/ending a `result_title`. The validator warns
if a `result_title` is missing.

### Conditions
Condition strings use Godot's `Expression` with these helpers:

```
has('spoon')                      flag is set/truthy
count('alarm') >= 1               counter value
flag('mood') == 'angry'           raw value
seen('fail_sneak')                fail/ending found on any run
```
Combine with `and`, `or`, `not`.

- **Choice.condition**: hides the choice unless it passes.
- **Outcome.condition**: a choice tries its outcomes in order and uses the first one that passes. Leave the last one empty as the fallback.

### Effects
`{"spoon": true}` sets a flag. `{"alarm": "+1"}` / `"-1"` changes a counter.

## Adding content
1. In the FileSystem dock, right-click → **New Resource… → Beat**. Save it under `content/`.
2. Add Choices and Outcomes in the Inspector. For a NEXT outcome, set `next_beat` to another beat's file.
3. Art: assign a scene to `scene` (see **Art and animation** below). Without one,
   the stage shows the beat's title on its `placeholder_color`.
4. Check it: open `tools/validate_story.gd` and use **File → Run**.

## Art and animation
The look is hand-drawn ink on paper: lines wobble and "boil" (redraw a few
times a second). Everything is drawn in code, so no image files are needed yet.

- **Building blocks** (`core/art/`, all visible in the editor):
  - `InkShape` for props (line, ellipse, rect, polygon)
  - `StickFigure`: posable, with `pose` presets (including `SIT_FLOOR`) plus
    keyable angles, faces, hats, `hair` (a bob cut, any `hair_color`), beard, robe
    and `jumpsuit_color` (the player's prison orange)
  - `CatFigure`: a cat, left over from the wizard game, with `size_scale`, mood and more
  - `Ink` holds the palette.
- **A beat's scene** has a `BeatStage` root (1200×400, drawn behind the text).
  Put the protagonist in the `player` group (reactions and Customize find them there).
  Figures in the `watcher` group turn to face the player and react to outcomes.
- **Props that depend on flags:** give any node a `show_if` metadata condition, e.g. `not has('fish')`.
  - The game re-checks these when you enter a beat, after each outcome's animation, and when you edit flags in the debug panel.
  - For example, an item can leave a shelf and appear in the player's hand once a flag is set.
  - Children of a `StickFigure` named `HandL` / `HandR` follow its hands.
- **Animations:** `Outcome.anim` and `Beat.intro_anim` are looked up first on the
  scene's `AnimationPlayer`, then in BeatStage's built-in reactions. The prison
  ones are `vent_lasers`, `window_drop`, `pry_door`, `bring_cellmate` and
  `leave_cellmate`, `door_laundry`, `door_warden`, `door_yard`, `motorcycle`,
  `climb_fence` and `slam_fence` (guards in the `guard` group come out for the
  last two), plus `speak`, which pops in every node in the `speech` group
  (use it as a beat's `intro_anim`). The first three act on scene nodes
  named `Vent`, `Window` (with `Bars`) and `Door` (with a hinged `Panel`).
  General ones include `intro`, `walk_off`, `walk_off_alone`, `hop`, `flee`,
  `launch`, `squash`, `startle`, `sweat`, `burn`, `slip`, `cheer`, `busted` and
  `crash`. Wizard-game reactions (cats, lanterns, wizards) are still there to reuse
  or delete.
  - A hand-made animation with the same name overrides the built-in one.
  - The validator warns about an animation name that matches neither.
- **Pacing:** each beat opens with an iris wipe, then the intro animation and a typewriter reveal of the text.
  - Choices pop in once both finish.
  - Clicking the stage, or pressing Enter or Space, skips the reveal and the animation.
  - Fails and endings drop in a result card with a stamp and a sound.
  - The timings are constants in `core/fx.gd`.
- **Theme:** `ui/theme/main_theme.tres` is the project theme (Project Settings →
  GUI → Theme). The debug panel uses its own dark `debug_theme.tres`. It uses
  Godot's default font; to change it, set a font on the main theme.
- **Sound:** to replace a built-in sound, drop a file with the same name into
  `res://audio/sfx/` (`.ogg`, `.wav` or `.mp3`). The names are:
  `click hover pop whoosh fail ending new poof thud zap meow boing splash crash`.

### Ending sequences
An outcome can set `ending_scene` (and `music`) in its Fail / Ending group,
like Henry Stickmin's chapter endings.
- **How it plays:** the outcome's animation plays, then the screen wipes to
  that scene, a full-screen looping animation with an `EndingScene` root
  (1280x720). The result card sits in the lower half over it, without dimming.
  Keep the action in roughly the top 350px.
- **Motion nodes** make backgrounds move without any animation keys:
  - `SCROLL` slides layers past and wraps them (roads, fence posts, hills).
  - `SPIN` turns things (wheel spokes).
  - `BOB` and `SWAY` add gentle movement.
  - `STRIDE` makes the StickFigures inside it run in place.
- **Music:** `music` names a song for `Sfx.play_music()`. It loops until you go
  back, retry or leave. Songs are synthesized (`_song_*` in `autoload/sfx.gd`)
  and built on a background thread when you enter a beat that can end with
  them. To replace one, drop `res://audio/music/<name>.ogg` (or `.wav`) in.
- **Chapter 1's sequences** all play `escape_allies`, a bright driving tune in C major:
  - **Escape Allies by motorcycle** (`content/ch1/endings/escape_allies.tscn`):
    you and your cellmate riding into the sunset.
  - **Escape Allies over the fence** (`running_away.tscn`): the two of you
    running away across the fields (`Motion` STRIDE makes figures run in place
    while the layers scroll).
  - **Solo Escape** (`solo_escape.tscn`): the same sunset ride, just you.

## Story tools
| Tool | What it does |
|---|---|
| `tools/validate_story.gd` (editor, File → Run) | Reports dead ends, broken links, bad conditions, flags read but never set, `seen()` ids that don't exist, missing titles and unreachable beats. Then it **simulates every possible run** (StoryExplorer) to catch problems that only show up when choices interact: fails or endings nobody can reach, soft-locks, and clicks where no outcome applies. |
| `tools/export_story_graph.gd` (editor, File → Run) | Writes `docs/story_graph.html` (open in a browser), `.md` (Mermaid) and `.dot` (Graphviz). Boxes are beats, red is a fail, green is an ending; dashed arrows have conditions. |
| `tools/story_cli.gd` (command line) | Both of the above without opening the editor. |

```
godot --headless --path . --script res://tools/story_cli.gd -- validate
godot --headless --path . --script res://tools/story_cli.gd -- graph
godot --headless --path . --script res://tools/story_cli.gd -- routes
```
`routes` prints the shortest choice sequence to every fail and ending, and the
run it can first happen on: run 2 means it needs something found on an earlier
run. Routes into later chapters go through `(continue)` after an ending, and the
simulator carries the flags across, just like the game. With no command after `--`, it runs validate and graph. It exits with code 1 if validation finds errors.

`routes` ends with **doomed spots**: choices after which every path fails, even for
a player who has unlocked everything (say, leaving a tool behind that a later
escape needs). Dead ends like this are often the point of the game, so they're
listed for you to review, not flagged as errors. Each one shows the flags that
cause it and a way to get there.

### Debug panel (F1, debug builds only)
- See every flag the story uses and edit it: checkbox for true/false, number box for counters, text box otherwise. Unset flags are dimmed. The visible choices update right away.
- Jump to any beat.
- **Unlock all** marks every fail and ending as found (to test `seen()` options); **Clear** forgets them.
- Restart the run.

## Content
- **Chapter 1, "Breakout"** (`content/ch1/`): escape the prison.
  - **The Cell** (`01_cell`): you've opened the air vent and found a crowbar.
    Use it on:
    - **the vent**: fail, "Laser Show" (the laser defense system burns you to ashes)
    - **the window**: fail, "Third Floor" (you squeeze out and hit the ground hard)
    - **the door**: it opens
  - **Your cellmate** sits on the floor of the cell: dark blue bob cut, and
    watches everything (`watcher` group: they turn to follow you
    and react to what happens).
  - Choosing the door pries it open; you stay in the cell.
  - **The Open Door** (`02_open_door`): your cellmate speaks for the first time,
    in a speech bubble: "Hey, take me with you!" Take them with you or leave them
    behind; either way you go out through the doorway. Sets `cellmate` to `with`
    or `left`.
  - **The Corridor** (`03_corridor`): three numbered doors. Your cellmate is
    there if you brought them, and the text changes to match.
    - **Door 1 (left)**: fail, "Laundry Day". A storage bay, a vent, a chute into
      the laundry, and guards. All heard from the corridor.
    - **Door 2 (middle)**: fail, "The Warden". The warden pulls a gun and you drop
      face down, hands behind your back.
    - **Door 3 (right)**: out to the yard (your cellmate follows you through).
  - **The Yard** (`04_yard`): a fence topped with razor wire, a watchtower and
    a motorcycle with the keys in it. Everything happens at the fence section on
    the right (`FenceGate`).
    - **Take the motorcycle**: an escape, alone or with your cellmate riding on
      the back. The text and the art match.
    - **Climb the fence**: alone it's a fail ("Stuck", in the razor wire); with
      your cellmate it's an escape (they boost you, you pull them up).
    - **Slam into the fence as hard as you can**: fail, "Brute Force". Four
      slams, out cold, and the guards come. Your cellmate, if there, watches in
      disbelief.
  - **Two endings, by who you escaped with:**
    - **Escape Allies**: you got out with your cellmate (motorcycle or over the wire).
    - **Solo Escape**: you got out alone (motorcycle).
  - Both endings are final for now. They'll lead into chapter 2 once it exists
    (give each one a `next_beat`), carrying the `cellmate` flag.
- **Demo** (`content/demo/beats/`): the 3-beat jailbreak. The engine tests use it,
  so it stays small and stable.

## Testing
```
godot --headless --path . res://tools/smoke_test.tscn
```
Plays every demo path (the engine tests), checks the story graph, drives the
Director UI, and checks the prison content: each crowbar choice, the cell art and
its animations, Go back, Continue, Customize and the collection. It runs with `Fx.instant` on, so no animations or waits.
Exit code 0 means it passed. Your save file isn't touched.

## Exporting
Presets for **macOS, Windows, Linux and Web** are in `export_presets.cfg` (now
tracked; it holds no secrets). Builds go to `build/` (ignored).

```bash
tools/export.sh            # validates the story, then builds every preset
tools/export.sh Web        # just one
```

- **Templates:** install them once per Godot version, from the editor you export
  with: Editor → Manage Export Templates → Download and Install. Templates must
  match the editor version exactly (e.g. 4.7.2).
- **Editor:** `tools/export.sh` uses the standard editor at `/Applications/Godot.app`.
  Set `GODOT=/path/to/Godot` to use another one. The .NET editor can't export to
  Web, so with it the script builds only the three desktop platforms.
- **Web** is single-threaded (`variant/thread_support=false`), so it needs no
  special server headers and runs on itch.io or any static host. Progress saves
  to the browser's storage. The Quit button is hidden there.
- **macOS** builds are signed ad-hoc with Apple's `codesign`
  (`codesign/codesign=3`, identity `-`). Godot's built-in signer produced
  entitlements that this macOS rejects, so the app was killed on launch (exit 137).
  Builds are ad-hoc signed only. Set a real bundle identifier
  (`com.example.mistakenidentity` is a placeholder) and Developer ID signing and
  notarization before you distribute. Otherwise players have to right-click → Open.
- **Windows** skips editing the .exe icon and metadata (`application/modify_resources=false`),
  because that needs `rcedit`.
- `tools/` and the demo story are left out of builds.

### Web build on GitHub Pages
`.github/workflows/pages.yml` publishes the Web build to
`https://<your-user>.github.io/<repo-name>/` on every push to `main`. You can
also run it by hand from the Actions tab.
- **Each run:** downloads Godot and only the Web export templates (cached after
  the first run), runs the headless tests and the story check, exports Web and
  deploys it. If a test or the story check fails, the live site keeps its
  previous version.
- **One-time setup:** push this to a GitHub repo, then Settings → Pages →
  Source: **GitHub Actions**.
- **Upgrading Godot:** change `GODOT_VERSION` in the workflow to match your editor.
- Universal (Apple Silicon) macOS builds need **Import ETC2 ASTC** turned on
  (Project Settings → Rendering → Textures → VRAM Compression). It's already on.
- The icon (`icon.png`) is the player behind bars, drawn with the game's own art code. It's also the splash image.

## In-game keys
- `1`–`9` pick a choice.
- Click the stage, or press `Enter`/`Space`, to skip the text reveal and the animation.
- `F1` toggles the debug panel (debug builds only).
- `Esc` or the **Menu** button (top-right) goes back to the title screen. Your place is saved, so **Continue** there picks up where you left off. `Esc` also closes the collection and the chapter and Go back menus.
