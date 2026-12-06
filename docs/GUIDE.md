# The Kotatsu Guide

*Make games, one cozy step at a time.*

This guide teaches you Lua, Kotatsu, and how to build all kinds of games. It's written the way people learn
best: **one idea at a time, explained simply first**, then used again and again until it sticks.

- 🧡 **Try this** boxes are tiny challenges. Do them! Breaking and fixing things is how it sticks.
- 🎮 **PICO-8 translation** notes show how something maps to PICO-8 or Picotron, if you know them.
- Every chapter reuses **the loop** (`_init`, `_update`, `_draw`). By the end you'll write it without thinking.

**Contents**

- **Part 1: Lua from zero** (chapters 1–10)
- **Part 2: Kotatsu, tab by tab** (chapters 11–17)
- **Part 3: Recipes: how to make things** (chapters 18–33)
- **Part 4: The craft of making games** (chapters 34–42)
- **Appendix:** cheat sheet

---

# Part 1: Lua from zero

## 1. The loop: how every game works

**Like you're ten:** a game is a flipbook. Sixty times a second, Kotatsu asks your game two questions:
*"What changed?"* and *"What does it look like now?"* Before the first page, it asks once: *"How do we start?"*

```lua
function _init()      -- how do we start? (runs once)
  x = 100
end

function _update()    -- what changed? (60 times a second)
  x += 1
end

function _draw()      -- what does it look like now?
  cls(1)              -- wipe the page (colour 1, dark blue)
  circfill(x, 135, 10, 9)
end
```

Press **F5**. An orange ball slides right. That's a game loop!

- `function name() ... end` is a **function**: a named list of instructions.
- `x = 100` makes a **variable**: a labelled box holding a value.
- `x += 1` means "add 1 to x". (It's short for `x = x + 1`.)

🧡 **Try this:** make it slide left. Make it twice as fast. Make it start at the right edge.

🎮 **PICO-8 translation:** exactly the same three functions. `_update` runs 60 times a second, like `_update60`.

## 2. Variables: labelled boxes

```lua
lives = 3            -- a number
name = "kit"         -- a string (text), in quotes
alive = true         -- a boolean: true or false
speed = 1.5          -- numbers can have decimals
```

Change them any time: `lives -= 1`, `name = "pip"`, `alive = false`.

**local vs global.** A variable made with `local` only lives inside the block where it was made. Without
`local` it's global: every part of your game can see it.

```lua
function _update()
  local wobble = sin(t())   -- only exists during this _update
  y = 135 + wobble * 10     -- y is global; _draw can use it
end
```

Rule of thumb: **use `local` for short-lived helpers**, globals for the big things (player, score, level).

🧡 **Try this:** make a variable `size` and use it as the circle's radius. Then change `size` in `_update`.

## 3. Maths

| Write | Means |
|---|---|
| `a + b`, `a - b`, `a * b`, `a / b` | add, subtract, multiply, divide |
| `a % b` | remainder: `7 % 3` is 1. Great for "every N frames": `if t % 30 == 0 then` |
| `a ^ b` | power: `2 ^ 3` is 8 |
| `flr(x)` | round down: `flr(3.7)` is 3 |
| `abs(x)` | distance from zero: `abs(-5)` is 5 |
| `min(a, b)`, `max(a, b)`, `mid(a, b, c)` | smallest, biggest, the one in the middle |
| `rnd(10)` | a random number from 0 up to (not including) 10 |
| `sin(a)`, `cos(a)` | waves and circles. Angles are in **turns**: 0.25 = a quarter turn |

`mid` is a hero: `x = mid(0, x, 480 - 16)` keeps x on the screen.

🧡 **Try this:** `circfill(240 + cos(t()) * 50, 135 + sin(t()) * 50, 6, 10)` makes a ball orbit. Why?

## 4. Deciding: if, then, else

```lua
if x > 480 then
  x = 0
elseif x < 0 then
  x = 480
else
  -- nothing special
end
```

Comparisons: `==` equal, `!=` not equal (or `~=`), `<`, `>`, `<=`, `>=`.
Combine with `and`, `or`, `not`: `if alive and lives > 0 then`.

Short version on one line: `if btn(0) then x -= 2 end`.

🧡 **Try this:** make the ball bounce off both edges by flipping a `dx` variable: `dx = -dx`.

## 5. Repeating: loops

```lua
for i = 1, 10 do           -- i counts 1, 2, 3 ... 10
  circfill(i * 40, 135, 5, i)
end

for i = 10, 1, -1 do end   -- count down
while lives > 0 do ... end -- repeat while something is true (careful: must end!)
```

🧡 **Try this:** draw a 10×10 grid of dots with two loops, one inside the other.

## 6. Tables: lists and things

A **table** holds many values. Two flavours, often mixed:

```lua
-- a list (numbered from 1)
fruit = { "mikan", "apple", "pear" }
print(fruit[1])            -- mikan
add(fruit, "plum")         -- put on the end
del(fruit, "apple")        -- take out
print(#fruit)              -- how many: 3

-- a thing with named parts
player = { x = 100, y = 50, hp = 3 }
player.x += 2
```

**Lists of things** are how games keep track of bullets, enemies and coins:

```lua
bullets = {}
add(bullets, { x = 100, y = 200 })

for b in all(bullets) do   -- visit each one
  b.y -= 4
  if b.y < 0 then del(bullets, b) end   -- safe to delete inside all()
end
```

🎮 **PICO-8 translation:** `add`, `del`, `all`, `count` behave the same.

🧡 **Try this:** every time you press Z (`btnp(4)`), add a ball at a random x. Make them all fall.

## 7. Functions: your own commands

```lua
function draw_star(x, y, c)
  line(x - 4, y, x + 4, y, c)
  line(x, y - 4, x, y + 4, c)
end

function dist(ax, ay, bx, by)
  return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)   -- return gives an answer back
end
```

Make a function whenever you write the same few lines twice. Good names make code read like a story.

## 8. Text and strings

```lua
print("score: " .. score, 8, 8, 7)   -- .. glues strings together
local name = "kit"
print(#name)                          -- length: 3
print(sub(name, 1, 1))                -- first letter: k
```

## 9. Input

| Button | Number | Keys |
|---|---|---|
| left / right / up / down | 0 / 1 / 2 / 3 | arrows |
| O | 4 | Z, C, N |
| X | 5 | X, V, M |

`btn(b)` = held right now. `btnp(b)` = just pressed (repeats if held). You can also write `btn("left")`.
`mouse()` gives `x, y, buttons`. `key("space")` checks any key.

## 10. Errors are friends

When something breaks, Kotatsu shows **which line** and **what went wrong**, with a **Show in code** button.

| Message says | Usually means |
|---|---|
| `attempt to index a nil value` | you used `thing.x` but `thing` doesn't exist (typo? not made yet?) |
| `attempt to perform arithmetic on a nil value` | a variable used in maths was never given a value |
| `'end' expected` | an `if`, `for` or `function` is missing its `end` |
| `attempt to call a nil value` | a function name is misspelled, or not made yet |

Read the line, look one line up, and check spelling. Use `printh(x)` to print values to the console.

---

# Part 2: Kotatsu, tab by tab

## 11. Projects

The home screen lists your projects (most recent first) and the examples. **New Project** makes a folder
with `main.lua` and a starter. Everything is saved as plain files you can open with other tools too.

- **Ctrl+S** saves. Pressing **Play** (F5) saves first. Closing the window saves too.
- The orange dot next to the name means "unsaved changes".
- **Hover a project** for **Rename** and **Delete**. Delete asks first and can't be undone.
- **Where are my files?** In Kotatsu's own folder, so updating Kotatsu never touches them.
  **Open Projects Folder** takes you there. Each project is one folder.
  - Windows: `%APPDATA%\kotatsu\projects` (paste it into File Explorer's address bar)
  - Mac: `~/Library/Application Support/kotatsu/projects`
  - Linux: `~/.local/share/kotatsu/projects`
- **Themes:** the coloured dots at the bottom left of the home screen change Kotatsu's colours.
- **UI size:** make everything bigger or smaller (also **Ctrl+=** / **Ctrl+-** anywhere).
- **Hover** any button for a moment to see what it does.
- **This guide is inside Kotatsu:** press **F1** (or **Guide**, top right) to read it beside your work.
  Search for a word, and press **Put in my code** under any example to try it.
- **Lessons** (in the guide): short steps that build a real game, and **Check my work** tells you how
  you're doing. Each lesson is its own project.
- **Jam ideas** (in the guide): a random idea when you don't know what to make, with an optional timer.
- **Readable text** (home screen): easier-to-tell-apart letters everywhere in Kotatsu.
- **Keyboard shortcuts** (home screen): see them all, and change Play, Save and friends to keys you like.
- **Your games' pictures** on the home screen are taken when you stop playing.
- **Updates:** when a new Kotatsu is out, the home screen says so. **Update now**, then **Restart now**.
- **Oops, I broke it!** Settings → **Safety** → **Time machine** lists a copy from every save. **Go back to this**,
  and your newer version is kept too, so you can always come back.
- **Sharing a project** (not just the game): Settings → **Safety** → **Save project as .zip**. Your friend drops the .zip
  onto Kotatsu and it appears on their home screen. **Copy** on a project card makes a copy to experiment in.
- **Sharing your game on the web:** Settings → **Share** → **For the web**, then upload the .zip to itch.io
  (see docs/EXPORT.md).

## 12. Code

**Several scripts.** The list on the left holds your scripts. `main.lua` is where your game starts. Make more
with **+ Script** (and **+ Folder** to keep them tidy), then run one from `main.lua`:

```lua
include("player")          -- runs player.lua
include("enemies/slime")   -- runs slime.lua in the enemies folder
```

A good habit: one script per "thing" (player, enemies, levels) or per scene (title, play, game over).
**Ctrl+B** (or the « button) hides the list when you want more room; drag its edge to make it wider.
Scripts you open get **tabs** along the top.

**Helpers that make code friendlier:**

- **Right-click any line** to read what it does in plain English.
- A **red squiggle** appears under a typo a moment after you stop typing, with a note at the bottom
  saying what's wrong ("The 'function' on line 3 needs an 'end'"). **Show me** jumps to it.
- **Ctrl+click** (or **F12**) a name to jump to where it's made, even in another script.
- Click the **▾** next to a `function`, `if` or `for` to **fold** it away; click **…** to open it again.
- **Ctrl+H** finds and replaces. In the command palette, **#word** searches every script.
- **Ctrl+D** with a word selected also selects the next copy of it. Press it a few times, then type:
  every copy changes at once. Esc stops.
- **Recipes:** in the command palette, type "recipe" to drop in a ready-made, commented helper
  (moving, jumping, walls, shooting, hitting, chasing, camera, sparkles, shake, talking, scenes,
  high score, timers, blinking).

Type, select with Shift or the mouse, Ctrl+C/X/V, Ctrl+Z/Y. Lines snap to the right indent; `end` and `else`
snap back when you press Enter. **Autocomplete** pops up as you type (Tab to accept). **Hover** a function to
see what it does. **Ctrl+F** finds. **Ctrl+/** comments lines in or out. **Ctrl+D** duplicates a line.

**Can't remember a shortcut? Press Ctrl+Shift+P.** It's the *command palette*: type a few letters
("exp lov", "flip", "grid") and press Enter. Two tricks: `:30` jumps to line 30, and `@` lists every
function in your code, so `@draw` takes you straight to `_draw`. It works on every tab.
- **Snippets** (bottom of the script list): your own bits of code, for every project. Select some code,
  right-click, **Save selection as a snippet**; later, type its name and press **Tab**.
- **Bring in a script…** (bottom of the script list) copies scripts from your other projects into this one.
  Handy for helpers you've already written. Only the code comes across, not the sprites or sounds.

## 13. Sprites

Pick a sprite on the sheet (in the panel on the right), draw it big in the middle. Tools: **B** pencil, **E** eraser, **G** fill,
**L** line, **R** rectangle, **O** circle, **I** picker. Right-click picks a colour. **H/V** flip.

- **Flags:** the 8 dots under the palette. Flag 0 usually means "solid", flag 1 "deadly", it's up to you.
- **Animations** (in the panel on the right): pick the first frame, then **New animation**, then set frames
  and speed. Draw the next frames to its right. Every animation is in the list with a little moving preview
  (and a search box once you have lots). **Onion skin** (above the canvas) shows the previous frame faintly.
- **Sprite 0 is the empty map tile**, so start drawing at sprite 1.
- **Big sprites:** the **1×1 / 2×2 / 4×4** buttons above the canvas make a sprite bigger, on the same sheet.
  `spr(n, x, y)` draws the whole thing.
- **Layers** (in the panel on the right): **+** adds one. Draw the outline on one layer and the colours on another;
  ◉ hides a layer while you work. The game sees them all flattened together.
- **Select (S):** drag a box around some pixels, then drag them somewhere else. **H**/**V** flip them,
  **T** turns them, **Enter** puts them down. Copy and paste work on selections too.
- **Size 1 2 3**, **Mirror** (perfect for faces: draw the left half, get the right free) and **Dither**
  (a checkerboard of pixels, for shading).
- **Frames:** under the canvas, the chosen animation's frames in a row. Click one to draw it; **+** adds the
  next one as a copy.
- **The side panel** (Sheet, Animations, Layers): click a heading to fold that part away, drag the panel's
  edge to make it wider, or **»** to fold the whole panel for a bigger canvas. Kotatsu remembers how you left it.
- **Drawing in Aseprite?** Drag the `.aseprite` file (or a `.png`) onto the Kotatsu window. Each frame goes
  into an empty spot on the sheet, colours snap to the palette, and each **tag** becomes an animation with the
  same name. Keep Aseprite open: every time you save there, Kotatsu updates the sprites by itself.
  A 32×32 picture takes 2×2 cells: draw it with `spr(n, x, y, 2, 2)`.

## 14. Map

Pick tiles on the sheet (drag for a multi-tile stamp) and paint. **B** brush, **E** eraser, **G** fill,
**R** rectangle, **T** terrain, **J** objects. Right-click picks a tile.

- **Moving around:** the wheel scrolls (Shift+wheel sideways), **Ctrl+wheel** zooms, Space+drag moves.
  The **minimap** in the corner shows the whole map: click or drag on it to jump. **Fit map** zooms out
  until everything fits (down to 25%).
- **Map size:** in the **Map size** section of the panel, 16 tiles at a time (undo works).
- The « » button folds the side panel away for more room; drag its edge to resize it.

- **Layers:** **+** adds one (e.g. "deco" for flowers behind everything).
- **Terrain:** draw 16 tiles in a row (see Chapter 25), pick the first, **Make terrain**, then paint.
- **Objects:** type a kind (`player`, `coin`, `door`) and click. Your code reads them with `objects("coin")`.
- **Scenes:** more than one map in a game (a cave, a house, level 2). **New scene** in the panel's
  **Scenes** section; click a scene to edit it. In code, `scene("cave")` goes there.
- **Doors:** pick the **Object** tool, set **goes to** to a scene, and place it. `use_door(p)` in your
  `_update` takes the player through, arriving at the door that leads back. Code-free games use doors by
  themselves, and there's a **go to scene** block too.
- **Collision:** press **Collision** (next to the layers) and paint where things are **Solid**, one-way
  **Platforms**, **Ladders** and **Hazards**, separately from the art (so a pretty tile can be a wall or
  not). In your code, `move(p, dx, dy)` moves and stops at walls, and `touching(p, "hazard")` checks spikes.
  Code-free games use it all by themselves: ladders climb, and there's a **player touches hazard** rule.
  Older projects: **Walls from flag 0** paints Solid wherever a tile has flag 0.
- The dashed box is one screen (480×270).

**Debug view:** while your game plays, press **Debug** (or **F10**): every table with an `x` and `y` gets a
box and its name, and painted collision shows up. If something "should have hit", you'll see why.

**Screen and colours:** pick them in **New Project**, or later in **Settings → Game**: PICO-8's 128×128,
the Game Boy's 160×144 and 4 greens, 1-bit black and white... Colour numbers keep working in every set.

## 15. SFX

64 sounds × 32 notes. Drag in the big area for pitch, drag the bottom row for volume, right-drag to silence.
Choose a **pen wave** and **effect** first. Try the **presets**, then tweak. Space plays. In code: `sfx(3)`.

## 15½. Playing notes with your keyboard

In SFX and Music, the keyboard is a piano: **A W S E D F T G Y H U J K** (the A row is the white keys,
the row above the black ones). **Z** / **X** move an octave down / up. In Music, turn on **Record** and
every note you play is written at the blue cursor. Not sure which notes sound good together? The
**chord** buttons drop in a whole chord; try **C F G C** or **Am F C G** across a pattern.

Got a sound file? Drop a .wav, .ogg or .mp3 on the window and play it with `sound("name")`.

## 16. Music

A piano roll: click to add notes (drag right for longer), click again to remove. Pick an instrument
(1–7). Add patterns to the **Song** row in order. Space plays a pattern, Shift+Space the song.
In code: `music(0)` starts the song, `music(-1)` stops.

## 16½. Playing and testing

- **F5** plays your game. **◧** (or **Shift+F5**) plays it *beside* the editors: change a sprite or a tile
  and the running game changes too. Press **Ctrl+S** and your new code drops into the game without
  restarting (a great way to tune jump height!). Click the game to play it; click the editors to type.
- **F7** pauses, **F8** moves one frame at a time. Turn on **Variables** to watch your numbers change:
  the best way to understand a bug is to *see* it.
- **F6** saves a screenshot and **F9** records a GIF (up to 15 seconds) to share.
- **speed** in the corner shows how hard the game works. Under 100% means it runs at full speed.

## 17. Events (code-free) and Settings

**Events:** make a game from WHEN → DO rules (Chapter 32). **Show me the code** opens the Lua it writes,
which is a great way to learn.

**Settings:** turn on a **code limit** (8192 tokens = PICO-8's) for a fun challenge, see the **budget meter**,
and **Export .love** to share your game (see docs/EXPORT.md).

---

# Part 3: Recipes: how to make things

Each recipe is small and complete. Paste it into a new project, press F5, then change it.

## 18. Moving a character (with screen edges)

```lua
function _init()
  p = { x = 232, y = 127, speed = 2 }
end

function _update()
  if btn(0) then p.x -= p.speed end
  if btn(1) then p.x += p.speed end
  if btn(2) then p.y -= p.speed end
  if btn(3) then p.y += p.speed end
  p.x = mid(0, p.x, 480 - 16)
  p.y = mid(0, p.y, 270 - 16)
end

function _draw()
  cls(3)
  rectfill(p.x, p.y, p.x + 15, p.y + 15, 9)
end
```

🧡 **Try this:** draw a sprite instead: `spr(1, p.x, p.y)`. Flip it when moving left (6th argument of `spr`).

## 19. Smooth movement: speed and friction

Instead of jumping straight to full speed, **push** a velocity and let friction slow it:

```lua
function _update()
  if btn(0) then p.dx -= 0.4 end
  if btn(1) then p.dx += 0.4 end
  p.dx *= 0.85                  -- friction: keep 85% each frame
  p.x += p.dx
end
```

(Give `p` a `dx = 0` in `_init`.) Smaller friction numbers = icier.

## 20. Gravity and jumping

```lua
function _init()
  p = { x = 100, y = 100, dy = 0, ground = false }
end

function _update()
  p.dy += 0.35                       -- gravity pulls down a little more each frame
  p.y += p.dy
  if p.y > 220 then                  -- the floor
    p.y, p.dy, p.ground = 220, 0, true
  end
  if p.ground and btnp(4) then       -- jump only when standing
    p.dy = -6
    p.ground = false
  end
end

function _draw()
  cls(12)
  rectfill(0, 236, 479, 269, 4)
  rectfill(p.x, p.y, p.x + 15, p.y + 15, 8)
end
```

🧡 **Try this:** "variable jump height": if Z is released while going up (`not btn(4) and p.dy < 0`),
multiply `p.dy` by 0.5. Feel the difference!

## 21. Solid tiles (collision with the map)

Turn on **flag 0** for your wall/ground sprites. Then ask the map "is this pixel solid?":

```lua
function solid(x, y)
  return fget(mget(flr(x / 16), flr(y / 16)), 0)
end
```

Move one axis at a time and undo the move if you hit something:

```lua
p.x += p.dx
if solid(p.x + 2, p.y + 8) or solid(p.x + 13, p.y + 8) then p.x -= p.dx end

p.y += p.dy
p.ground = false
if p.dy > 0 and (solid(p.x + 3, p.y + 16) or solid(p.x + 12, p.y + 16)) then
  p.y = flr((p.y + 16) / 16) * 16 - 16   -- snap onto the tile
  p.dy, p.ground = 0, true
end
```

This is exactly what the **Meadow** example does. Open it and read along.

## 22. Shooting

```lua
function _init()
  p = { x = 232, y = 240 }
  bullets = {}
  cooldown = 0
end

function _update()
  if btn(0) then p.x -= 3 end
  if btn(1) then p.x += 3 end
  cooldown -= 1
  if btn(4) and cooldown <= 0 then
    add(bullets, { x = p.x + 7, y = p.y })
    cooldown = 8                -- frames between shots
    sfx(0)
  end
  for b in all(bullets) do
    b.y -= 6
    if b.y < -10 then del(bullets, b) end
  end
end

function _draw()
  cls(0)
  for b in all(bullets) do rectfill(b.x, b.y, b.x + 1, b.y + 5, 10) end
  rectfill(p.x, p.y, p.x + 15, p.y + 10, 12)
end
```

## 23. Hitting things (box overlap)

Two boxes overlap if each one starts before the other ends, on both axes:

```lua
function hit(ax, ay, aw, ah, bx, by, bw, bh)
  return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end
```

Use it everywhere: bullets vs enemies, player vs coins, player vs spikes. The **Shmup** example is built on it.

## 24. Enemies that think a little

Simple brains go a long way:

```lua
-- walker: goes back and forth
e.x += e.dir
if e.x < e.left or e.x > e.right then e.dir = -e.dir end

-- chaser: moves toward the player
if p.x > e.x then e.x += 0.6 else e.x -= 0.6 end

-- shooter: fires every 90 frames
e.t += 1
if e.t % 90 == 0 then add(enemy_bullets, { x = e.x, y = e.y, dy = 2 }) end

-- aimer: shoots right at the player
local a = atan2(p.x - e.x, p.y - e.y)
add(enemy_bullets, { x = e.x, y = e.y, dx = cos(a) * 2, dy = sin(a) * 2 })
```

## 25. Auto-tiling terrain

Draw 16 tiles in one row of the sheet. Each tile is for a different set of **same-terrain neighbours**:
up = 1, right = 2, down = 4, left = 8, added up. So tile `first + 0` is a lonely block, `first + 4` has
ground only below it (a top edge), `first + 15` is surrounded (the middle). Make the terrain in the Map tab and
paint: edges fix themselves. (The Meadow example's grass uses sprites 16–31.)

## 26. Animation

Make an animation in the Sprites tab, then:

```lua
spr(anim("walk"), p.x, p.y)                 -- plays by itself
if p.dx == 0 then spr(1, p.x, p.y) end      -- standing still: a single frame
```

Your own timing: `anim("walk", my_counter)`.

Big animations (say a 32×32 slime from Aseprite) work the same, just say how many cells wide and high:
`spr(anim("bounce"), x, y, 2, 2)`.

## 27. Camera and big levels

```lua
camera(p.x - 240, p.y - 135)    -- keep the player in the middle
map()
spr(1, p.x, p.y)
camera()                         -- reset before drawing the score, so it stays put
print("score " .. score, 8, 8, 7)
```

Stop the camera at the map's edge with `max(0, ...)`.

## 28. Game states: title, play, game over

```lua
function _init() state = "title" end

function _update()
  if state == "title" then
    if btnp(4) then start_game(); state = "play" end
  elseif state == "play" then
    update_play()
    if lives <= 0 then state = "over" end
  elseif state == "over" then
    if btnp(4) then state = "title" end
  end
end
```

Do the same in `_draw`. Every finished game needs this. The Shmup has a full version.

**Scenes in their own scripts.** When a game grows, give each scene a script and a little table:

```lua
-- scenes/title.lua
title = {}
function title.update() if btnp(4) then go(play) end end
function title.draw() cls(1) print("my game!", 200, 120, 7) end
```

```lua
-- main.lua
include("scenes/title")
include("scenes/play")

function go(scene) current = scene if scene.start then scene.start() end end
function _init() go(title) end
function _update() current.update() end
function _draw() current.draw() end
```

Now `go(play)` switches scenes, and each scene's code lives in its own file.

## 29. Saving a high score

```lua
local saved = fetch("best")
best = saved and saved.score or 0
-- later, when the game ends:
if score > best then best = score; store("best", { score = best }) end
```

## 30. Particles (juice!)

```lua
function boom(x, y, c)
  for i = 1, 16 do
    local a = rnd(1)
    add(parts, { x = x, y = y, dx = cos(a) * rnd(3), dy = sin(a) * rnd(3), life = 20 + rnd(20), c = c })
  end
end

-- update
for q in all(parts) do
  q.x += q.dx; q.y += q.dy; q.dy += 0.05; q.life -= 1
  if q.life <= 0 then del(parts, q) end
end

-- draw
for q in all(parts) do pset(q.x, q.y, q.c) end
```

Call `boom(x, y, 9)` when something breaks. Add a tiny screen shake: `camera(rnd(4) - 2, rnd(4) - 2)` for a few frames.

## 30½. Recolouring with pal()

One sprite, many colours: `pal(9, 12)` draws every orange (9) pixel as blue (12) until you call `pal()`.
Great for team colours, a flash when hit (`pal(9, 7)` for a few frames), or a night-time palette.
`palt(9, true)` hides orange pixels instead.

## 30¾. Helpers: less typing

```lua
if overlap(p, coin) then score += 1 end           -- touching? (boxes of tile_size, or set w and h)
if flag_at(p.x + 8, p.y + 16) then p.ground = true end   -- is there a wall/floor (flag 0) under me?
after(60, function() door_open = true end)        -- in one second
tween(p, { x = 200 }, 30, "bounce")               -- slide to x = 200 over half a second, with a bounce
fade_out(30) after(30, function() go(title) fade_in(30) end)   -- a smooth scene change
```

## 31. Talking and dialogue boxes

```lua
lines = { "hi there!", "the cave is north.", "take this lamp." }
line_i = 0   -- 0 means "not talking"

-- update: start or advance
if btnp(4) and near_npc then line_i = (line_i % #lines) + 1 end

-- draw
if line_i > 0 then
  rectfill(20, 200, 460, 255, 0)
  rect(20, 200, 460, 255, 7)
  print(lines[line_i], 32, 214, 7)
end
```

Typewriter effect: show `sub(text, 1, flr(chars))` and grow `chars` each frame.

## 32. Code-free games (Events)

Open **Coin Meadow (code-free)** (a platformer) or **Pixel Pal (code-free)** (top-down). The Events tab says: *WHEN player touches "coin" → DO remove it, add 1 to
score, play sound 3*. Press **Show me the code** and find those exact lines. Each block = a few lines of Lua.
When you outgrow blocks, press **Switch to code** and keep going by hand.

Click any orange WHEN block or DO block to pick a different one from the list. Some favourites:

| Idea | WHEN | DO |
|---|---|---|
| A win message | none left of `coin` | say "you win!" · shake screen |
| Spikes hurt | player touches `spike` | add to lives -1 · back to start |
| Falling into a pit | player falls off | add to lives -1 (back to start happens by itself) |
| A ticking world | every 5 seconds | play sound 2 |

Lives start at the number on the left (3) and show as little hearts; at 0 the game starts over.

**Action games without code:** open **Shmup (code-free)**. The player moves like a **Shooter** with
**Shooting on**; aliens **fly down** and the UFO **chases** you (set under "Things in your map").
*every 1 second → make a alien* sends the waves; *bullet hits alien → remove it, add 10 to score*.
Doors: put two objects, say `door_a` and `door_b`, then *player touches door_a → move player to door_b*.

## 33. Recipes by genre

| Genre | Start from | Key recipes |
|---|---|---|
| Platformer | Meadow | 20 gravity, 21 solid tiles, 26 animation, 27 camera |
| Shmup | Shmup | 22 shooting, 23 hits, 24 enemies, 30 particles |
| Top-down adventure | new project | 18 movement, 21 solid tiles (all four sides), 31 dialogue |
| Puzzle (grid) | new project | store the board in a table of tables: `board[y][x]`; move in whole tiles |
| Roguelike | new project | grid + turns: only update enemies after the player moves |
| Racing | new project | road drawn line by line with `line()`; speed + steering |
| Rhythm | new project | `music()` + `time()`: compare a press with the beat time |
| Tower defense | new project | paths as a list of points; enemies walk point to point |

---

# Part 4: The craft of making games

Every area matters, but not all at once. The list below goes from "most important for a first game" downward.

## 34. Finish small games ⭐⭐⭐⭐⭐

The biggest skill is **finishing**. Start with games you can finish in a weekend: one mechanic, one screen,
a start and an end. A finished tiny game teaches more than a giant unfinished one.

## 35. Game design: the core loop ⭐⭐⭐⭐⭐

Ask: *what does the player do over and over, and why is it fun?* (Jump, collect, dodge, shoot, solve.)
Make that one action feel great before adding anything else. Then add **goals** (collect 11 coins),
**challenge** (enemies, timers) and **rewards** (sounds, score, new areas).

## 36. Game feel ("juice") ⭐⭐⭐⭐

Small touches make a game feel alive: sounds on every action, particles, a little screen shake,
squash and stretch, flashes when hit, a short freeze on big hits. Kotatsu makes these easy. Use them.

## 37. Playtesting ⭐⭐⭐⭐

Watch someone else play **without helping**. Where do they get stuck? What do they ignore? What makes them
smile? Fix the biggest problem, then test again.

## 38. Art ⭐⭐⭐

Pick a small palette and stick to it. Make the player easy to see against the background (contrast!).
Silhouettes matter more than detail. Animate the most important thing first: the player.

## 39. Sound and music ⭐⭐⭐

Sound is half of game feel. Every action should make a sound. Music sets the mood: try a slow Pad for
cozy, fast Pluck and Kick for action. Keep sound effects short.

## 40. Levels ⭐⭐⭐

Teach without words: introduce one idea safely, then test it, then twist it. Give players a moment to
breathe between hard parts. The dashed one-screen box in the Map tab helps you see what the player sees.

## 41. Writing and story ⭐⭐

Short and clear beats long. A single line ("the cave is north") can give a whole world a feeling.

## 42. Sharing ⭐⭐

Export a `.love` (Settings), put it on itch.io, show friends. Feedback is fuel. Make the next one.

---

# Appendix: cheat sheet

```text
LOOP     _init() once · _update() 60/s · _draw() after updates
DRAW     cls(c) pset(x,y,c) line(x0,y0,x1,y1,c) rect/rectfill(x0,y0,x1,y1,c) circ/circfill(x,y,r,c)
         print(s,x,y,c) font("small") text_width(s) spr(n,x,y,[w,h],[fx],[fy]) sspr(...)
         camera(x,y) clip(x,y,w,h) color(c) pal(a,b) palt(c,true)
MAP      map([tx,ty],[sx,sy],[tw,th],[flag],[layer]) mget(x,y) mset(x,y,n) fget(n,f) fset(n,f,on)
         objects([kind]) anim(name)
INPUT    btn(b) btnp(b)  0← 1→ 2↑ 3↓ 4=O(z) 5=X(x)  key(name) mouse()
SOUND    sfx(n) sfx(-1) music(n) music(-1)
MATHS    flr ceil abs sqrt min max mid sgn sin cos atan2 rnd srand time()
TABLES   add del deli count all foreach   STRINGS sub chr ord split tostr tonum ..
SAVE     store(name,value) fetch(name)    DEBUG printh(...)
EXTRAS   x += 1   x -= 1   x *= 2   a != b
COLOURS  0 black 1 navy 2 plum 3 green 4 brown 5 grey 6 silver 7 white 8 red 9 orange
         10 yellow 11 lime 12 sky 13 lavender 14 pink 15 peach (16-31: darker / warmer shades)
```

Happy making. ☕
