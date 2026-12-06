# Changelog

## 0.13.0: worlds, learning, library, game kit

### Comfort and accessibility
- **Colour-blind friendly theme:** blue for "good" and orange for "oops" instead of green and red, with code
  colours chosen to stay apart.
- **Keyboard navigation** (**Tab keys** on the home screen, or the command palette): Tab and Shift+Tab move a
  ring between buttons, Enter or Space presses. In the code editor, where Tab indents, use Ctrl+Tab.

### A tour for newcomers
- The first time you open a project, a short **tour** points at the tabs, Play, the guide, the Library and
  Settings (Next / Enter, Skip / Esc). **Take the tour** in the command palette shows it again.

### Project notes
- A **Notes** page beside the guide: jot down ideas, bugs and things to do for this project, and tick them
  off. Kept in the project as `notes.json`.

### The Sound lab
- The SFX tab's presets became the **Sound lab**: Jump, Coin, Laser, Explosion, Hit, Power up and Blip make a
  **new variation every click**, and **change it** gives Mutate, Higher, Lower (Shift: an octave), Reverse,
  Louder and Softer.

### Light and dark
- `darkness(0.9)` darkens the screen and `light(x, y, r)` lets light through in soft circles: torches,
  lamps, caves, night time. The dark is dithered in your palette, so games keep their pixel-art look.

### Finding bugs and slow spots
- **Watch it again:** every run is recorded (its random numbers and every button press). When your game hits
  an error, **Watch it again** replays the run and pauses one frame before it broke, with Variables open:
  press **Step** to see it happen. **Replay** in the play toolbar re-runs what you just did at any time; when
  the recording ends, you take over.
- **Speed report** (**Speed** in the play toolbar): how long updating and drawing take, the slowest recent
  frame, memory, and the **busiest lines of your code** (click one to jump there).

### Little things that make a big difference
- **Sprites:** **Shift+click** draws a straight line from your last dot (Aseprite-style, with a preview).
  Holding **Shift** keeps Line flat, upright or diagonal and makes Rect and Circle perfect squares and circles.
  Brushes go up to **8 pixels** (round from 4; keys 1 to 8), and **Outline** (U) puts an outline in the chosen
  colour round the whole sprite.
- **Map:** the eraser has a **size** (up to 6 × 6 tiles), and a trackpad's **two-finger swipe** scrolls sideways
  too. In the Library, **Take off the map** removes every tile of a sprite from every scene.
- **Code:** brighter, more varied colours (declarations, variables, `true`/`false`/`nil` and Kotatsu's own
  commands each get their own), plus a new **Vivid** theme in the style of VS Code.
- **Scripts:** drag a script or folder onto a folder to move it (or onto empty space for the top level).
  Kotatsu's own folders (scenes, sprite layers, sounds) no longer show up in the script list.

### The game kit
- **Dialogue:** `say("hi!", { name = "owl" })` opens a box that types itself out; `ask(question, choices, fn)`
  asks with choices; `talking()` tells you a box is open.
- **Menus and screens:** `menu({ "start", "quit" })` with `m:update()` / `m:draw()`, and `machine()` for a
  game's states (title, play, game over) with enter / update / draw / exit.
- **Pathfinding:** `path(sx, sy, tx, ty)` finds the shortest way round your painted walls.
- **Save slots:** `save_game`, `load_game`, `save_info`, `delete_save`.
- **Controllers:** `rumble()`, `controller()`, `button_name()` ("press A" on a pad, "press Z" on a
  keyboard, "Cross" on PlayStation), and `btn_keys()` to change keys.
- **Translations:** a **Text** page in the Library (a column per language, saved as `text.csv`) and `t()`,
  `language()`, `languages()` in code.
- New course **The game kit** (title screens, talking, save slots) and guide chapter 51.

### The Library
- **Library** (books button in the top bar, or **Ctrl+L**): every sprite, sound and song in your project.
  Search by name, hear sounds, and pick one to:
  - **name it**, so code can say `spr("hero", x, y)`, `sfx("jump")`, `music("theme")` (also `fget`, `fset`,
    `mset`). Everything has an automatic name too (`sprite_12`), and **renaming changes your code to match**.
  - see **where it's used**: lines of code (click to jump there), map tiles in every scene, animations, and
    code-free event blocks.
  - **delete it safely**: it warns you if it's still used, and a copy goes in the time machine first.
- **Asset packs:** tick a few sprites, sounds and songs and save them as a `.kpack`. Add a pack to any
  project from **Library > Packs** (or drop the file on Kotatsu): each thing goes into a free spot, keeps its
  name, and big sprites stay whole (16-pixel art in an 8-pixel project becomes a 2×2 sprite).
- **Templates:** save any project as a template (**Library > Templates**). **New Project** then lets you
  start from Blank or any of your templates.
- **Home:** with lots of projects, sort them by **Recent** or **A–Z** (remembered) next to the search box.

### Learn: from your first line of code to Master Game Dev
- **The Lessons page is now Learn:** 30 hands-on lessons in courses, grouped into five ranks:
  **Seedling** (first steps), **Apprentice** (Lua basics: maths, decisions, loops, functions),
  **Crafter** (tables of every kind, words and text, game maths), **Expert** (classes with metatables,
  closures, coroutines for cutscenes) and **Master** (grids, pathfinding that walks round walls, enemy
  brains). Every step checks your work by running your game, and every step has an answer.
- New in the Master rank: **Procedural worlds** (seeds, caves that grow themselves with cellular automata,
  endless hills made of waves).
- Courses fold open to show their lessons, with progress bars and a stamp when you finish a rank.
- **Run examples in the guide:** examples that draw something have a **Run ▸** button. They play in a
  little screen at the bottom of the guide, using your project's sprites and map (your project isn't
  touched). Click the screen to give it the keyboard; Esc gives it back.
- **Part 5: Reference** in the guide, for when you know the basics: tables, strings and patterns, maths for
  games (waves, angles, lerp, easing), functions and closures, metatables and classes, coroutines, enemy AI
  and pathfinding, speed tips and common mistakes. Each has tables, examples and gotchas.

### Big sprites, the debug view, and presets
- **Big sprites on the same sheet:** make any sprite **2×2** or **4×4** cells (buttons above the canvas).
  The canvas shows the whole block, the sheet frames it, and `spr(n, x, y)` draws all of it. Animations
  made from a big sprite step a whole block per frame. In the Map tab, picking a big sprite picks it whole.
- **Debug view** while playing (**Debug** in the play toolbar, or **F10**): a box and a name around every
  table in your game that has an `x` and a `y` (the player, each coin in a list...), plus the collision you
  painted. Great for "why didn't that hit?".
- **Screen and colour presets:** New Project asks for a screen (Wide, Small, PICO-8 128×128, Game Boy
  160×144, Big) and colours (Kotatsu, Game Boy, Pocket, 1-bit, Midnight). Change either later in
  **Settings → Game**; switching colours repaints your sprites so every colour number keeps its meaning
  (a copy goes in the time machine first).
- The new-project starter code works on any screen size.

### Scenes and doors
- **Scenes:** several maps in one game (a cave, a house, level 2), listed in the Map tab's new **Scenes**
  section. New, rename (doors that lead there follow along) and delete.
- **Doors:** any object can **go to** another scene. In code, `use_door(p)` takes the player through and
  puts them at the door that leads back; `scene("cave")` switches by hand.
- **Code-free games** walk through doors by themselves, and there's a new **go to scene** block.

### Collision you paint
- **Collision in the Map tab:** paint **Solid**, one-way **Platform**, **Ladder** and **Hazard** cells on
  their own layer, separately from the art (like GB Studio). **Walls from flag 0** converts older maps.
- **New helpers:** `move(p, dx, dy)` moves and stops at walls (and lands on platforms), `touching(p, kind)`,
  `is_solid`, `collision`, `cget`, `cset`. Without painted collision, flag 0 still means solid.
- **Code-free games** use it automatically: one-way platforms, climbing ladders, and a new
  **player touches hazard** rule.

### My snippets
- **Your own bits of code, in every project.** Select code, right-click, **Save selection as a snippet**.
  Then type its name in any project and press **Tab**, or pick it from **Snippets** (bottom of the script
  list), where Kotatsu's recipes are too. Snippets are plain `.lua` files in Kotatsu's folder, so you can
  send one to a friend (**Open snippets folder**).

## 0.12.2: clean and tidy (never released by itself: it ships inside 0.13.0)

- **Windows: the Kotatsu icon stays on your pinned taskbar button.** In-app updates now refresh
  Kotatsu.exe too (it's swapped in when you close Kotatsu), so the icon inside it is up to date.
- **No more clutter.** A new checker opens every screen at three window sizes and reports anything that
  overlaps, runs off the edge or gets cut off; it found 48 things, and all are fixed. It runs on every
  build now, so clutter can't sneak back in.
- **One tidy layout everywhere:** side panels fold away (« »), resize by dragging their edge, scroll, and
  have sections you can fold. Kotatsu remembers how you left them.
- **Sprites tab, redesigned:** a slim toolbar over the canvas (previous / next sprite, onion skin), the
  chosen animation's frames right under the canvas, and a side panel with **Sheet**, **Animations** (a real
  list with moving previews, search, and the chosen one's settings) and **Layers**.
- **Map tab:** the same side panel, with **Tools**, **Tiles** and **Map size** sections.
- **SFX and Music tabs:** their controls wrap neatly when space is tight instead of running under the
  guide or the game.
- **Settings in pages:** Game, Code & budget, Share, Safety.
- **Small icons** (drawn by Kotatsu itself) for common buttons, always with a tip saying what they do.
  The play toolbar shows just icons when it's narrow.
- With the guide and the game both open on a small window, the guide floats on top instead of squeezing
  the editor.
- **Bring in a script…** (bottom of the script list): copy scripts from your other projects.
- **map.json is readable:** one map row per line, so it's easy to look at and works nicely with Git.
  Old maps are read as before and tidied the next time they're saved.

## 0.12.1: a cleaner game font

- **New default font in games: Monogram** by datagoblin, a clean, easy-to-read pixel font (free for
  anything, CC0). Letters are 6 pixels apart (were 5) and lines are 11 pixels tall (were 9), so text
  is a little wider: if you centred text by hand, use `text_width(s)` to centre it exactly.
  The tiny `font("small")` is unchanged.
- The examples and the new-project starter are re-centred for the new font.
- Fixed: a quick click on the map's minimap now jumps there (before, only dragging worked).
- Fixed: the Animations box in the Sprites tab no longer piles up when the game plays beside it.
- A row of the same object on the map (like coins) shows its name once, so names don't overlap.
- The GitHub page (README) is new, with screenshots and more about the app itself.

## 0.12.0: the big upgrade (the guide inside, lessons, time machine, web export and comfort)

### Comfort (step 1)
- **UI size:** make all of Kotatsu bigger or smaller (home screen, command palette, Ctrl+= / Ctrl+-).
  Text stays crisp and games stay pixel-perfect at any size.
- **Tooltips:** hover a button or tool to see what it does and its shortcut.
- **Map:** zoom from 25% to 6x, **Fit map**, the wheel scrolls (Ctrl+wheel zooms), scroll bars, a
  clickable **minimap**, and **map size** you can change (with undo). The side panel folds away and resizes.
- **Script list** folds away (« ») and resizes.
- **App icon:** a pixel-art kotatsu with a sleepy cat (window, taskbar, Windows .exe, Mac app, AppImage).

### Code (step 2)
- **Tabs** for the scripts you have open.
- **Typo squiggles** while you type, with a friendly note ("The 'if' on line 4 needs 'then'") and Show me.
- **Explain this line:** right-click a line to read what it does in plain English.
- **Go to definition:** Ctrl+click or F12 on a name, across all scripts.
- **Fold** functions, ifs and loops (▾ in the margin).
- **Find and replace** (Ctrl+H) and **search all scripts** (# in the command palette).
- **Edit all copies:** Ctrl+D with a word selected adds the next copy; type to change them all.
- **Recipe drawer:** 14 ready-made, commented helpers (type "recipe" in the command palette).
- Code scrub with luacheck; fixed a crash found by the new editor tests.

### Play and test (step 3)
- **Play beside** (◧ next to Settings, or Shift+F5): the game runs next to the editors. Paint a sprite or a
  tile and it changes in the running game; **Ctrl+S** reloads your code into it without restarting
  (functions change, variables keep their values). Click the game to give it the keyboard, click the
  editors (or Esc) to take it back. Drag the edge between them to resize.
- **Pause** (F7) and **Step** one frame at a time (F8).
- **Variables:** a live list of your game's variables (tables show their fields).
- **Screenshot** (F6, saved 3x size) and **Record GIF** (F9, up to 15 s, 2x size), made by Kotatsu's own
  GIF writer in the background. "Open captures folder" in the command palette.
- **Speed meter:** how much of each frame your game uses (under 100% = full speed).
- Gamepads already work: d-pad / left stick, A and B.

### Sprites (step 4)
- **Layers** (under the sheet): add, delete, move up/down, show/hide, merge. Draw an outline on one layer
  and colours on another. The game still gets one flattened picture.
- **Select tool (S):** drag a box, then drag inside it to move those pixels. H / V flip, T turns a quarter,
  Del clears, Enter (or another tool) puts it down. Ctrl+C / X / V copy, cut and paste selections.
- **Brush size** 1 / 2 / 3 (keys 1 2 3), **Mirror** (draw one side, the other copies it) and **Dither**
  (checkerboard painting for shading) for the pencil, eraser, shapes and fill.
- **Timeline:** every frame of an animation in a row; click to edit one, **+ Frame** adds the next
  (starting as a copy, so you only draw what changes).
- **Sprite size per project:** 8x8 (tiny, like PICO-8), 16x16 or 32x32, picked in New Project.
  New in the API: `tile_size`. Code-free games and recipes follow the size.
- Flags explain themselves on hover; the key list lives in a tooltip ("ℹ keys").
- Bug hunt: a symbol check (tests/check_glyphs.py, also in CI) makes sure every symbol on a button
  exists in the font (two didn't, and showed as empty boxes).

### Engine helpers (step 5)
- New commands: `overlap`, `tile_at`, `flag_at`, `after`, `every`, `cancel`, `tween` (with easing: out,
  in, inout, linear, bounce), `fade_out` / `fade_in` (a pixel-art dissolve, not a blurry blend).
- **Animated map tiles:** "On map" on an animation makes it play wherever its first frame is a map tile
  (in the game and in the Map tab).
- **Your own colours:** double-click a palette colour to change it; painted pixels follow; the game uses
  them too.
- **TV look** (Settings): soft scanlines and darker corners.
- Bug fixed before it shipped: the colour popup would have painted on the canvas underneath it.

### Sound (step 6)
- **Keyboard piano** in Music and SFX: A W S E D F T G Y H U J K play notes, Z / X change octave.
  Music: **Record** writes each note at the blue cursor. SFX: notes go into the highlighted column,
  tracker-style (arrows move, Backspace clears).
- **Chord helper:** C, Dm, Em, F, G, Am, G7 buttons drop a whole chord at the cursor.
- **Select notes** with Shift+drag: arrows move them (Shift: an octave), Delete removes, Ctrl+C / V
  copy and paste them at the cursor.
- **Volume per instrument**, and a **loop marker** for songs (an intro that plays once, then the rest loops;
  games get it too with `music()`).
- **New effects:** arpeggio (quick chord hops) and echo.
- **Sound files:** drop .wav / .ogg / .mp3 on the window. They go in the project's sounds/ folder and
  play with `sound("name")` (`sound("theme", true)` loops; `stop_sound()`). Listed in the SFX tab.

### Code-free games (step 7)
- **Shooter** movement (move anywhere, like a space shooter) and **Shooting** (X fires bullets; up in a
  shooter, the way you face otherwise).
- **Things that move:** each kind of thing can stay still, walk back and forth (turning at walls and
  edges), chase the player, fly down, or bob up and down, at a speed you pick.
- New blocks: WHEN **bullet hits** (thing), **variable reaches** (name, number); DO **make a** (thing:
  appears at the top of the screen, great for enemy waves), **add to variable** (name, number; shown on
  screen), **move player to** (thing: doors, with a short pause so two doors don't bounce you back).
- Rules can be **moved up / down** and **copied** (▲ ▼ ❐).
- New example: **Shmup (code-free)**: a space shooter with waves, shooting and lives, all from blocks.

### Safe and shared (step 8)
- **Time machine** (Settings, or the command palette): every save keeps a copy of the project (at most
  every 30 s with Ctrl+S, every 5 minutes when saving by itself; the newest 40 are kept). **Go back to
  this** restores one, and keeps your current version as a copy first, so nothing is ever lost.
- **Project as .zip:** the whole project in one file. Drop a project .zip on Kotatsu (home screen or a
  project) to add it as a new project.
- **Copy** a project from its card on the home screen.
- **Export for the web:** a version that plays in a browser, plus a .zip ready for itch.io. Kotatsu
  downloads LÖVE for browsers (love.js) once. Tested in Chrome with Meadow.
- Fixed for the web: games no longer stop when an optional file (like sprites.json) is missing.
- Fixed before it shipped: the time machine could skip the "before going back" copy.

### Learning (step 9)
- **The guide is inside Kotatsu now.** Press **F1** (or the **Guide** button) and it opens beside your
  work: every chapter, searchable, with **Copy** and **Put in my code** on each example.
  (F1 used to open the command palette; that's **Ctrl+Shift+P**.)
- **Lessons:** six short, hands-on lessons, from "make the screen blue" to a whole coin-collecting game
  with a timer. Each one is its own project, so it never touches your games. **Check my work** runs your
  game for a moment (pressing the buttons for you) and tells you what's missing in plain words.
  Stuck? Every step has an answer, and your own try is kept in the time machine.
- **Jam ideas:** spin a random theme, twist and limit (keep the parts you like), pick a timer, and start
  a jam project. The countdown sits in the status bar.
- Fixed: a game's picture could be cut off if it was drawn while an editor panel was clipping the screen.
- When the game runs beside the editors in a small window, its toolbar no longer spills over.

### Home and comfort (step 10)
- **Pictures of your games** on the home screen: when you stop playing, Kotatsu keeps a little picture.
  The examples have pictures too.
- **Readable text** (home screen, or the command palette): switches Kotatsu's letters to Atkinson
  Hyperlegible, made by the Braille Institute so letters like l, I and 1 are hard to mix up.
- **Change the keyboard shortcuts** (home screen → Keyboard shortcuts, or the palette) for Play, Save,
  the guide, screenshots and more. Kotatsu stops you from picking a key that's already used.
- **Matching brackets** light up in the code editor (red when one is missing its partner).
- **Save a sound or the song as a .wav file** (command palette, in the SFX or Music tab).
- Lots of projects? A **search box** appears, and the examples fold away to one line (click to open).
- **What's new** note on the home screen the first time you open a new version.
- **Learn: lessons** on the home screen carries on with the lesson you were doing.
- Example cards shrink to fit small windows instead of running off the bottom.

## 0.11.0: in-house updates, scripts and folders, themes, polish

- **Updates inside Kotatsu:** the home screen tells you when a new version is out. **Update now** downloads
  it (about 1 MB) and **Restart now** starts it: no website, no reinstalling, your projects stay put. If a
  new version ever fails to start, Kotatsu goes back to the one that worked by itself. You can turn the
  check off (bottom left of the home screen). *Updating starts with this version: 0.10.0 has to be
  replaced by hand one last time.*
- **Several scripts, in folders:** the Code tab has a script list (Ctrl+B hides it). **+ Script**,
  **+ Folder**, **Rename** (type `enemies/slime` to move it into a folder) and **Delete**. Run another
  script with `include("enemies/slime")`, like Picotron. Errors say which script and line, and
  **Show in code** opens it. The code limit counts every script, like PICO-8's tabs. Exports carry them all.
- **Colour themes:** Kotatsu, Matcha, Midnight, Sakura, Paper (light) and High contrast, for everything
  including code colours. Pick one with the swatches on the home screen or "Theme" in the command palette.
- **Projects on the home screen:** hover a project for **Rename** and **Delete** (it asks first).
- **New example:** Pixel Pal (code-free), a top-down flower garden made only with Events blocks.
- **Polish pass:** every screen checked at the smallest window (960×560) and at 1920×1080.
  - The top bar squeezes its tabs instead of overlapping Settings, and long project names shorten with "…".
  - Buttons and text boxes never let text spill out; long names shorten with "…".
  - SFX: presets and effects wrap onto new rows instead of disappearing on small windows (four presets and
    four effects used to be hidden).
  - Sprites: the animation bar wraps onto two rows when narrow; flags move under the colour number.
  - Home: the examples always fit (the project list scrolls); smaller art on small windows.
  - Settings, the map and music hints, and toasts all fit.
- Fixed: an error in a game's `main.lua` could show a "called from" line from Kotatsu's own `main.lua`.
- Tests: 128 in total (including the guide's new Scenes recipe, run exactly as written).

## 0.10.0: palette, Aseprite, more Events

- **Command palette:** press **Ctrl+Shift+P** (or **F1**) anywhere and type a few letters of what you want:
  "exp lov" finds *Export .love file*. Every editor's shortcuts are in it. Type `:42` to jump to line 42,
  or `@` to list the functions in your code and jump to one.
- **Aseprite import:** drag an `.aseprite`, `.ase` or `.png` file onto the window. Visible layers are
  flattened, every frame lands in the sprite sheet (in empty space, never over your drawings), colours
  snap to the palette, and **Aseprite tags become animations**. Big sprites work too (e.g. 32×32 = 2×2
  cells, drawn with `spr(n, x, y, 2, 2)`).
- **Live link:** after you drop a file, save it again in Aseprite and Kotatsu updates the sprites by
  itself (while the Sprites tab is open). The command palette can re-import or stop watching it.
- **Bigger animations:** animations remember their size, so `spr(anim("slime"), x, y, 2, 2)` steps
  through 2×2 frames.
- **More Events blocks:**
  - WHEN: every N seconds · player falls off · none left of *(type)*
  - DO: back to start · add to lives (with hearts on screen; 0 lives restarts) · shake screen
  - WHEN / DO blocks now open a pick-list instead of clicking through every choice.
  - Lots of rules? The rules list scrolls.
- New API: `map_width`, `map_height` (the map's size in tiles).
- Fixed: a "restart game" action followed by more actions wrote broken Lua; "restart game" inside
  "game starts" no longer loops forever.
- Coin Meadow (code-free) now cheers and shakes the screen when every coin is gone.
- Tests: 97 in total (palette, Events code for every block, a game running every block for 10 seconds,
  Aseprite files with hidden layers/groups, compressed and linked frames, indexed colours, drag-and-drop
  and live re-import).

## 0.9.0: next steps

- **Downloadable apps:** GitHub Actions builds Kotatsu for Windows (`Kotatsu.exe`), macOS (`Kotatsu.app`) and
  Linux (AppImage) on every push to main, so nobody needs to install LÖVE. Tags `v*` publish a Release.
- **Palette swapping:** `pal(a, b)` and `palt(c, true)`, like PICO-8, for shapes, text and sprites.
- **One-click Windows app export** (Settings, in the Windows download): a folder with your game's `.exe`.
- Tests for export (52 tests in total).

## 0.8.0: Milestone 7 (the guide)

- **docs/GUIDE.md: The Kotatsu Guide.** Lua from zero (the loop, variables, maths, ifs, loops, tables,
  functions, input, errors), a tour of every tab, 16 recipes (movement, gravity and jumping, solid tiles,
  shooting, hits, enemy brains, auto-tiling, animation, camera, game states, saving, particles, dialogue,
  code-free games, recipes by genre), the craft of making games (from "finish small games" down to sharing),
  and a one-page cheat sheet.

## 0.7.0: Milestone 6 (code-free mode)

- **Events tab:** make a game without typing. Set the player (look, platformer or top-down movement, speed,
  jump, camera), how each kind of map object looks, and **WHEN → DO** rules:
  - WHEN: game starts · player touches *(type)* · button pressed · score reaches
  - DO: add to score · remove it · play sound · play music · say *(text)* · bounce up · restart game
- Kotatsu writes real, commented Lua into `main.lua` from your rules. **Show me the code** opens it (read-only
  while code-free mode is on); **Switch to code** turns it into a normal project you can edit by hand.
- Any project can turn code-free mode on (your old main.lua is kept as `main.lua.bak`).
- New example: **Coin Meadow (code-free)**.
- Touching coins is a little more forgiving (Meadow and code-free games).

## 0.6.0: Milestone 5 (code editor grows up, and export)

- **Autocomplete:** suggestions pop up as you type (Kotatsu functions first, then Lua words, then names from
  your own code). Up/Down to choose, Tab or Enter to accept, Esc to close. Shows what the function does.
- **Hover help:** rest the mouse on a Kotatsu function name to see how to call it and what it does.
- **Find:** Ctrl+F (uses your selection if any), Enter or F3 / Ctrl+G for the next match.
- **Export:** Settings → *Export .love file* packs your game with the Kotatsu runtime (no editors). It runs
  anywhere LÖVE 11.5 is installed, with F11 fullscreen. See docs/EXPORT.md for standalone apps.
- New `lib/zip.lua` (tiny ZIP writer) and `app/api_docs.lua` (help text for every function).

## 0.5.0: Milestone 4 (music)

- **Music editor** (Music tab): a piano roll with 16 patterns of 32 steps. Click to add a note, drag right to
  make it longer, click it again (or right-click) to remove it. You hear each note as you place it.
- **Instruments:** Lead, Bass, Pad, Pluck, Kick, Snare and Hat (keys 1–7), all built-in, no sound files.
- **Song row:** add patterns in the order they should play; the song loops. Tempo in bpm.
- Play a pattern (Space) or the whole song (Shift+Space), with a playhead. Copy/paste patterns, undo/redo.
- New API: `music(n)`, `music(-1)`.
- Meadow now has a little looping song.

## 0.4.0: Milestone 3 (sound effects)

- **SFX editor** (SFX tab): 64 sound slots, 32 notes each. Drag in the big area to draw pitches, drag the
  volume row for loudness, right-drag to silence notes. Pen wave (sine, triangle, saw, square, pulse, noise)
  and pen effect (slide, vibrato, drop, fade in, fade out). Speed control, live playhead, waveform preview,
  copy/paste and undo.
- **Presets:** Jump, Coin, Laser, Explosion, Hit, Power up, Blip and Random: press one, then tweak.
- **Built-in synth:** sounds are made from the notes on the fly, so no sound files are needed. Saved in `sfx.json`.
- New API: `sfx(n)`, `sfx(-1)` to stop. Stopping the game stops its sounds.
- The shmup example now has sounds: shoot, explosion, ouch and level up.
- Tests: the synth is checked to make real audio from every preset.

## 0.3.0: Milestone 2 (sprites and maps grow up)

- **Animations:** in the Sprites tab, name a run of sprites, set frames and speed, and watch a live preview.
  Use it in games with `spr(anim("walk"), x, y)`.
- **Onion skin:** see the previous sprite faintly while drawing the next frame.
- **Map layers:** add up to 6 layers, pick which one to paint, click the active layer to hide it. Other layers
  show dimmed. Draw a layer by name: `map(..., nil, "deco")`.
- **Terrain auto-tiling:** paint with the Terrain tool and edges and corners choose themselves (16-tile set,
  see docs/API.md). Right-click erases and fixes the neighbours.
- **Objects:** place spawn points, coins, doors... with the Object tool; read them with `objects("coin")`.
- **Settings panel:** turn on a PICO-8-style code token limit (2048–32768) and see the **budget meter**:
  tokens, characters, sprites drawn, map tiles, objects and size on disk. Play refuses to start when over
  the limit, and the status bar shows `tokens / limit`.
- Text boxes no longer trigger editor shortcuts while you type in them. Enter confirms, Esc cancels.
- New example: **Meadow**, a small platformer using all of the above.

## 0.2.0: Milestone 1 (first usable version)

- **New game font:** Spleen 5×8 (BSD 2-Clause), readable with real lowercase. The old 3×5 font is still there:
  `font("small")`. New `text_width(text)` helper.
- **Code editor** (Code tab): type right in Kotatsu. Selection with mouse or Shift, copy/cut/paste, undo/redo,
  auto-indent after `then`/`do`/`function`, `end`/`else` snap back on Enter, Ctrl+/ comments, Ctrl+D duplicate
  line, Tab/Shift+Tab indent, double-click selects a word, line and column in the status bar.
- **Sprite editor** (Sprites tab): pencil, eraser, fill, line, rectangle, circle, eyedropper; 32-colour palette;
  click the sheet to pick a sprite; 8 flags per sprite; flip H/V, copy/paste a sprite, undo/redo.
- **Map editor** (Map tab): brush, eraser, fill, rectangle; drag on the sheet for multi-tile stamps; right-click
  picks a tile; zoom with the wheel; pan with middle mouse, Space+drag or arrows; a dashed box shows one screen.
- New API: `map`, `mget`, `mset`, `fget`, `fset`, `font`, `text_width`.
- **Saving:** Ctrl+S saves everything, Play saves first, closing the window saves too. An orange dot means
  unsaved changes. Live reload still works when main.lua changes outside Kotatsu.
- Quick shortcuts and clicks are never missed (keys and clicks are now read from events).
- New example: **Pixel Pal** (made live while testing this milestone).
- Fix: copying very large maps for undo.

## 0.1.0: Milestone 0 (foundation)

- App shell on LÖVE 11.5 with a cozy theme and a small immediate-mode UI kit.
- Home screen: New Project, Open Projects Folder, your projects (most recent first), bundled examples.
- Projects are plain folders: `project.json`, `main.lua`, optional `sprites.png`.
- Workspace with Code / Sprites / Map / SFX / Music tabs (code is read-only with syntax colours for now; the
  other tabs show what's coming).
- Play / Stop (F5 / Esc). Games run sandboxed at a fixed 60 fps on their own 480×270 screen, scaled crisply.
- Live reload: save `main.lua` in any editor and the running game restarts.
- Friendly error box with the line number and a **Show in code** button.
- Runtime: Lua + `+=`-style operators and `!=`, PICO-8-style drawing, input, maths, tables, strings,
  `store`/`fetch` saving, original 3×5 pixel font, 32-colour palette.
- Status bar with lines, PICO-8-style token count and characters.
- Examples: **Cozy Steam** (the starter) and **Shmup** (ported from Picotron with two small changes).
- Tests: `love . --test`.
