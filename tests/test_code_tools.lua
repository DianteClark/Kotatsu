-- the code editor's helpers: explain a line, friendly typos, find where a function is made, search
local tools = require("app.code_tools")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
local function has(line, words) local e = tools.explain(line); return e:find(words, 1, true) ~= nil, e end

check("function", has("function jump(height)", "Makes a function (your own command) called jump"))
check("_draw special", has("function _draw()", "Draw everything here"))
check("if btn", has("  if btn(0) then", "button 0 (left) is held down"))
check("one-line if", has("if btnp(4) then p.dy = -5 end", "If button 4 (Z (or C)) was just pressed"))
check("for count", has("for i = 1, 10 do", "Counts with i from 1 to 10"))
check("for all", has("for e in all(enemies) do", "every item in enemies"))
check("+=", has("score += 1", "adds 1 to it"))
check("assign table", has("bullets = {}", "an empty table"))
check("local", has("local speed = 2", "'local' variable"))
check("api call", has('spr(1, x, y)', "Uses spr()"))
check("comment", has("-- hello", "A comment"))
check("end", has("end", "Closes the block"))
check("two statements on one line", has("p.dx = 0; p.dy = 0", "2 things"))
check("while line not split", not tools.explain("while x < 9 do x += 1; y += 1 end"):find("2 things", 1, true))
check("one-line if with two actions", has("if btn(0) then p.dx = -2; p.face = -1 end", "If button 0 (left) is held down"))
check("comparison isn't assignment", not (tools.explain("if a == b then"):find("Stores", 1, true)))

check("no typo in good code", tools.check("x = 1\nfunction f() return x end", "main.lua") == nil)
local e = tools.check("function f()\n  x = 1\n", "main.lua")
check("missing end found", e and e.message:find("needs an 'end'", 1, true) and e.message:find("line 1", 1, true))
local e2 = tools.check("if x == 1\n  y = 2\nend", "main.lua")
check("missing then", e2 and e2.line == 2 and e2.message:find("then", 1, true))
check("+= is fine", tools.check("x = 0\nx += 1", "main.lua") == nil)

local scripts = { ["main.lua"] = { "include(\"player\")", "function _init() hello() end" },
                  ["player.lua"] = { "-- the player", "function hello()", "  x = 1", "end" } }
local p, l = tools.find_definition(scripts, "hello")
check("definition in another script", p == "player.lua" and l == 2)
check("search finds lines", #tools.search(scripts, "HELLO") == 2)
-- every recipe in the drawer compiles, and they all run together for a second without errors
local recipes = require("app.recipes")
local all_code = {}
for _, r in ipairs(recipes) do
  check("recipe compiles: " .. r.name, tools.check(r.code, "recipe") == nil)
  all_code[#all_code + 1] = r.code
end
local projects = require("app.projects")
local Player = require("runtime.player")
local proj = projects.from_example("meadow")
love.filesystem.write(proj.dir .. "/main.lua", table.concat(all_code, "\n") .. [[

function _init()
  p = { x = 40, y = 40, dy = 0 }
  e = { x = 200, y = 100 }
  go(title)
  later(10, function() puff(50, 50, 8) shake(6) talk("hello there") blink(p) end)
end
function _update()
  move4(p, 2)
  fall_and_jump(p, 200)
  move_with_walls(p, 1, 0)
  shoot_update(p)
  chase(e, p, 1)
  particles_update()
  timers_update()
  talk_update()
  current.update()
  save_best(3)
  hit = hits(p, e)
end
function _draw()
  shake_camera()
  follow_camera(p)
  current.draw()
  shoot_draw()
  particles_draw()
  camera()
  if visible(p) then rectfill(p.x, p.y, p.x + 15, p.y + 15, 8) end
  talk_draw()
end
]])
local pl = Player.new(proj)
for _ = 1, 60 do pl:update(1 / 60); pl:render() end
check("all recipes run together", pl.error == nil)
if pl.error then print(pl.error.message, pl.error.file, pl.error.line) end
pl:stop_audio()
return passed, failed
