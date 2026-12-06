-- Lessons: short, hands-on steps that build up to a tiny game.
--
-- Each lesson makes its own project (so it never touches your games), starting from `starter` code.
-- Each step says what to do, and has a check that runs your game for a moment (pressing buttons for you if
-- needed) and looks at what happened: did x change? is the screen navy? did the score go up?
-- `answer` is the whole of main.lua once the step is done, for when you're stuck.
--
-- check(c) returns true when the step is done, or false plus a friendly hint about what's missing.
-- c.code         main.lua, without comments
-- c.has(pattern) is this Lua pattern somewhere in the code?
-- c.run(frames, press, setup)  run the game for some frames; press = { [1] = true } holds → (right).
--                setup(env) runs after _init, to put things in place first. Returns the game, or nil + error.
-- c.count(game, colour)  how many pixels of a colour are on the screen

local Player = require("runtime.player")
local projects = require("app.projects")
local code_tools = require("app.code_tools")

local lessons = {}

local function strip_comments(src)
  src = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")   -- --[[ long comments ]]
  local out = {}
  for line in (src .. "\n"):gmatch("(.-)\n") do
    -- cut a -- comment, unless the -- is inside a "string"
    local cut = #line + 1
    local q = nil
    local i = 1
    while i <= #line do
      local ch = line:sub(i, i)
      if q then
        if ch == "\\" then i = i + 1          -- skip the escaped character
        elseif ch == q then q = nil end
      elseif ch == '"' or ch == "'" then q = ch
      elseif line:sub(i, i + 1) == "--" then cut = i; break end
      i = i + 1
    end
    out[#out + 1] = line:sub(1, cut - 1)
  end
  return table.concat(out, "\n")
end
lessons.strip_comments = strip_comments

function lessons.context(project)
  local c = {}
  local path = project.dir .. "/main.lua"
  local src = love.filesystem.getInfo(path) and love.filesystem.read(path) or ""
  c.code = strip_comments(src)
  function c.has(pattern) return c.code:find(pattern) ~= nil end
  function c.run(frames, press, setup)
    local pl = Player.new(project)
    local function failed()
      local e = pl.error
      pl:stop_audio()
      return nil, ("Your game stopped with an error%s: %s"):format(
        e.line and (" on line " .. e.line) or "", code_tools.friendly(e.message))
    end
    if pl.error then return failed() end
    if setup then setup(pl.env) end
    pl.input.fake = press or {}
    for _ = 1, frames or 1 do
      if not pl:tick() then break end
    end
    if not pl.error then pl:render() end
    if pl.error then return failed() end
    pl:stop_audio()
    return pl
  end
  function c.count(pl, colour)
    local idx = pl:capture_indices()
    return select(2, idx:gsub(string.char(colour), ""))
  end
  -- run the game once, then call one of your functions: returns true and what it gave back,
  -- or false and a friendly reason (it doesn't exist yet, or it made an error)
  function c.call(name, ...)
    local g, err = c.run(1)
    if not g then return false, err end
    local f = g.env[name]
    if type(f) ~= "function" then return false, ("I can't find a function called %s yet."):format(name) end
    local res = { pcall(f, ...) }
    if not res[1] then return false, ("%s(...) made an error: %s"):format(name, code_tools.friendly(tostring(res[2]))) end
    return true, unpack(res, 2)
  end
  -- the game's world after running a while (for checking variables): c.world(frames) -> env or nil, why
  function c.world(frames, press)
    local g, err = c.run(frames or 1, press)
    if not g then return nil, err end
    return g.env
  end
  return c
end

-- run a step's check safely (a check should never crash Kotatsu, whatever the code does)
function lessons.check(step, project)
  local ok, done, hint = pcall(step.check, lessons.context(project))
  if not ok then return false, "Couldn't check that: " .. tostring(done) end
  return done and true or false, hint
end

local function num(v) return type(v) == "number" end

-- the lessons ---------------------------------------------------------------------------------------
lessons.LIST = {
  {
    id = "hello",
    title = "Hello, screen",
    blurb = "Colours and words: the first things every game draws.",
    starter = [[
-- lesson: hello, screen!
-- _draw runs 60 times a second. everything you see is drawn here.

function _draw()
  cls(0)
end
]],
    steps = {
      {
        text = "`cls(0)` clears the screen to colour 0 (black). Change it to `cls(1)` so the screen turns " ..
               "**navy blue**, then press **Check my work**.",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if c.count(g, 1) > 480 * 270 / 2 then return true end
          return false, "The screen isn't navy yet. Is it cls(1)? (Colour numbers: 0 black, 1 navy, 7 white…)"
        end,
        answer = [[
function _draw()
  cls(1)
end
]],
      },
      {
        text = "Write your name! On the line after `cls(1)`, add `print(\"your name\", 200, 130, 7)`. " ..
               "The numbers are: x (across), y (down) and the colour (7 is white).",
        check = function(c)
          if not c.has("print%s*%(") then return false, "I can't find a print(...) yet." end
          local g, err = c.run(1)
          if not g then return false, err end
          if 480 * 270 - c.count(g, 1) > 15 then return true end   -- writing (in any colour) on the navy
          return false, "I can't see any writing. Is the last number 7? Is x between 0 and 479, y between 0 and 269?"
        end,
        answer = [[
function _draw()
  cls(1)
  print("your name", 200, 130, 7)
end
]],
      },
      {
        text = "Make it yellow: change the last number in `print` to **10**. Try other numbers too (8 red, " ..
               "11 lime, 14 pink), then come back to 10 and check.",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if c.count(g, 10) > 15 then return true end
          return false, "No yellow writing yet: the last number in print(...) should be 10."
        end,
        answer = [[
function _draw()
  cls(1)
  print("your name", 200, 130, 10)
end
]],
      },
    },
  },

  {
    id = "shapes",
    title = "Drawing a picture",
    blurb = "Circles and rectangles: a sunny little scene.",
    starter = [[
-- lesson: drawing a picture
-- the screen is 480 pixels wide and 270 tall. x goes right, y goes DOWN.

function _draw()
  cls(12)  -- sky blue
end
]],
    steps = {
      {
        text = "Add a sun: `circfill(400, 60, 30, 10)`. That's a filled circle at x 400, y 60, " ..
               "30 pixels across from the middle (the radius), in yellow (10).",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if c.count(g, 10) > 1000 then return true end
          return false, "No big yellow circle yet. Did you put circfill(...) after cls(12)? (Things drawn later go on top.)"
        end,
        answer = [[
function _draw()
  cls(12)  -- sky blue
  circfill(400, 60, 30, 10)
end
]],
      },
      {
        text = "Now grass: `rectfill(0, 220, 479, 269, 3)` fills a rectangle from the top-left corner (0, 220) " ..
               "to the bottom-right corner (479, 269) in green (3).",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if c.count(g, 3) > 10000 then return true end
          return false, "Not much green yet. rectfill takes two corners: x1, y1, x2, y2, then the colour 3."
        end,
        answer = [[
function _draw()
  cls(12)  -- sky blue
  circfill(400, 60, 30, 10)
  rectfill(0, 220, 479, 269, 3)
end
]],
      },
      {
        text = "Your turn: draw a **red (8) house** standing on the grass, with `rectfill`. " ..
               "Add a roof, a door or a window in other colours if you like!",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if c.count(g, 8) > 200 then return true end
          return false, "I can't see a red house yet (red is colour 8). Try rectfill(100, 170, 160, 220, 8)."
        end,
        answer = [[
function _draw()
  cls(12)  -- sky blue
  circfill(400, 60, 30, 10)
  rectfill(0, 220, 479, 269, 3)
  rectfill(100, 170, 160, 220, 8)  -- the house
  rectfill(122, 195, 138, 220, 4)  -- the door
end
]],
      },
    },
  },

  {
    id = "moving",
    title = "Things that move",
    blurb = "Variables and _update: make a ball roll across the screen.",
    starter = [[
-- lesson: things that move
-- _init runs once at the start. _update runs 60 times a second, before _draw.

function _init()
  x = 20   -- a variable: a labelled box holding a number
end

function _update()
end

function _draw()
  cls(1)
  circfill(x, 135, 10, 9)
end
]],
    steps = {
      {
        text = "Inside `_update`, add `x += 2`. Every frame, x gets 2 bigger, so the ball rolls right. " ..
               "Press **Play** (F5) to watch it, then check.",
        check = function(c)
          local g, err = c.run(30)
          if not g then return false, err end
          if not num(g.env.x) then return false, "x isn't a number any more. Keep x = 20 in _init." end
          if g.env.x >= 50 then return true end
          if g.env.x < 20 then return false, "The ball rolls left: use x += 2 (plus), not x -= 2." end
          return false, "After half a second x is still " .. g.env.x .. ". Put x += 2 inside _update (between function _update() and its end)."
        end,
        answer = [[
function _init()
  x = 20
end

function _update()
  x += 2
end

function _draw()
  cls(1)
  circfill(x, 135, 10, 9)
end
]],
      },
      {
        text = "The ball rolls away forever! Bring it back: after `x += 2`, add\n" ..
               "`if x > 490 then x = -10 end`\n" ..
               "When it goes off the right side, it jumps back to just past the left side.",
        check = function(c)
          local g, err = c.run(400)
          if not g then return false, err end
          local x = g.env.x
          if num(x) and x > -30 and x < 500 then return true end
          return false, "After a few seconds the ball is at x = " .. tostring(x) .. ", off the screen. Check the if line is inside _update."
        end,
        answer = [[
function _init()
  x = 20
end

function _update()
  x += 2
  if x > 490 then x = -10 end
end

function _draw()
  cls(1)
  circfill(x, 135, 10, 9)
end
]],
      },
    },
  },

  {
    id = "buttons",
    title = "Buttons",
    blurb = "btn() and if: steer a little hero with the arrow keys.",
    starter = [[
-- lesson: buttons
-- btn(0) is true while ← is held. 1 is →, 2 is ↑, 3 is ↓, 4 is Z and 5 is X.

function _init()
  x = 240
  y = 135
end

function _update()
end

function _draw()
  cls(17)
  circfill(x, y, 8, 14)
end
]],
    steps = {
      {
        text = "In `_update`, add\n`if btn(0) then x -= 2 end`\n`if btn(1) then x += 2 end`\n" ..
               "Play the game and use ← and →.",
        check = function(c)
          local r, err = c.run(20, { [1] = true })
          if not r then return false, err end
          local l = c.run(20, { [0] = true })
          local still = c.run(20, {})
          if not (num(r.env.x) and num(l.env.x) and num(still.env.x)) then return false, "x should stay a number." end
          if r.env.x <= still.env.x then return false, "Holding → doesn't move right yet: if btn(1) then x += 2 end" end
          if l.env.x >= still.env.x then return false, "Holding ← doesn't move left yet: if btn(0) then x -= 2 end" end
          if still.env.x ~= 240 then return false, "The hero moves without any buttons: only change x inside the ifs." end
          return true
        end,
        answer = [[
function _init()
  x = 240
  y = 135
end

function _update()
  if btn(0) then x -= 2 end
  if btn(1) then x += 2 end
end

function _draw()
  cls(17)
  circfill(x, y, 8, 14)
end
]],
      },
      {
        text = "Now up and down: do the same with `btn(2)` (↑, y gets smaller) and `btn(3)` (↓, y gets bigger).",
        check = function(c)
          local u, err = c.run(20, { [2] = true })
          if not u then return false, err end
          local d = c.run(20, { [3] = true })
          if not (num(u.env.y) and num(d.env.y)) then return false, "y should stay a number." end
          if u.env.y >= 135 then return false, "Holding ↑ doesn't go up yet. Remember: up means y gets SMALLER." end
          if d.env.y <= 135 then return false, "Holding ↓ doesn't go down yet: if btn(3) then y += 2 end" end
          return true
        end,
        answer = [[
function _init()
  x = 240
  y = 135
end

function _update()
  if btn(0) then x -= 2 end
  if btn(1) then x += 2 end
  if btn(2) then y -= 2 end
  if btn(3) then y += 2 end
end

function _draw()
  cls(17)
  circfill(x, y, 8, 14)
end
]],
      },
      {
        text = "Keep the hero on the screen. At the end of `_update`, add\n" ..
               "`x = mid(8, x, 472)`\n`y = mid(8, y, 262)`\n" ..
               "`mid` picks the middle of three numbers, so x can't go below 8 or above 472.",
        check = function(c)
          for _, t in ipairs({ { 1, "x", 480, ">" }, { 0, "x", 0, "<" }, { 3, "y", 270, ">" }, { 2, "y", 0, "<" } }) do
            local g, err = c.run(400, { [t[1]] = true })
            if not g then return false, err end
            local v = g.env[t[2]]
            if not num(v) then return false, t[2] .. " should stay a number." end
            if (t[4] == ">" and v > t[3]) or (t[4] == "<" and v < t[3]) then
              return false, ("Holding a button for a while, %s ends up at %d: off the screen. Use mid() on %s."):format(t[2], v, t[2])
            end
          end
          return true
        end,
        answer = [[
function _init()
  x = 240
  y = 135
end

function _update()
  if btn(0) then x -= 2 end
  if btn(1) then x += 2 end
  if btn(2) then y -= 2 end
  if btn(3) then y += 2 end
  x = mid(8, x, 472)
  y = mid(8, y, 262)
end

function _draw()
  cls(17)
  circfill(x, y, 8, 14)
end
]],
      },
    },
  },

  {
    id = "coins",
    title = "Collect the coins",
    blurb = "Tables, overlap() and a score: your first real game.",
    starter = [[
-- lesson: collect the coins
-- me and coin are tables: one name holding a few values (me.x, me.y...)

function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
end

function _update()
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
end
]],
    steps = {
      {
        text = "Keep score. In `_init` add `score = 0`. At the end of `_draw` add " ..
               "`print(\"score: \" .. score, 4, 4, 7)` (`..` glues words and numbers together).",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if g.env.score ~= 0 then return false, "I can't find score = 0 in _init." end
          if not c.has("print%s*%(.-score") then return false, "Show the score with print(\"score: \" .. score, 4, 4, 7)." end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
end

function _update()
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
end
]],
      },
      {
        text = "Touching the coin: at the end of `_update`, add\n" ..
               "`if overlap(me, coin) then`\n`  score += 1`\n`  coin.x = rnd(460)`\n`  coin.y = rnd(250)`\n`end`\n" ..
               "`overlap` is true when two things touch, and `rnd(460)` is a random number up to 460, " ..
               "so the coin jumps somewhere new.",
        check = function(c)
          local g, err = c.run(1, {}, function(env)
            if type(env.me) == "table" and type(env.coin) == "table" then env.me.x, env.me.y = env.coin.x, env.coin.y end
          end)
          if not g then return false, err end
          if g.env.score ~= 1 then return false, "When I put you on the coin, the score didn't go up. Is the if inside _update?" end
          if g.env.coin.x == 300 and g.env.coin.y == 100 then return false, "The score goes up, but the coin stays put. Move it with rnd()." end
          local g2 = c.run(30)
          if g2 and g2.env.score ~= 0 then return false, "The score goes up without touching the coin. Check the overlap(me, coin) line." end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
end

function _update()
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
end
]],
      },
      {
        text = "A sound makes it feel good! Make a sound in the **SFX** tab (try a preset), then add " ..
               "`sfx(0)` just after `score += 1`. Play and collect some coins.",
        check = function(c)
          if not c.has("sfx%s*%(%s*%d+%s*%)") then return false, "Add sfx(0) inside the if, after score += 1." end
          local g, err = c.run(1)
          if not g then return false, err end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
end

function _update()
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    sfx(0)
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
end
]],
      },
    },
  },

  {
    id = "time",
    title = "A race against time",
    blurb = "A countdown, and a game over screen with if/else.",
    starter = [[
-- lesson: a race against time
-- the coin game, ready for a timer.

function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
end

function _update()
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
end
]],
    steps = {
      {
        text = "Add a timer. In `_init`: `timer = 600` (that's 10 seconds: 60 frames a second). " ..
               "At the start of `_update`: `timer -= 1`. Show it in `_draw`: " ..
               "`print(\"time: \" .. flr(timer / 60), 400, 4, 7)` (`flr` rounds down).",
        check = function(c)
          local g, err = c.run(60)
          if not g then return false, err end
          if not num(g.env.timer) then return false, "I can't find timer = 600 in _init." end
          if g.env.timer ~= 540 then
            return false, "After one second, timer should be 540 (600 - 60), but it's " .. g.env.timer .. ". Is timer -= 1 in _update?"
          end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
  timer = 600
end

function _update()
  timer -= 1
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
  print("time: " .. flr(timer / 60), 400, 4, 7)
end
]],
      },
      {
        text = "When time runs out, stop the game. At the very start of `_update` (before `timer -= 1`), add\n" ..
               "`if timer <= 0 then return end`\n" ..
               "`return` leaves the function early, so nothing moves any more. Then, at the end of `_draw`:\n" ..
               "`if timer <= 0 then print(\"time's up!\", 200, 130, 8) end`",
        check = function(c)
          local g, err = c.run(700, { [1] = true })
          if not g then return false, err end
          if not num(g.env.timer) then return false, "timer should stay a number." end
          if g.env.timer < 0 then return false, "The timer keeps going below 0. Add if timer <= 0 then return end at the start of _update." end
          if c.count(g, 8) < 15 then return false, "When the time's up, show a message in red (8)." end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
  timer = 600
end

function _update()
  if timer <= 0 then return end
  timer -= 1
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
  print("time: " .. flr(timer / 60), 400, 4, 7)
  if timer <= 0 then print("time's up!", 200, 130, 8) end
end
]],
      },
      {
        text = "Play again: when the time's up and Z is pressed (`btnp(4)`), start over by calling `_init()`. " ..
               "Change the first line of `_update` to\n" ..
               "`if timer <= 0 then`\n`  if btnp(4) then _init() end`\n`  return`\n`end`\n" ..
               "That's a whole game! Try changing the speed, the time or the colours to make it yours.",
        check = function(c)
          local g, err = c.run(620, {}, nil)
          if not g then return false, err end
          if num(g.env.timer) and g.env.timer > 0 then return false, "The timer doesn't seem to run out." end
          g.input.fake = { [4] = true }
          g:tick()
          if g.error then return false, "Pressing Z made an error: " .. tostring(g.error.message) end
          if g.env.timer ~= 600 then return false, "Pressing Z when the time's up doesn't start again. Call _init() when btnp(4)." end
          return true
        end,
        answer = [[
function _init()
  me = { x = 100, y = 135, w = 12, h = 12 }
  coin = { x = 300, y = 100, w = 8, h = 8 }
  score = 0
  timer = 600
end

function _update()
  if timer <= 0 then
    if btnp(4) then _init() end
    return
  end
  timer -= 1
  if btn(0) then me.x -= 2 end
  if btn(1) then me.x += 2 end
  if btn(2) then me.y -= 2 end
  if btn(3) then me.y += 2 end
  if overlap(me, coin) then
    score += 1
    coin.x = rnd(460)
    coin.y = rnd(250)
  end
end

function _draw()
  cls(1)
  rectfill(coin.x, coin.y, coin.x + 7, coin.y + 7, 10)
  rectfill(me.x, me.y, me.x + 11, me.y + 11, 14)
  print("score: " .. score, 4, 4, 7)
  print("time: " .. flr(timer / 60), 400, 4, 7)
  if timer <= 0 then print("time's up! z to play again", 160, 130, 8) end
end
]],
      },
    },
  },
}

-- the courses (app/learn/courses.lua) add their lessons after the first steps above.
-- A lesson step can give `add` (code added at the end) instead of a whole `answer`: the answer is then the
-- starter plus every `add` so far, so answers can never get out of step with each other.
local courses = require("app.learn.courses")
lessons.RANKS = courses.RANKS
for _, rank in ipairs(courses.RANKS) do
  for _, course in ipairs(rank.courses) do
    for _, lesson in ipairs(course.lessons) do
      if type(lesson) == "table" then
        lesson.course = course.id
        local code = lesson.starter
        for _, step in ipairs(lesson.steps) do
          if step.add and not step.answer then
            code = code:gsub("\n*$", "") .. "\n\n" .. step.add:gsub("\n*$", "") .. "\n"
            step.answer = code
          end
        end
        lessons.LIST[#lessons.LIST + 1] = lesson
      end
    end
  end
end
-- (each course lists its lessons by id too, for the Learn page)
for _, rank in ipairs(courses.RANKS) do
  for _, course in ipairs(rank.courses) do
    course.ids = {}
    for _, lesson in ipairs(course.lessons) do course.ids[#course.ids + 1] = type(lesson) == "table" and lesson.id or lesson end
  end
end

function lessons.get(id)
  for i, l in ipairs(lessons.LIST) do
    if l.id == id then return l, i end
  end
end

-- start a lesson: a fresh project with the starter code
function lessons.start(id)
  local l, n = lessons.get(id)
  local p = projects.create(("Lesson %d - %s"):format(n, l.title))
  love.filesystem.write(p.dir .. "/main.lua", l.starter)
  p.data.lesson = { id = id, step = 1 }
  projects.save_data(p)
  return p
end

-- "carry on learning": the lesson project you were last working on, or the next lesson as a new project
function lessons.continue(list)
  local done = lessons.done()
  for _, p in ipairs(list or projects.list()) do      -- (most recent first)
    if p.data.lesson and not done[p.data.lesson.id] then return p end
  end
  for _, l in ipairs(lessons.LIST) do
    if not done[l.id] then return lessons.start(l.id) end
  end
  return lessons.start(lessons.LIST[1].id)
end

-- which lessons have been finished (kept in Kotatsu's settings, so it's the same for every project)
function lessons.done()
  return projects.settings().lessons_done or {}
end

function lessons.mark_done(id)
  local s = projects.settings()
  s.lessons_done = s.lessons_done or {}
  s.lessons_done[id] = true
  projects.save_settings(s)
end

return lessons
