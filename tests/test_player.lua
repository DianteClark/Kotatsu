-- play and test tools: pause / step, the variable list, reloading code into a running game, capturing frames
local projects = require("app.projects")
local Player = require("runtime.player")
local gif = require("lib.gif")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.from_example("cozy-steam")
love.filesystem.write(p.dir .. "/main.lua", [[
speed = 2
function _init() x = 0 hero = { hp = 3, name = "pal" } end
function _update() x += speed end
function _draw() cls(1) rectfill(x % 100, 10, x % 100 + 5, 15, 8) end
]])
local pl = Player.new(p)
for _ = 1, 10 do pl:tick() end
check("runs", pl.env.x == 20)
pl:set_paused(true)
pl:update(1)
check("paused doesn't move", pl.env.x == 20)
pl:step()
check("step moves one frame", pl.env.x == 22)
local vars = {}
for _, v in ipairs(pl:variables()) do vars[v.name] = v.text end
check("variables list", vars.x == "22" and vars.speed == "2" and vars.hero and vars.hero:find("hp=3", 1, true))
check("no Kotatsu commands in the list", vars.spr == nil and vars.cls == nil)

-- change the code while it runs: functions change, x keeps its value
love.filesystem.write(p.dir .. "/main.lua", [[
speed = 2
function _init() x = 0 end
function _update() x += 10 end
function _draw() cls(1) end
]])
check("reload works", pl:reload_code())
pl:step()
check("new code, same game", pl.env.x == 32)

-- capture a frame as palette numbers and turn it into a GIF
pl.dirty = true
pl:render()
local frame, pal = pl:capture_indices()
check("capture size", #frame == pl.W * pl.H)
check("captured colour is palette 1", frame:byte(1) == 1)
local data = gif.encode({ frame, frame }, pl.W, pl.H, pal, 5, 1)
check("gif header", data:sub(1, 6) == "GIF89a" and data:sub(-1) == ";")
pl:stop_audio()
return passed, failed
