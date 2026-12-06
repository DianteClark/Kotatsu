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
recipes for jumping, shooting, enemies and more. Every example has **Put in my code**.

![The guide open beside the code editor](docs/images/guide.png)

**Lessons** build a real game one small step at a time. **Check my work** runs your game for a moment (it
even presses the buttons for you) and says in plain words what's missing. Stuck? Every step has an answer.

![A lesson: "Well done!" after checking the work](docs/images/lesson.png)

Don't know what to make? **Jam ideas** spins a theme, a twist and a limit, with an optional timer.

### Make it your way: code, or no code
Write Lua with autocomplete, hover help, "explain this line", matching brackets and friendly error messages.
Or use the **Events** tab: pick *WHEN something happens → DO these things*, and Kotatsu writes the code for
you (you can read it any time, and switch to code later).

![The Events tab: code-free rules](docs/images/events.png)

### Draw, build, play, change
- **Sprites:** pencil, fill, shapes, mirror and dither brushes, layers, selections, animations with onion skin.
  Drop in `.png` or Aseprite files and they stay linked.
- **Map:** layers, auto-tiling terrain, objects, zoom, minimap, animated tiles.
- **Sound and music:** a built-in synth with presets and effects, a piano roll with chords and recording,
  and your own `.wav`/`.ogg` files. Save any sound or song as a `.wav`.
- **Play beside the editors:** change sprites, the map and code while the game keeps running. Pause, step
  frame by frame, watch your variables, take screenshots and record GIFs.

![Playing the game beside the sprite editor](docs/images/beside.png)

| Map | Music |
|---|---|
| ![The map editor](docs/images/map.png) | ![The music piano roll](docs/images/music.png) |

### Share your game
- **Windows app** (a folder with your game's `.exe`), a **`.love` file**, or **Export for the web**: a
  browser version plus a `.zip` ready to upload to itch.io. See [docs/EXPORT.md](docs/EXPORT.md).
- **Project as .zip** shares the whole project; drop a project .zip onto Kotatsu to open one.
- **Time machine:** every save keeps a copy, so you can always go back.

### Comfy
Six colour themes, a UI size setting, **readable text** (the Atkinson Hyperlegible font, made so letters
are hard to mix up), keyboard shortcuts you can change, tooltips on everything, and a command palette
(**Ctrl+Shift+P**) that finds any action.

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
- **Helpers:** `overlap`, `after`, `every`, `tween`, `fade_out`, `tile_at` and more.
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
`map.json`, `sfx.json`, `music.json`, plus `events.json` for code-free projects.

## Roadmap

Done: the editors, code-free mode, the guide, in-app updates, multiple scripts, themes, and the
**0.12 upgrade** (guide inside the app, lessons, time machine, web export, thumbnails, readable text,
custom shortcuts, and lots of polish). See [docs/CHANGELOG.md](docs/CHANGELOG.md) for everything, and
[docs/DESIGN.md](docs/DESIGN.md) for how it's built and what's next.

## Credits and license

Kotatsu is MIT licensed (see [LICENSE](LICENSE)). It's built on [LÖVE](https://love2d.org) (zlib licence).
Fonts: [DejaVu](https://dejavu-fonts.github.io) and [Atkinson Hyperlegible](https://www.brailleinstitute.org/freefont/)
by the Braille Institute (SIL Open Font License). Web export uses [love.js](https://github.com/Davidobot/love.js) (MIT).
