<p align="center"><img src="assets/icon.png" width="128" alt="Kotatsu icon"></p>

<h1 align="center">Kotatsu</h1>

<p align="center"><b>A cozy all-in-one game workshop.</b><br>
Code, sprites, maps, sound and music in one small app. Free and open source, forever.</p>

<p align="center">
  <a href="https://github.com/DianteClark/Kotatsu/releases/latest"><b>⬇ Download Kotatsu</b></a> ·
  <a href="docs/GUIDE.md">The Guide</a> ·
  <a href="docs/API.md">Game functions</a> ·
  <a href="docs/CHANGELOG.md">What's new</a>
</p>

![The Kotatsu home screen, with pictures of the example games](docs/images/home.png)

Kotatsu is one app with everything you need to make small 2D games: a code editor, a sprite editor, a map
editor, a sound maker and a music maker. It also has a **code-free mode** if you'd rather not type, and a
**guide and lessons built in** to teach you as you go. It's made with [LÖVE](https://love2d.org), and if
you know PICO-8 or Picotron you already know most of how games work in it.

## Download

Get the newest version from **[Releases](https://github.com/DianteClark/Kotatsu/releases/latest)**.
Nothing to install: unzip it and start making.

| System | File | How to start |
|---|---|---|
| Windows | `Kotatsu-windows.zip` | Unzip, run `Kotatsu.exe`. (Right-click its taskbar icon → *Pin to taskbar*.) |
| macOS | `Kotatsu-macos.zip` | Unzip, drag `Kotatsu.app` to Applications. The first time, right-click it → *Open* (it isn't signed yet). |
| Linux | `Kotatsu-linux-x86_64.AppImage` | `chmod +x` it, then run it. |
| Anywhere with LÖVE 11.5 | `kotatsu.love` | `love kotatsu.love` |

### About the app

- **Everything is inside.** Editors, the guide, the lessons, the examples and the game engine all come in
  one small download. It works offline; the internet is only used to check for updates (and, once, to fetch
  LÖVE for browsers if you export a web version).
- **Updates happen inside Kotatsu.** When a new version is out, the home screen says so. Press **Update now**,
  then **Restart now**. If an update ever fails to start, Kotatsu goes back to the version that worked.
  You can turn checking off on the home screen.
- **Your projects are safe and separate** from the app, so updating or deleting Kotatsu never touches them:
  - Windows: `%APPDATA%\kotatsu\projects`
  - macOS: `~/Library/Application Support/kotatsu/projects`
  - Linux: `~/.local/share/kotatsu/projects`

  **Open Projects Folder** on the home screen takes you there. Each project is a plain folder of files.
- **Uninstalling** is just deleting the app. To remove your projects and settings too, delete the
  `kotatsu` folder above.
- **Free and MIT licensed.** Games you make with Kotatsu are yours, to share or sell.

## What's inside

### Learn as you go
Press **F1** in any project and **the guide** opens beside your work: Lua from zero, every tab explained,
recipes for jumping, shooting, enemies and more, and a **reference part** for when you know the basics
(tables, strings and patterns, maths for games, metatables, coroutines, pathfinding). Examples that draw
something have a **Run ▸** button that plays them right there, with your own sprites.

![The guide open beside the code editor](docs/images/guide.png)

**Learn** takes you from your very first line of code to **Master Game Dev**: 30 hands-on lessons in courses,
across five ranks (Seedling, Apprentice, Crafter, Expert, Master). Lua basics, tables of every kind, text,
waves and angles and easing, classes and closures and coroutines, the game kit, pathfinding, enemy brains
and procedural worlds. **Check my work** runs your game for a moment (it even presses the buttons for you)
and says in plain words what's missing. Stuck? Every step has an answer.

| Learn | A lesson |
|---|---|
| ![The Learn page: ranks and courses](docs/images/learn.png) | ![A lesson: "Well done!" after checking the work](docs/images/lesson.png) |

Don't know what to make? **Jam ideas** spins a theme, a twist and a limit, with an optional timer. A
**Notes** page keeps your ideas and to-dos with the project.

### Make it your way: code, or no code
Write Lua with autocomplete, hover help, "explain this line", matching brackets and friendly error messages.
Or use the **Events** tab: pick *WHEN something happens → DO these things*, and Kotatsu writes the code for
you (you can read it any time, and switch to code later).

![The Events tab: code-free rules](docs/images/events.png)

### Draw, build, play, change
- **Sprites:** pencil, fill, shapes (Shift for straight lines and perfect squares), brushes up to 8 pixels,
  outline, mirror and dither, layers, selections, animations with onion skin, and **big sprites** (2×2, 4×4)
  on the same sheet. Drop in `.png` or Aseprite files and they stay linked.
- **Map:** layers, auto-tiling terrain, objects, zoom, minimap, animated tiles, **collision you paint** (solid,
  one-way platforms, ladders, hazards) and **scenes joined by doors**.
- **Sound and music:** a built-in synth with a **Sound lab** (jump, coin, laser... a new variation every
  click, then mutate it), a piano roll with chords and recording, and your own `.wav`/`.ogg` files.
- **Play beside the editors:** change sprites, the map and code while the game keeps running. Pause, step
  frame by frame, watch your variables, take screenshots and record GIFs.
- **Screens and colours to start from:** Wide, PICO-8 128×128, Game Boy 160×144 and more, with matching palettes.

![Playing the game beside the sprite editor](docs/images/beside.png)

| Map | Music |
|---|---|
| ![The map editor](docs/images/map.png) | ![The music piano roll](docs/images/music.png) |

### The Library
**Ctrl+L** shows every sprite, sound and song in your project. Give them names (then code says
`spr("hero", x, y)`), see **where each one is used** and jump there, rename safely (your code follows) and
delete safely. Share a few things as an **asset pack**, keep any project as a **template**, and write your
game's text in every language on the **Text** page (`t("hello")` in code).

![The Library](docs/images/library.png)

### Ready-made pieces, and finding bugs
- **The game kit:** dialogue boxes (`say`, `ask`), menus, state machines for title/play/game-over screens,
  `path()` that walks round walls, save slots, controller prompts and rumble, translations, and soft
  **lighting** (`darkness`, `light`).
- **Watch it again:** every run is recorded, so when your game crashes Kotatsu can replay it and stop one
  frame before the error.
- **Speed report:** frame times, memory, and the busiest lines of your code.

![The speed report beside a running game](docs/images/speed.png)

### Share your game
- **Windows app** (a folder with your game's `.exe`), a **`.love` file**, or **Export for the web**: a
  browser version plus a `.zip` ready to upload to itch.io. See [docs/EXPORT.md](docs/EXPORT.md).
- **Project as .zip** shares the whole project; drop a project .zip onto Kotatsu to open one.
- **Time machine:** every save keeps a copy, so you can always go back.

### Comfy
Eight colour themes (including **Vivid**, like VS Code, and a **colour-blind friendly** one), a UI size
setting, **readable text** (the Atkinson Hyperlegible font, made so letters are hard to mix up), moving
between buttons with **Tab**, keyboard shortcuts you can change, tooltips on everything, a short tour the
first time, your own **snippets** in every project, and a command palette (**Ctrl+Shift+P**) that finds
any action.

## Making a game

Kotatsu games are Lua with a few PICO-8 comforts:

```lua
function _init()
  x, y = 240, 135
end

function _update()
  if btn(0) then x -= 2 end      -- left
  if btn(1) then x += 2 end      -- right
end

function _draw()
  cls(1)
  circfill(x, y, 8, 9)
  print("hello, kotatsu!", 200, 40, 7)
end
```

- **Language:** LuaJIT (Lua 5.1) plus `+=` `-=` `*=` `/=` `%=` `^=` `..=` and `!=`.
- **Screen:** 480×270 by default, 32 colours (0–15 match PICO-8's).
- **Controls:** `btn(0..5)`: left, right, up, down, O (Z/C/N) and X (X/V/M). Gamepads work too.
- **Helpers:** `overlap`, `after`, `every`, `tween`, `fade_out`, `move`, `touching`, and the game kit:
  `say`, `menu`, `machine`, `path`, `save_game`, `t`, `light` and more.
- Every function: [docs/API.md](docs/API.md). The whole guide: [docs/GUIDE.md](docs/GUIDE.md).

Press **F5** (or Play) to run, **Esc** to stop, **Ctrl+S** to save.

## Running from source

1. Install [LÖVE 11.5](https://love2d.org).
2. In this folder, run `love .`

| Command | What it does |
|---|---|
| `love .` | Open Kotatsu |
| `love . --example shmup --play` | Open the Shmup example and play it |
| `love . --test` | Run the tests |
| `love . --readable --ui-size 1.2` | Try readable text and a bigger UI |

Each project folder holds `project.json` (settings), `main.lua` (and any other scripts), `sprites.png`,
`sprites.json`, `map.json` (and `scenes/` for more maps), `sfx.json`, `music.json`, and when used
`names.json` (Library names), `text.csv` (translations), `notes.json` and `events.json` (code-free projects).

## Roadmap

Done: the editors, code-free mode, the guide, in-app updates, multiple scripts, themes, the **0.12
upgrade** (guide inside the app, lessons, time machine, web export), and **0.13** (Learn from beginner to
Master, the Library, painted collision and scenes, the game kit, lighting, replays and the speed report).
Next: Events and Code as modes you can switch between, Pixel and Paint art modes, 2.5D views, a World view
for level designers, and deeper tools for coders, artists and composers. See [docs/CHANGELOG.md](docs/CHANGELOG.md) for everything, and
[docs/DESIGN.md](docs/DESIGN.md) for how it's built and what's next.

## Credits and license

Kotatsu is MIT licensed (see [LICENSE](LICENSE)). It's built on [LÖVE](https://love2d.org) (zlib licence).
Fonts: [DejaVu](https://dejavu-fonts.github.io) and [Atkinson Hyperlegible](https://www.brailleinstitute.org/freefont/)
by the Braille Institute (SIL Open Font License). Web export uses [love.js](https://github.com/Davidobot/love.js) (MIT).
