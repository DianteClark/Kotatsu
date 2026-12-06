-- collision: painted in the Map tab, used by move(), touching(), is_solid() and code-free games
local projects = require("app.projects")
local assets = require("runtime.assets")
local json = require("lib.json")
local Player = require("runtime.player")
local MapEditor = require("app.editors.map")
local events = require("app.events")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.create("Collision test")      -- 16x16 sprites
local m = assets.new_map(20, 12)
local W = m.width
local function paint(tx, ty, k) m.collision[ty * W + tx + 1] = k end
for tx = 0, 19 do paint(tx, 10, 1) end        -- a floor (row 10, y = 160)
paint(8, 9, 1)                                 -- a wall block on the floor
for tx = 12, 15 do paint(tx, 6, 2) end         -- a one-way platform (row 6, y = 96)
for ty = 4, 9 do paint(3, ty, 3) end           -- a ladder
paint(17, 9, 4)                                -- spikes
assets.save_map(p.dir, m)
love.filesystem.write(p.dir .. "/main.lua", "function _init() end")

local text = love.filesystem.read(p.dir .. "/map.json")
check("collision saved, one row per line", text:find('"collision": [', 1, true) and json.decode(text).collision[10 * W + 9] == 1)
local plain = assets.new_map(4, 4)
check("not saved when nothing painted", not assets.encode_map(plain):find("collision", 1, true))

local g = Player.new(p)
local env = g.env
check("is_solid on the floor", env.is_solid(5, 165) and not env.is_solid(5, 100))
check("collision kind", env.collision(200, 100) == "platform" and env.collision(50, 70) == "ladder" and env.collision(5, 5) == nil)
check("cget / cset", env.cget(17, 9) == "hazard")
env.cset(17, 9, nil)
check("cset clears", env.cget(17, 9) == nil)
env.cset(17, 9, "hazard")
check("cset with a wrong kind is an error", not pcall(env.cset, 1, 1, "lava"))

-- falling onto the floor
local t = { x = 32, y = 100, w = 12, h = 16 }
local hit = env.move(t, 0, 80)
check("lands on the floor", hit.down and t.y == 160 - 16 and t.on_ground)
-- walking into the wall block
t.x = 100
hit = env.move(t, 40, 0)
check("stops at the wall", hit.right and t.x + 12 == 128)
-- the one-way platform: you jump up through it, and land on it coming down
local q = { x = 200, y = 120, w = 12, h = 16 }
env.move(q, 0, -50)
check("jumps up through a platform", q.y == 70)
hit = env.move(q, 0, 40)
check("lands on top of the platform", hit.down and q.y == 96 - 16)
-- ladders and hazards
check("touching a ladder", env.touching({ x = 50, y = 80, w = 10, h = 10 }, "ladder"))
check("not touching a ladder", not env.touching({ x = 100, y = 80, w = 10, h = 10 }, "ladder"))
check("touching spikes", env.touching({ x = 274, y = 150, w = 4, h = 4 }, "hazard"))
check("touching solid", env.touching({ x = 5, y = 158, w = 4, h = 4 }, "solid"))

-- nothing painted: flag 0 still means solid (older games keep working)
local p2 = projects.create("Flags test")
local m2 = assets.new_map(10, 10)
m2.layers[1].tiles[5 * 10 + 1] = 3
assets.save_map(p2.dir, m2)
assets.save_sprite_info(p2.dir, { [3] = 1 }, {})
love.filesystem.write(p2.dir .. "/main.lua", "")
local g2 = Player.new(p2)
check("flag 0 is solid when nothing is painted", g2.env.is_solid(4, 84) and not g2.env.is_solid(40, 84))

-- the map editor: paint collision, undo it, resize keeps it, flags make walls
local ed = MapEditor.new(p2)
ed.layer = "coll"
ed.coll_kind = 2
ed:push_undo()
ed:paint(4, 4)
check("editor paints collision", ed.map.collision[4 * 10 + 5] == 2 and ed.map.layers[1].tiles[4 * 10 + 5] == 0)
ed:restore(ed.undo, ed.redo)
check("undo collision", ed.map.collision[4 * 10 + 5] == 0)
ed:paint(4, 4)
ed:resize(26, 26)
check("resize keeps collision", #ed.map.collision == 26 * 26 and ed.map.collision[4 * 26 + 5] == 2)
local n = ed:collision_from_flags()
check("walls from flag 0", n == 1 and ed.map.collision[5 * 26 + 1] == 1)
ed:save()
check("saved and loaded", assets.load_map(p2.dir).collision[4 * 26 + 5] == 2)

-- a code-free game: ladders let you climb, hazards trigger their rule
local p3 = projects.create("Events collision")
local m3 = assets.new_map(20, 12)
for tx = 0, 19 do m3.collision[10 * 20 + tx + 1] = 1 end
for ty = 5, 9 do m3.collision[ty * 20 + 3 + 1] = 3 end
m3.collision[9 * 20 + 10 + 1] = 4
m3.objects = { { x = 48, y = 144, type = "player" } }
assets.save_map(p3.dir, m3)
local e = events.default()
e.rules = { { when = "hazard", actions = { { ["do"] = "score", arg = 5 } } } }
events.save(p3.dir, e)
local g3 = Player.new(p3)
check("events game starts", not g3.error, g3.error and g3.error.message)
for _ = 1, 30 do g3:tick() end
check("stands on painted floor", g3.env.p and math.abs(g3.env.p.y - 144) < 1 and g3.env.p.ground)
g3.input.fake = { [2] = true }
for _ = 1, 20 do g3:tick() end
check("climbs the ladder", g3.env.p.y < 120 and not g3.error)
g3.input.fake = {}
g3.env.p.x, g3.env.p.y, g3.env.p.climbing = 160, 144, false
g3:tick()
check("hazard rule runs", g3.env.score == 5 and not g3.error)

for _, pr in ipairs({ p, p2, p3 }) do projects.delete(pr.id) end
return passed, failed
