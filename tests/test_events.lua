-- code-free mode: every WHEN and DO block must turn into Lua that loads
local events = require("app.events")
local pre = require("runtime.preprocess")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local function compiles(e)
  local src = events.generate(e)
  local fn, err = loadstring(pre.process(src), "=main.lua")
  if not fn then print(err); print(src) end
  return fn ~= nil, src
end

-- one rule per trigger, each with every action
local e = events.default()
e.rules = {}
local all_actions = {}
for _, d in ipairs(events.DO) do all_actions[#all_actions + 1] = { ["do"] = d.id, arg = d.default } end
for _, w in ipairs(events.WHEN) do
  e.rules[#e.rules + 1] = { when = w.id, arg = w.default, actions = all_actions }
end
local ok, src = compiles(e)
check("every block compiles", ok)
check("timer counts ticks", src:find("ticks %% 180 == 0", 1, true) ~= nil or src:find("ticks % 180 == 0", 1, true) ~= nil)
check("fall checks map height", src:find("map_height * 16", 1, true) ~= nil)
check("cleared counts things", src:find('count_type("coin") == 0', 1, true) ~= nil)
check("lives start at 3", src:find("lives = 3", 1, true) ~= nil)
check("shake wobbles camera", src:find("rnd(shake)", 1, true) ~= nil)

local init_part = src:match("function _init%(%)(.-)\nend\n")
check("start rule never restarts itself", init_part and not init_part:find("_init()", 1, true))

-- without lives or shake, those lines stay out (less to read)
local plain = events.default()
local ok2, src2 = compiles(plain)
check("default compiles", ok2)
check("no lives when unused", src2:find("lives", 1, true) == nil)
check("no shake when unused", src2:find("shake", 1, true) == nil)

-- top-down with no camera + shake
plain.player.move, plain.player.camera = "topdown", false
plain.rules[1].actions[#plain.rules[1].actions + 1] = { ["do"] = "shake" }
check("top-down + shake compiles", (compiles(plain)))
-- really run a game that uses every block, for 10 seconds of game time
local projects = require("app.projects")
local Player = require("runtime.player")
local proj = projects.from_example("coin-meadow-codefree")
events.save(proj.dir, e)
local pl = Player.new(proj)
for _ = 1, 600 do
  pl:update(1 / 60)
  pl:render()
  if pl.error then break end
end
check("every block runs without errors", pl.error == nil)
if pl.error then print(pl.error.message, pl.error.line) end
pl:stop_audio()
return passed, failed
