# Kotatsu

**A cozy all-in-one game workshop.** Code, sprites, maps, sound and music in one small app, built on [LÖVE](https://love2d.org).
Free and open source, forever.

> Status: **all 7 first milestones done**. Code (with autocomplete and hover help) *or* code-free rules,
> sprites (with animations), maps (layers, auto-tiling, objects), sound effects and music, all inside Kotatsu,
> plus a code limit, a budget meter, export to `.love` files, and **[The Kotatsu Guide](docs/GUIDE.md)**.

## Download

Grab the latest build from **[Releases](https://github.com/DianteClark/Kotatsu/releases)**: no install needed.

| System | File | How to start |
|---|---|---|
| Windows | `Kotatsu-windows.zip` | unzip, run `Kotatsu.exe` (right-click its taskbar icon → *Pin to taskbar*) |
| macOS | `Kotatsu-macos.zip` | unzip, drag `Kotatsu.app` to Applications. The first time, right-click → *Open* (it isn't signed yet) |
| Linux | `Kotatsu-linux-x86_64.AppImage` | `chmod +x` it, then run it |

Every push to `main` also builds these (see the *Actions* tab → latest run → *Artifacts*).

**Updates happen inside Kotatsu** (from 0.11.0 on): the home screen says when a new version is out, and
**Update now** fetches it. Your projects live in Kotatsu's own folder, so they're never touched.

## Running from source

1. Install [LÖVE 11.5](https://love2d.org).
2. From this folder run:

```
love .
```

Handy options:

| Command | What it does |
|---|---|
| `love .` | Open Kotatsu |
| `love . --example shmup --play` | Open the shmup example and start playing |
| `love . --test` | Run the test suite |

## Making a game

Kotatsu games are Lua with a few PICO-8 comforts. If you know PICO-8 or Picotron you already know most of it:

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
- **Screen:** 480×270 by default, 32-colour palette (0–15 match PICO-8's colours).
- **Controls:** `btn(0..5)`, meaning left, right, up, down, O (Z/C/N) and X (X/V/M). Gamepads work too.
- Full function list: [docs/API.md](docs/API.md)

Press **F5** (or the Play button) to run, **Esc** to stop, **Ctrl+S** to save. You can also edit `main.lua` in any
other editor: Kotatsu reloads it live.

## Where projects live

Projects are plain folders in Kotatsu's save directory (the **Open Projects Folder** button takes you there):

```
projects/my-game/project.json   settings (name, screen size, limits...)
projects/my-game/main.lua       your code
projects/my-game/sprites.png    your sprite sheet
projects/my-game/sprites.json   sprite flags
projects/my-game/map.json       your map
projects/my-game/sfx.json       your sound effects
projects/my-game/music.json     your music
```

## Roadmap

0. ✅ Foundation: app shell, home screen, projects, runtime, play/stop, live reload
1. ✅ Code, sprite and map editors (first usable version), readable game font
2. ✅ Animations, map layers, auto-tiling, objects, limits and the budget meter
3. ✅ Sound effects editor with a built-in synth
4. ✅ Music piano roll
5. ✅ Autocomplete, hover help, find, and export ([docs/EXPORT.md](docs/EXPORT.md))
6. ✅ Code-free mode (WHEN → DO rules that write real Lua you can read)
7. ✅ [The Kotatsu Guide](docs/GUIDE.md)

See [docs/DESIGN.md](docs/DESIGN.md) for the full plan and [docs/CHANGELOG.md](docs/CHANGELOG.md) for what changed.

## License

MIT. See [LICENSE](LICENSE). Games you make with Kotatsu are yours.
