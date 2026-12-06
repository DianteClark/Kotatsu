# Kotatsu game API (v0.13)

Your game is a `main.lua` with up to three functions. Kotatsu calls them for you:

| Function | When it runs |
|---|---|
| `_init()` | once, when the game starts |
| `_update()` or `_update60()` | 60 times a second, to change things |
| `_draw()` | after updates, to draw things |

The screen is **not** cleared for you; call `cls()` at the start of `_draw()` (just like PICO-8).

## Language extras

Plain Lua (LuaJIT / Lua 5.1) plus:

| Write | Means |
|---|---|
| `x += 1` | `x = x + (1)` (also `-=` `*=` `/=` `%=` `^=` `..=`) |
| `a != b` | `a ~= b` |

## Names (made in the Library)

Anywhere a sprite, sound or song number goes, you can use its **name** instead: `spr("hero", x, y)`,
`sfx("jump")`, `music("theme")`, `fget("rock", 0)`, `mset(x, y, "grass")`. Name things in the **Library**
(the books button, or Ctrl+L). Everything also has an automatic name: `sprite_12`, `sfx_3`, `music_0`.
An unknown name stops the game with a friendly error. Names are kept in `names.json`.

## Drawing

| Function | Notes |
|---|---|
| `cls([c])` | clear the screen to colour `c` (default 0, black) |
| `pset(x, y, [c])` | one pixel |
| `line(x0, y0, x1, y1, [c])` | |
| `rect(x0, y0, x1, y1, [c])` / `rectfill(...)` | corners are inclusive, like PICO-8 |
| `circ(x, y, r, [c])` / `circfill(...)` | |
| `print(text, [x, y], [c])` | returns the x after the text. `print(text)` uses a text cursor |
| `font([name])` | `"default"`: the clean Monogram font (6px per letter, 11px per line) · `"small"`: tiny 3×5 font (4px per letter) |
| `text_width(text)` | width in pixels with the current font (5 px per letter by default, 4 with `"small"`) |
| `spr(n, x, y, [w, h], [flip_x], [flip_y])` | sprite `n` from `sprites.png` (cells are `sprite_size`, default 16). A big sprite (made 2×2 or 4×4 in the Sprites tab) is drawn whole unless you give `w`, `h` |
| `sspr(sx, sy, sw, sh, dx, dy, [dw, dh], [flip_x], [flip_y])` | any part of the sheet, stretched |
| `color(c)` | default colour for the calls above |
| `pal(a, b)` | draw colour `a` as colour `b` from now on (shapes, text and sprites). `pal()` resets all swaps |
| `palt(c, [see_through])` | make colour `c` see-through in sprites (default `true`). `palt()` resets |
| `camera([x, y])` | offset everything drawn after it |
| `clip([x, y, w, h])` | only draw inside a rectangle |
| `screen_width`, `screen_height` | the screen size (480 × 270 by default) |
| `map_width`, `map_height` | the map's size in tiles (128 × 64 by default). In pixels: `map_width * tile_size` |
| `tile_size` | how big one sprite / map tile is: 8, 16 or 32 pixels (chosen when the project is made) |

Colours are numbers 0–31. **0–15 are the PICO-8 colours** (0 black, 7 white, 8 red, 9 orange, 10 yellow,
11 green, 12 blue...), and 16–31 add darker and warmer shades.

## Map

Paint maps in the **Map** tab. Tiles are sprite numbers; **0 means empty**.

| Function | Notes |
|---|---|
| `map([tile_x, tile_y], [screen_x, screen_y], [tiles_wide, tiles_high], [flag], [layer])` | draw (part of) the map, like PICO-8. With `flag`, only tiles whose sprite has that flag |
| `mget(x, y)` | which tile is at map cell x, y |
| `mset(x, y, n)` | change a map cell while the game runs (doesn't change the saved map) |

## Animations

Make them in the **Sprites** tab: pick the first sprite, press **+ New**, set how many frames (the sprites to its
right) and the speed (game frames per picture).

| Function | Notes |
|---|---|
| `anim(name, [frame])` | the sprite number to show right now, e.g. `spr(anim("walk"), x, y)`. Pass your own `frame` counter to control it. Big imported animations: `spr(anim("slime"), x, y, 2, 2)` |

## Objects

Place them in the **Map** tab with the Object tool (J): type a kind like `player` or `coin` and click.

| Function | Notes |
|---|---|
| `objects([kind])` | a list of `{ x, y, type }` (pixel positions). `objects("coin")` gives only coins. Each call gives fresh copies, so it's safe to `del` from the list |

## Map layers and terrain

- Layers: add them with **+** in the Map tab. Draw one with `map(0, 0, 0, 0, 30, 17, nil, "deco")` (name or number).
- Terrain (auto-tiling): draw 16 tiles in a row. Pick the first one, choose the Terrain tool (T) and press
  **Make terrain from picked tile**. Then paint, and edges pick themselves. Tile number = first tile + a code
  for which neighbours are the same terrain: **up = 1, right = 2, down = 4, left = 8** (add them up).
  So the first tile is a lone block (0), first + 15 has neighbours on all sides, first + 4 has only one below, and so on.

## Sprite flags

Each sprite has 8 on/off flags (the coloured dots in the Sprite tab), handy for "solid", "deadly" and so on.

| Function | Notes |
|---|---|
| `fget(n, [f])` | is flag `f` (0–7) on for sprite `n`? Without `f`, all flags as a number |
| `fset(n, f, on)` | turn a flag on or off while the game runs |

## Input

| Function | Notes |
|---|---|
| `btn(i)` | is button `i` held? 0 left, 1 right, 2 up, 3 down, 4 O (Z/C/N), 5 X (X/V/M). Names work too: `btn("left")`, `btn("x")` |
| `btnp(i)` | pressed this frame (repeats when held, like PICO-8) |
| `key(name)` | any keyboard key by LÖVE name, e.g. `key("space")` |
| `mouse()` | returns `x, y, buttons` in game pixels (buttons: 1 left, 2 right, 4 middle) |

## Maths (angles are in turns: 0.25 = a quarter turn, like PICO-8)

`flr ceil abs sqrt min max mid sgn sin cos atan2 rnd srand`, plus `time()` / `t()` in seconds.
`rnd(table)` picks a random item.

## Tables and strings

`add(t, v, [i])`, `del(t, v)`, `deli(t, [i])`, `count(t, [v])`, `all(t)` (safe to `del` while looping),
`foreach(t, f)`, `sub`, `chr`, `ord`, `split(str, [sep], [numbers])`, `tostr`, `tonum`.

## Saving

| Function | Notes |
|---|---|
| `store(name, value)` | save any table/number/string, e.g. `store("hiscore", { hi = 120 })` |
| `fetch(name)` | load it back (or `nil` the first time) |

## Sound

Make sound effects in the **SFX** tab (64 slots, 32 notes each, built-in synth, no sound files needed).

| Function | Notes |
|---|---|
| `sfx(n)` | play sound effect `n`. Several can play at once |
| `sfx(-1)` | stop all sounds |
| `music([n])` | play your song (Music tab) starting at pattern `n` (default 0), looping |
| `music(-1)` | stop the music |
| `sound(name, [loop])` | play a sound file you dropped on the window (in `sounds/`). `sound("theme", true)` loops it |
| `stop_sound([name])` | stop that sound file, or all of them |

## Light and dark

| Function | Notes |
|---|---|
| `darkness(amount, [colour])` | darken the whole screen: 0 off, 1 pitch black. The dark is dithered in one palette colour (default 0), so the game keeps its colours. It stays until you change it |
| `light(x, y, [r], [strength])` | let light through in a soft circle of radius r (default 32). Call it in `_draw` every frame, once per light; it moves with `camera()` |

## The game kit (ready-made pieces)

| Function | Notes |
|---|---|
| `say(text, [opts])` | a dialogue box that types itself out; O (Z) goes on. `text` can be a list of lines. opts: `name`, `colour`, `top`, `speed`, `done` (a function for when it's over) |
| `ask(question, choices, fn)` | a question with choices; `fn(number, label)` gets the one picked |
| `talking()` | true while a box is open (skip your own button checks then) |
| `menu(items, [opts])` | a menu: `m:update()` returns the picked label and number (O picks, up/down move); `m:draw([x], [y])` (centred if left out). Items are labels or `{ label = "Quit", action = fn }`. opts: `colour`, `pick` (colour of the chosen line), `gap` |
| `machine(states, [first], ...)` | a state machine: `m:go("play", ...)`, `m:update()`, `m:draw()`, `m.state`, `m.last`, `m.time` (frames in this state), `m:is("play")`. Each state can have `enter(m, ...)`, `update(m)`, `draw(m)`, `exit(m)` |
| `path(sx, sy, tx, ty, [free], [opts])` | the shortest way between two map cells round walls: a list of `{ x, y }` cells (not counting the start), `{}` if already there, nil if there's no way. `free(x, y)` says if a cell is walkable (default: no wall there). opts: `diagonal`, `limit` |
| `save_game(slot, data)` / `load_game(slot)` | keep a table in a save slot / get it back (nil if empty) |
| `save_info(slot)` / `delete_save(slot)` | `{ time = "Dec 05, 19:44", when = seconds }` or nil / empty the slot |
| `rumble([strength], [frames])` | shake the gamepad (0 to 1, default 0.5 for 12 frames) |
| `controller()` | what the player last used: `"keyboard"`, `"xbox"`, `"playstation"`, `"switch"` or `"gamepad"` |
| `button_name(b)` | what button b is called right now: `"Z"`, `"A"`, `"Cross"`... (for "press Z to start") |
| `btn_keys(b, keys)` | which keyboard keys press button b: `btn_keys(4, { "space", "z" })` |
| `t(key, ...)` | a line of text in the player's language, from **Library > Text** (`text.csv`). `{1}`, `{2}` are filled with the values after the key |
| `language([code])` / `languages()` | choose the language (`language("fr")`) or ask which one; list them all |

## Helpers (less typing)

| Function | Notes |
|---|---|
| `overlap(a, b)` | true when two things touch. Each needs `x`, `y` (and `w`, `h`; `tile_size` if left out) |
| `tile_at(x, y)` | which sprite is on the map at this **pixel** (like `mget`, but in pixels) |
| `flag_at(x, y, [f])` | is flag `f` (0 if left out) on for the tile at this pixel? `if flag_at(p.x, p.y + 16) then` → standing on something solid |

### Scenes and doors (made in the Map tab)

A game can have several maps ("scenes"): the first is `main`, the others have names you pick (`cave`,
`house`). `map()`, `mget`, `objects()` and collision always use the scene you're in.

| Function | What it does |
|---|---|
| `scene([name])` | go to another scene; `scene()` says which one you're in. A scene remembers `mset` changes while the game runs |
| `use_door(t)` | if `t` touches a door (an object with **goes to** set), go to that scene and put `t` at the door there that leads back (or at that scene's `player` object). Returns `true` when it went through. Works again once `t` steps off the door |

Objects keep everything set in the Map tab: a door's `o.to` is the scene it goes to.

### Collision (painted with **Collision** in the Map tab)

Four kinds: `"solid"` (walls and floors), `"platform"` (one-way: land on top, jump up through), `"ladder"`
and `"hazard"`. If a map has no collision painted, tiles with sprite flag 0 count as solid, so older games
keep working.

| Function | What it does |
|---|---|
| `move(t, dx, dy)` | moves `t` (needs `x`, `y`; `w`, `h` default to the sprite size) and stops at walls; lands on platforms when falling. Returns `{ left, right, up, down }` (what it bumped into) and sets `t.on_ground` |
| `is_solid(x, y)` | is there a wall at this pixel? |
| `collision(x, y)` | the kind at this pixel (`"solid"`, `"platform"`, `"ladder"`, `"hazard"`) or `nil` |
| `touching(t, kind)` | does any part of `t`'s box cover that kind? `if touching(p, "hazard") then` |
| `cget(tx, ty)` / `cset(tx, ty, kind)` | read or change one map cell's collision (`cset(tx, ty, nil)` clears it) |
| `after(frames, fn)` | run `fn` later: `after(60, open_door)` = in one second |
| `every(frames, fn)` | run `fn` again and again |
| `cancel(job)` | stop something `after`, `every` or `tween` gave you |
| `tween(t, {x = 200}, frames, [ease])` | slide `t`'s numbers smoothly. `ease`: `"out"` (default), `"in"`, `"inout"`, `"linear"`, `"bounce"` |
| `fade_out(frames, [c])` | cover the screen with colour `c` (0 = black), dissolving pixel by pixel |
| `fade_in(frames)` | uncover it again |

Timers and tweens run by themselves just before `_update`.

**Animated map tiles:** in the Sprites tab, turn **On map** on for an animation. Wherever its first frame
is used as a map tile, it plays by itself (water, lava, flowers...).

**Project colours:** double-click a colour in the Sprites tab to change it. Pixels already painted in that
colour change too, and `cls(12)` / `print(..., 12)` use your new colour.

**TV look:** Settings → **TV look** gives your game soft lines between pixel rows and darker corners.

## More than one script

| Function | Notes |
|---|---|
| `include(name)` | runs another script from your project, like Picotron: `include("enemies/slime")` runs `enemies/slime.lua`. The `.lua` is optional. Whatever that script `return`s comes back, so `local slime = include("slime")` works too |

Make scripts and folders in the Code tab's script list. Everything shares one world: a function made in
`player.lua` can be called from `main.lua` once it's been included. Errors name the script they happened in.

## Debug

`printh(...)` prints to the console. Errors show a friendly box with the line number and a
**Show in code** button.

## Coming soon

a "screen palette" (`pal(a, b, 1)` in PICO-8) isn't supported yet.
