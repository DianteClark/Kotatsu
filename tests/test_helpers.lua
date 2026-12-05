-- game helpers: overlap, tile_at / flag_at, after / every / tween, fades, tile animations, project colours
local projects = require("app.projects")
local Player = require("runtime.player")
local palette = require("runtime.palette")
local export = require("app.export")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.from_example("meadow")
love.filesystem.write(p.dir .. "/main.lua", [[
function _init()
  a, b, c = { x = 0, y = 0 }, { x = 10, y = 10 }, { x = 40, y = 0 }
  hits_ab, hits_ac = overlap(a, b), overlap(a, c)
  later_ran, ticks = false, 0
  after(30, function() later_ran = true end)
  every(10, function() ticks += 1 end)
  box = { x = 0 }
  tween(box, { x = 100 }, 20, "linear")
  stopped = every(5, function() never = true end)
  cancel(stopped)
end
function _update() end
function _draw() cls(1) end
]])
local pl = Player.new(p)
check("overlap", pl.env.hits_ab == true and pl.env.hits_ac == false)
for _ = 1, 10 do pl:tick() end
check("tween halfway", math.abs(pl.env.box.x - 50) < 0.01)
for _ = 1, 10 do pl:tick() end
check("tween done", pl.env.box.x == 100)
check("after not yet", pl.env.later_ran == false)
for _ = 1, 10 do pl:tick() end
check("after ran", pl.env.later_ran == true)
check("every ran 3 times", pl.env.ticks == 3)
check("cancel", pl.env.never == nil)

-- tile_at / flag_at on meadow's map (the ground is solid)
local ground_y
for ty = 0, pl.map.height - 1 do
  local n = pl.env.mget(2, ty)
  if n ~= 0 and pl.env.fget(n, 0) then ground_y = ty; break end
end
check("tile_at", ground_y and pl.env.tile_at(2 * 16 + 5, ground_y * 16 + 5) == pl.env.mget(2, ground_y))
check("flag_at solid ground", ground_y and pl.env.flag_at(2 * 16 + 5, ground_y * 16 + 5) == true)

-- fading covers the screen with the colour, a bit more each frame
love.filesystem.write(p.dir .. "/main.lua", "function _init() fade_out(10, 8) end\nfunction _draw() cls(1) end")
pl = Player.new(p)
for _ = 1, 5 do pl:tick() end
check("fading half way", math.abs(pl.fade.amount - 0.5) < 0.01)
for _ = 1, 6 do pl:tick() end
pl.dirty = true; pl:render()
local f = pl:capture_indices()
check("faded to red", f:byte(1) == 8 and f:byte(#f) == 8)

-- a tile animation that plays on the map
pl.anims = { glow = { start = 1, frames = 2, speed = 1, map = true } }
pl.map = { width = 1, height = 1, layers = { { name = "main", tiles = { 1 } } }, objects = {} }
pl.frame = 1
love.filesystem.write(p.dir .. "/main.lua", "")
local drawn = {}
local real_spr = pl.env.spr
pl.env.spr = function(n) drawn[#drawn + 1] = n end
pl.env.map()
pl.env.spr = real_spr
check("map tile animates", drawn[1] == 2)

-- project colours
local old = palette.hex(8)
palette.apply({ "000000", "1d2b53", "7e2553", "008751", "ab5236", "5f574f", "c2c3c7", "fff1e8", "123456" })
check("own colours", palette.hex(8) == "123456")
palette.apply(nil)
check("back to default", palette.hex(8) == old)

-- the TV look: its shader compiles and the game still draws
p.data.crt = true
love.filesystem.write(p.dir .. "/main.lua", "function _draw() cls(12) end")
local tv = Player.new(p)
check("TV look shader made", tv.crt ~= nil and tv.error == nil)
tv.dirty = true; tv:render()
local target = love.graphics.newCanvas(tv.W * 3, tv.H * 3)
love.graphics.setCanvas(target)
tv:present(0, 0, tv.W * 3, tv.H * 3)
love.graphics.setCanvas()
local img = target:newImageData()
local _, _, b1 = img:getPixel(tv.W * 1.5, 1)       -- top of a pixel row: full colour
local _, _, b2 = img:getPixel(tv.W * 1.5, 2)       -- bottom of the row: a darker line
check("TV lines between rows", b1 > b2 + 0.1)
p.data.crt = nil

check("exports carry the helpers", export.build_love(p):find("runtime/helpers.lua", 1, true) ~= nil)
return passed, failed
