-- the game kit: dialogue, menus, state machines, path(), save slots, controllers, translations
local projects = require("app.projects")
local assets = require("runtime.assets")
local Player = require("runtime.player")
local csv = require("runtime.csv")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.create("Kit test", 16)
local function game(code)
  love.filesystem.write(p.dir .. "/main.lua", code)
  local g = Player.new(p)
  g.input.fake = {}
  return g
end
local function press(g, b, frames)
  g.input.fake = { [b] = true }
  for _ = 1, frames or 1 do g:tick() end
  g.input.fake = {}
  g:tick()
end

-- dialogue
local g = game([[
function _init()
  say({ "hello there, traveller", "bye" }, { name = "Owl", done = function() finished = true end })
end
function _update() talk = talking() end
function _draw() cls(0) end
]])
g:tick()
check("say: talking", g.env.talk == true)
for _ = 1, 60 do g:tick() end
g:render()
check("say: box drawn", select(2, g:capture_indices():gsub(string.char(7), "")) > 100)
press(g, 4)
check("say: next line", g.env.talking() and not g.env.finished)
press(g, 4)   -- (first press shows the whole line at once)
press(g, 4)
check("say: done", not g.env.talking() and g.env.finished == true)

local a = game([[
function _init() ask("which way?", { "left", "right" }, function(n, label) went = label end) end
function _draw() cls(0) end
]])
for _ = 1, 40 do a:tick() end
press(a, 3)
press(a, 4)
check("ask: picks", a.env.went == "right")

-- menus
local m = game([[
function _init() m = menu({ "start", { label = "quit", action = function() quit_pressed = true end } }) end
function _update() picked = m:update() or picked end
function _draw() cls(1); m:draw() end
]])
m:tick()
press(m, 2)            -- (up from the first wraps to the last)
press(m, 4)
check("menu: wraps and picks", m.env.picked == "quit" and m.env.quit_pressed == true)
m:render()
check("menu: drawn", select(2, m:capture_indices():gsub(string.char(10), "")) > 10)

-- state machines
local s = game([[
log = {}
function _init()
  game = machine({
    title = { enter = function() add(log, "title") end, update = function(m) if m.time >= 3 then m:go("play", 5) end end },
    play = { enter = function(m, lives) add(log, "play " .. lives) end, exit = function() add(log, "bye") end },
  }, "title")
end
function _update() game:update() end
function _draw() cls(0) end
]])
for _ = 1, 4 do s:tick() end
check("machine: enter, go, args", s.env.game.state == "play" and s.env.log[1] == "title" and s.env.log[2] == "play 5")
check("machine: last and time", s.env.game.last == "title" and s.env.game.time <= 1)
s.env.game:go("title")
check("machine: exit", s.env.log[3] == "bye")
check("machine: unknown state", not pcall(s.env.game.go, s.env.game, "nowhere"))

-- path(): round a wall painted in the Map tab
local map = assets.new_map(10, 6)
for y = 0, 4 do map.collision[y * 10 + 5] = 1 end    -- a wall at x = 4, open at the bottom row
assets.save_map(p.dir, map)
local pg = game("function _draw() cls(0) end")
local route = pg.env.path(1, 1, 8, 1)
check("path: finds a way round", route and #route == 7 + 2 * 4 and route[#route].x == 8 and route[#route].y == 1)
local ok_path = true
for _, c in ipairs(route or {}) do if c.x == 4 and c.y < 5 then ok_path = false end end
check("path: never through the wall", ok_path)
check("path: own rule", #pg.env.path(1, 1, 8, 1, function() return true end) == 7)
check("path: no way", pg.env.path(1, 1, 4, 2) == nil)
check("path: diagonal", #pg.env.path(0, 0, 3, 3, function() return true end, { diagonal = true }) == 3)
check("path: already there", #pg.env.path(2, 2, 2, 2) == 0)

-- save slots
pg.env.save_game(1, { level = 3, coins = 12 })
check("slots: load", pg.env.load_game(1).coins == 12 and pg.env.save_info(1).time ~= "")
check("slots: empty", pg.env.load_game(2) == nil and pg.env.save_info(2) == nil)
pg.env.delete_save(1)
check("slots: delete", pg.env.load_game(1) == nil and pg.env.save_info(1) == nil)

-- controllers
check("controller: keyboard first", pg.env.controller() == "keyboard" and pg.env.button_name(4) == "Z")
pg.env.btn_keys(4, { "space" })
check("btn_keys: new key", pg.env.button_name(4) == "SPACE")
check("btn_keys: unknown key", not pcall(pg.env.btn_keys, 4, "notakey"))
pg.input.last = "playstation"
check("button names: playstation", pg.env.button_name("o") == "Cross")
local fake = { getName = function() return "Nintendo Switch Pro Controller" end }
check("controller kind", require("runtime.input").kind_of(fake) == "switch")
check("rumble: no pad is fine", pcall(pg.env.rumble, 0.5, 10))

-- csv and translations
local rows = csv.parse('key,en,fr\nhello,"Hello, {1}!",Bonjour {1} !\nquote,"say ""hi""",\n\n')
check("csv: quotes and commas", rows[2][2] == "Hello, {1}!" and rows[3][2] == 'say "hi"' and #rows == 3)
check("csv: round trip", csv.write(rows) == 'key,en,fr\nhello,"Hello, {1}!",Bonjour {1} !\nquote,"say ""hi""",\n')
love.filesystem.write(p.dir .. "/text.csv", csv.write(rows))
local tg = game("function _draw() cls(0) end")
check("t: first language", tg.env.t("hello", "Pip") == "Hello, Pip!")
tg.env.language("fr")
check("t: other language", tg.env.t("hello", "Pip") == "Bonjour Pip !" and tg.env.language() == "fr")
check("t: falls back to the first language", tg.env.t("quote") == 'say "hi"')
check("t: unknown key shows the key", tg.env.t("nope") == "nope")
check("t: languages", #tg.env.languages() == 2 and not pcall(tg.env.language, "de"))

-- replays: the same seed and the same presses do exactly the same thing
local code = [[
function _init() x = rnd(100) end
function _update()
  if btn(1) then x += rnd(3) end
  if btn(4) then y = (y or 0) + 1 end
  local mx = mouse()
  if frame_err and time() * 60 >= 30 then boom.x = 1 end
end
function _draw() cls(0) end
]]
local r1 = game(code)
for i = 1, 50 do r1.input.fake = { [1] = i % 3 ~= 0, [4] = i % 7 == 0 }; r1:tick() end
local r2 = game(code)
r2.replaying = nil
r2 = Player.new(p, { replay = r1.tape })
for _ = 1, 50 do r2:tick() end
check("replay: same result", r2.env.x == r1.env.x and r2.env.y == r1.env.y and r2.seed == r1.seed)
r2:tick()
check("replay: hands back control at the end", r2.replay_done and r2.replaying == nil and r2.input.fake == nil)
love.filesystem.write(p.dir .. "/main.lua", "frame_err = true\n" .. code)
local r3 = Player.new(p)
r3.input.fake = {}
for _ = 1, 40 do if not r3.error then r3:tick() end end
check("replay: the run broke", r3.error ~= nil)
local r4 = Player.new(p, { replay = r3.tape, pause_at = r3.frame - 1 })
for _ = 1, 10 do r4:update(1 / 10) end
check("replay: stops just before the error", r4.paused and r4.frame == r3.frame - 1 and not r4.error)
r4:step()
check("replay: step shows it", r4.error ~= nil)

-- lighting
local lt = game("function _init() darkness(1, 1) end\nfunction _draw() cls(7) light(240, 135, 40) end\n")
lt:tick(); lt:render()
local idx = lt:capture_indices()
local white = select(2, idx:gsub(string.char(7), ""))
local W = 480
local function at(x, y) return idx:byte(y * W + x + 1) end
check("light: lit in the middle, dark far away", at(240, 135) == 7 and at(10, 10) == 1 and at(470, 260) == 1)
check("light: a soft round patch", white > 1500 and white < 40 * 40 * 4)
local lt2 = game("function _init() darkness(0.5) end\nfunction _draw() cls(7) end\n")
lt2:tick(); lt2:render()
local half = select(2, lt2:capture_indices():gsub(string.char(7), ""))
check("darkness: half dark is dithered", half > 480 * 270 * 0.35 and half < 480 * 270 * 0.65)
local lt3 = game("function _init() darkness(0.9) darkness(0) end\nfunction _draw() cls(7) end\n")
lt3:tick(); lt3:render()
check("darkness(0) turns it off", select(2, lt3:capture_indices():gsub(string.char(7), "")) == 480 * 270)

-- the speed report finds the busy line
local sp = game("function _update()\n  local s = 0\n  for i = 1, 20000 do s = s + sqrt(i) end\n  x = s\nend\nfunction _draw() cls(0) end\n")
sp:set_profiling(true)
for _ = 1, 20 do sp:tick(); sp.dirty = true; sp:render() end
local best, bestn = nil, 0
for k, n in pairs(sp.profile.lines) do if n > bestn then best, bestn = k, n end end
check("speed: busiest line", best == "main.lua:3" and sp.profile.total > 50)
check("speed: frame times", sp.times and #sp.times > 0 and (sp.update_time or 0) > 0)
sp:set_profiling(false)
check("speed: compiler back on", not jit or jit.status())

for _, x in ipairs({ g, a, m, s, pg, tg, r1, r2, r3, r4, sp, lt, lt2, lt3 }) do x:stop_audio() end
projects.delete(p.id)
return passed, failed
