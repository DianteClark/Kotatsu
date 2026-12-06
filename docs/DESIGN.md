# Kotatsu design notes

The living plan. Update it whenever a decision is made, so any contributor (or a fresh AI session) can pick up
exactly where things left off.

## Vision

A small, cozy, **all-in-one** game workshop on top of LÖVE: every area should feel like the best tool for that
job (VS Code-like code, Aseprite-like sprites, Tiled-like maps, a beginner-friendly piano roll), all in one
window, offline, lightweight, and 100% free (MIT).

## Decisions so far

| Topic | Decision |
|---|---|
| Engine underneath | LÖVE 11.5 (LuaJIT). Bundled into release builds, so users never install it |
| Language | Lua 5.1 + `+=`-style compound assignment and `!=`. A preprocessor rewrites them without changing line numbers |
| API style | PICO-8 / Picotron-like names (`btn`, `spr`, `print(s, x, y, c)`, angles in turns) so existing knowledge transfers |
| Default screen | 480×270, per-project setting |
| Default palette | 32 colours: 0–15 = PICO-8, 16–31 = PICO-8's extra shades |
| Game fonts | Default: Monogram by datagoblin (CC0; 5×7 letters + 2 rows for tails, 6px advance, 11px lines; replaced Spleen 5×8 in 0.12.1 for a cleaner look). `font("small")`: original 3×5 |
| Editor fonts | DejaVu Sans / Sans Mono (bundled, Bitstream Vera license) |
| Project format | Plain folders of readable files: `project.json`, `main.lua`, `sprites.png`… (Git-friendly) |
| Limits | Optional and per-area (e.g. PICO-8 token limit on code only). Budget meter always visible |
| Templates | Not built in. Community-shared, plus full-loop examples in the guide |
| Radio | Dropped |
| Map format | `map.json`: width, height, layers[{name, tiles}] (flat, row by row, 0 = empty). 128×64 tiles by default |
| Sprite flags | `sprites.json`: { flags = { [n] = bits } }, 8 flags per sprite like PICO-8 |
| Sheet | `sprites.png`, 256×256, cells of `sprite_size` (16). Sprite 0 is the empty map tile |
| Saving | Explicit (Ctrl+S) plus automatic on Play, Home and quit |
| Indentation | 2 spaces; tabs become spaces when a file is opened |
| Animations | Named runs of consecutive sprites in sprites.json (`start`, `frames`, `speed` in game frames). Optional `step`, `w`, `h` for multi-cell frames (from Aseprite imports) |
| Aseprite import | Our own reader (lib/aseprite.lua): visible normal layers flattened (hidden groups hide children), raw/zlib/linked cels, RGBA/grey/indexed. Tilemap cels and blend modes other than normal are ignored. Colours snap to the 32-colour palette. Tags → animations |
| Import placement | Selected sprite if that space is empty, else the first empty space that fits. Never paints over drawings unless re-importing a linked file into its own spot |
| Art links | project.json `art_links`: [{ path (absolute), at, hash (md5) }]. Checked once a second while the Sprites tab is open |
| Scripts | Any .lua file in the project (folders allowed). `include(path)` runs one in the game's world (Picotron name). Game chunks are named `game/<path>` so errors are never confused with Kotatsu's own files. Token limit counts all scripts |
| Updates | Fused builds run boot.lua first: if `updates/current.txt` names a newer `kotatsu-<v>.love` in the save folder, it's mounted in front of the built-in code and its main.lua runs. `updates/booting` + an error-handler wrapper roll back a version that fails before the home screen. Downloads in a love.thread: urlmon (FFI) on Windows (no console window), curl elsewhere. Checked at most once a day; can be turned off. Only the Kotatsu .love updates; LÖVE itself changes only with a full download |
| Themes | ui/theme.lua THEMES: every theme fills the same named colours (incl. code colours). Applied in place so cached colour tables follow. Saved in settings.json |
| Window sizes | Minimum 960×560. Every screen checked at 960×560 and 1920×1080 (tests/ktour.sh). Buttons and text boxes clip/shorten their text |
| Command palette | Ctrl+Shift+P (F1 was moved to the guide in 0.12, since F1 means "help" in most apps). Commands are workspace actions plus every editor shortcut (replayed as fake key presses so nothing is duplicated). `:N` = go to line, `@` = functions |
| Auto-tiling | 4-bit neighbour mask (N1 E2 S4 W8) over 16 consecutive tiles; terrains listed in map.json |
| Objects | map.json `objects`: { x, y (pixels, tile-snapped), type }. `objects()` returns copies |
| Limits | Only the code token limit for now (per project). Other areas stay unlimited, as the owner asked |
| Code-free | project.json `mode = "events"`; events.json holds the rules; main.lua is regenerated on save/open and read-only in the Code tab until "Switch to code" |
| Export | `.love` zip: runtime/ + lib/json + game/ + a small boot main.lua/conf.lua. Fusing documented in docs/EXPORT.md |
| Music | music.json: bpm, patterns {s, p, l, i}, song order. Rendered to one looping buffer when `music()` is called |
| Sound | Synthesized at runtime from note data (22050 Hz mono). sfx.json stores 64 slots × 32 notes {pitch, wave, volume, effect}, speed in 1/120 s like PICO-8. Sound quality needs human ears to judge |
| License | MIT. Donations maybe later; never paywalled features |
| Tidy UI rules | Editors must work at 560 units wide (EDITOR_MIN); the game beside them shrinks first, then the guide floats (ui.cover blocks the mouse underneath). Rows of controls use ui.flow (wrap, never overflow). Side panels use ui/panel.lua (fold, resize, scroll, remembered sections in settings.json `panels`). Icons are drawn in code (ui/icons.lua) and always have a tip |
| Clutter checker | `love . --audit` (tests/audit.lua): every screen at 960x560, 1280x720, 1920x1080; widgets record their rects (ui.note) and overlaps / off-screen / cut labels are reported. Runs in CI |
| Windows exe refresh | Releases include kotatsu-windows-base.exe (LÖVE + Kotatsu's icon). After an in-app update, Kotatsu writes base + kotatsu.love as Kotatsu.exe.new; on quit, a hidden batch file waits for the exe to be free and swaps it in (PhysFS keeps the running exe open without share-delete, so renaming it in place isn't possible) |
| Big sprites | sprites.json `sizes` = { "n": [w, h] } for the block's top-left cell; the editor's canvas covers the block (Sprite:ew/eh); spr(n) without w, h draws the block |
| Palette presets | runtime/palette.lua PRESETS map each of the 32 default colours to the nearest preset shade by brightness, so colour numbers keep meaning; Sprite:apply_colors repaints pixels by colour number |
| Debug view | Player:draw_debug draws painted collision and a labelled box for every global table (or table in a global list) with numeric x and y |
| Scenes | Scene "main" is map.json; others are scenes/<name>.json (same format). Runtime caches loaded scenes in player.maps; scene(name) swaps player.map. Doors are objects with `to`; use_door arrives at the door whose `to` is the scene you came from, and locks until you step off |
| Collision | map.json `collision`: one number per cell (0 none, 1 solid, 2 platform, 3 ladder, 4 hazard), saved only when something is painted. Painted in the Map tab as a pseudo-layer (layer = "coll"). Runtime: move/touching/is_solid in runtime/helpers.lua; with nothing painted, flag 0 = solid |
| In-app guide | app/guide.lua parses docs/GUIDE.md (shipped inside the .love) into chapters of blocks; app/guide_panel.lua draws them with its own word wrap (bold, `code`, links). Emoji are swapped for symbols the UI font has |
| Lessons | app/lessons.lua: each lesson is a new project with starter code and steps. A step's check runs a fresh Player headless for N frames with pretend button presses (Input.fake) and reads variables / counts screen colours. Every answer is tested to pass its step and all earlier ones |
| Shortcuts | app/keys.lua: actions with default combos ("ctrl+shift+f5"); changes in settings.json `keys`. Editor keys (Ctrl+Z…) and plain typing keys can't be taken |
| Readable text | settings.json `readable`; theme.font uses Atkinson Hyperlegible (+ Mono, a 400-weight instance made from the variable font; OFL, no reserved names) with DejaVu as fallback for symbols |
| Thumbnails | thumb.png in the project folder, written by Workspace:stop when the game ran >30 frames with no error; left out of exports. Example pictures come from `love . --make-thumbs` |
| Jam ideas | theme + twist + limit lists in app/guide.lua; project.json `jam = { theme, twist, limit, ends }` shows a countdown in the status bar |
| Time machine | history/<project id>/<time>-<reason>.zip in the save folder; newest 40 kept; restoring snapshots the current state first |
| Web export | love.js 11.4.1 (MIT) downloaded once from the npm registry into web-runtime/, unpacked in Lua (gzip + tar). The game is a .love built for "11.4". Runtime never reads a missing file (love.js errors on it) |

- **Learn (0.13):** lessons are grouped into courses and ranks (app/learn/courses.lua; one file per course).
  A step can give `add` instead of a whole `answer`: the answer is the starter plus every `add` so far, so
  answers can't drift apart. Checks use `c.call(name, ...)` (call one of the learner's functions) and
  `c.world(frames)` (the game's variables after a while). The test suite proves every starter fails step 1
  and every answer passes its own step and all earlier ones.
- **Run in the guide (0.13):** examples run in a throwaway `guide-run/` folder with a copy of the current
  project's assets, never in the project itself. A block is runnable if it has `_draw` or top-level drawing
  calls; ```` ```lua snippet ```` marks a fragment of a bigger game (no Run). A test runs every runnable example.

- **Names (0.13):** one `names.json` per project ({ sprites, sfx, music } name -> number), so no editor's file
  format changes. The runtime resolves names in spr/sfx/music/fget/fset/mset; automatic names
  (`sprite_12`) always work. Library renames rewrite string arguments only inside the matching calls.
- **Packs (0.13):** a `.kpack` is a zip (pack.json + one PNG per sprite), read by mounting it. Imports go into
  free slots (sprite 0 stays empty), carry names (made unique), and touch every sprite layer file.
  Library edits snapshot the project to the time machine first.

## Architecture

```
main.lua / conf.lua     app entry point, screen routing, --test / --example flags
app/home.lua            home screen (new / open / recent / examples)
app/workspace.lua       tabs + play/stop + status bar
app/projects.lua        creating, loading, listing projects
app/editors/code.lua    the code editor
app/editors/sprite.lua  the sprite editor
app/editors/map.lua     the map editor
app/editors/sfx.lua     the sound effects editor
app/editors/music.lua   the music piano roll
app/editors/events.lua  the code-free Events tab
app/events.lua          events.json model + Lua generator
app/export.lua          .love export
app/api_docs.lua        help text for autocomplete and hover
runtime/lexer.lua       lossless Lua tokenizer (used by preprocessor, highlighter, token counter)
runtime/preprocess.lua  += / != rewriting, PICO-8-style token count
runtime/api.lua         every function games can call (sandboxed env per run)
runtime/player.lua      runs a project: fixed 60 fps, canvas, error capture
runtime/input.lua       btn/btnp (keyboard + gamepad)
runtime/palette.lua     colours
runtime/font.lua        game fonts (Monogram default, 3x5 small)
runtime/assets.lua      load/save sprites.png, sprites.json, map.json (shared by games and editors)
runtime/audio.lua       sound effect synth
runtime/music.lua       music renderer and instruments
ui/                     immediate-mode UI kit + theme
lib/json.lua            JSON
tests/                  run with `love . --test`
examples/               bundled example projects (copied into the user's projects when opened)
```

The runtime knows nothing about the editors, so it can later be exported on its own as a standalone game.

## Milestones

0. **Foundation** ✅: UI kit, home screen, project format, runtime, play/stop, live reload, friendly errors
1. **First usable version** ✅: in-app code editor, sprite editor, map editor, `map/mget/mset/fget/fset`, Spleen font
2. **Sprites & maps grow up** ✅: animations + onion skin, map layers, terrain auto-tiling, objects; code limit
   toggle + budget meter. *Moved to a later milestone:* sprite **layers** (drawing layers inside a sprite) and
   `.aseprite` import, since both need a richer sprite file format than one PNG.
3. **SFX editor** ✅: pitch bars, volume, 6 waves, 5 effects, presets, built-in synth (runtime/audio.lua)
4. **Music** ✅: piano roll, 16 patterns × 32 steps, song order, 7 instruments (runtime/music.lua)
5. **Code editor grows up + export** ✅: autocomplete, hover help, find; `.love` export (runtime only).
   *Later:* command palette, multi-cursor, one-click standalone apps (needs LÖVE binaries in release builds),
   Android export.
6. **Code-free mode** ✅: Events tab (player setup, object looks, WHEN → DO rules) → generated, commented main.lua.
   *Later:* more triggers/actions (timers, enemies, doors to other maps), community templates.
7. **The ultimate guide** ✅: docs/GUIDE.md

## Next ideas (after the first 7 milestones)

- ✅ `.aseprite` import with live link (layers are flattened; editing layers inside Kotatsu is still an idea)
- ✅ Command palette. Still to do: multi-cursor, more code-editor polish
- ✅ Release builds of Kotatsu itself (GitHub Actions: Windows exe, macOS app, Linux AppImage)
- ✅ One-click Windows game export (uses love-runtime.exe shipped in the Windows build)
- ✅ Palette swapping `pal`/`palt` (sprite recolour via shader; no screen palette yet)
- One-click Mac/Linux game export; Android export; app icon; code-signing for macOS
- ✅ More Events triggers and actions (timer, fall, none left, lives, back to start, shake)
- Splore-like browser for sharing projects; Events for enemies that move
- Testing on Windows and macOS (so far only Linux has been tested)

## The push after 0.13 (agreed with the owner, Dec 2026)

- **Modes chosen per project, switchable:** Events or Code (Events overhauled "drastically"; an Events project
  shows its generated code read-only; switching keeps both versions, since code can't always become blocks
  again), and Pixel or Paint art (Paint = real-colour brush pictures drawn in games with something like `img()`;
  LÖVE 11.5 has no pen pressure, so brush width follows speed plus a size slider). The old Events tab space
  may also hold a **Tasks** board (to do / doing / done, cards linked to code lines or sprites).
- **2.5D, both kinds, picked per game:** a corridor raycaster (map tiles are walls, sprites are billboards)
  and a Mode 7 floor. Built from the art people already make, with an example and a lesson each.
- **Level design like Tiled:** 9-tile and 47-tile terrain sets, stamps, fill and shapes, object layers with
  custom properties, and a **World view** showing every scene laid out with its doors.
- **Deep-dives per specialist** (the most-used 10-15 features from each, not 1:1 copies): code like VS Code
  (multi-cursor, go to definition, rename everywhere, find in all scripts, problems list, folding); art like
  Aseprite meets Krita; music with a piano roll and a tracker, instruments you shape, effects, MIDI import.
- **Animations rework:** an animation is a list of chosen frames with a full-size preview, shown only on its
  own sprites.

## Testing approach

- `love . --test` runs unit tests (preprocessor, JSON).
- UI is checked by running Kotatsu under a virtual display (Xvfb), driving it with `xdotool`, and recording GIFs.
- Sound can't be judged automatically. Sound and music need human ears.
