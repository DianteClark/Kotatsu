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
local assets = require("runtime.assets")
assets.save_map(proj.dir, assets.new_map(20, 12), "cave")     -- (for the "go to scene" block)
events.save(proj.dir, e)
local pl = Player.new(proj)
for _ = 1, 600 do
  pl:update(1 / 60)
  pl:render()
  if pl.error then break end
end
check("every block runs without errors", pl.error == nil)
if pl.error then print("  (" .. tostring(pl.error.message) .. " line " .. tostring(pl.error.line) .. ")") end
if pl.error then print(pl.error.message, pl.error.line) end
pl:stop_audio()
-- shooting + every way of moving, in each movement style, compiles and runs
for _, style in ipairs({ "shooter", "platformer", "topdown" }) do
  local e3 = events.default()
  e3.player.move, e3.player.shoot = style, true
  e3.moves = {}
  for i, m in ipairs(events.MOVES) do e3.moves["thing" .. i] = { move = m.id, speed = 1 } end
  e3.moves.coin = { move = "patrol", speed = 2 }
  e3.rules = {
    { when = "timer", arg = 1, actions = { { ["do"] = "spawn", arg = "thing4" } } },
    { when = "hit", arg = "coin", actions = { { ["do"] = "remove" }, { ["do"] = "addvar", arg = "gems", arg2 = 2 } } },
    { when = "var", arg = "gems", arg2 = 4, actions = { { ["do"] = "say", arg = "rich!" } } },
    { when = "touch", arg = "coin", actions = { { ["do"] = "teleport", arg = "coin" } } },
  }
  local ok3, src3 = compiles(e3)
  check(style .. ": shooting + moves compile", ok3)
  if ok3 then
    events.save(proj.dir, e3)
    local pl3 = Player.new(proj)
    -- pretend X is held now and then (instead of reading the real keyboard)
    local f = 0
    pl3.input.update = function(inp)
      f = f + 1
      for i = 0, 5 do inp.held[i] = false; inp.frames[i] = 0 end
      inp.held[5] = (f % 20 < 10)
      inp.frames[5] = inp.held[5] and 1 or 0
    end
    local most_bullets = 0
    for _ = 1, 300 do
      pl3:tick(); pl3:render()
      if pl3.error then break end
      most_bullets = math.max(most_bullets, #(pl3.env.bullets or {}))
    end
    check(style .. ": X shoots", most_bullets > 0)
    check(style .. ": runs 5 seconds", pl3.error == nil)
    if pl3.error then print(pl3.error.message, pl3.error.line) end
    check(style .. ": spawned things", pl3.env.things and #pl3.env.things > 0)
    pl3:stop_audio()
  end
  if style == "shooter" then
    check("shooter bullets go up", src3:find("dy = -6", 1, true) ~= nil)
    check("variables shown", src3:find('print("gems: "', 1, true) ~= nil)
  end
end
return passed, failed
