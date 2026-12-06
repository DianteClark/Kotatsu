-- scenes (several maps in one project) and doors between them
local projects = require("app.projects")
local assets = require("runtime.assets")
local Player = require("runtime.player")
local MapEditor = require("app.editors.map")
local events = require("app.events")
local export = require("app.export")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.create("Scenes test")
local main = assets.new_map(20, 12)
main.objects = { { x = 32, y = 144, type = "player" }, { x = 160, y = 144, type = "door", to = "cave" } }
for tx = 0, 19 do main.collision[10 * 20 + tx + 1] = 1 end
assets.save_map(p.dir, main)
local cave = assets.new_map(10, 8)
cave.objects = { { x = 48, y = 80, type = "door", to = "main" } }
cave.layers[1].tiles[1] = 7
assets.save_map(p.dir, cave, "cave")
check("scenes listed, main first", table.concat(assets.scenes(p.dir), ",") == "main,cave")
check("scene saved in scenes/", love.filesystem.getInfo(p.dir .. "/scenes/cave.json") ~= nil)

-- the runtime: scene() switches maps; use_door goes through and arrives at the door back
love.filesystem.write(p.dir .. "/main.lua", "function _init() end")
local g = Player.new(p)
local env = g.env
check("starts in main", env.scene() == "main" and env.map_width == 20)
env.scene("cave")
check("switch scene", env.scene() == "cave" and env.mget(0, 0) == 7 and env.map_width == 10)
env.mset(1, 0, 9)
env.scene("main")
env.scene("cave")
check("a scene remembers changes while the game runs", env.mget(1, 0) == 9)
check("unknown scene explains itself", not pcall(env.scene, "nope"))
env.scene("main")
local t = { x = 160, y = 144 }
check("door objects carry where they go", env.objects("door")[1].to == "cave")
check("use_door goes through", env.use_door(t) and env.scene() == "cave" and t.x == 48 and t.y == 80)
check("no bouncing straight back", not env.use_door(t) and env.scene() == "cave")
t.x = 0
env.use_door(t)          -- (stepped off: the door works again)
t.x = 48
check("back through the door", env.use_door(t) and env.scene() == "main" and t.x == 160)

-- the map editor: switch, new, rename (doors follow), delete
local ed = MapEditor.new(p)
check("editor starts on main", ed.scene == "main")
ed:switch_scene("cave")
check("editor switches", ed.map.width == 10 and ed.map.layers[1].tiles[1] == 7)
ed:set(2, 2, 5)
ed:switch_scene("main")
check("switching saves the scene you leave", assets.load_map(p.dir, "cave").layers[1].tiles[2 * 10 + 3] == 5)
check("new scene", ed:new_scene("house") == "house" and ed.scene == "house" and #assets.scenes(p.dir) == 3)
check("no duplicate names", ed:new_scene("cave") == nil)
ed:switch_scene("cave")
check("rename", ed:rename_scene("cave", "cellar") == "cellar" and ed.scene == "cellar")
check("doors follow the rename", assets.load_map(p.dir).objects[2].to == "cellar")
check("main can't be renamed", ed:rename_scene("main", "x") == nil)
ed:switch_scene("house")
check("delete", ed:delete_scene("house") and ed.scene == "main" and #assets.scenes(p.dir) == 2)
check("main can't be deleted", not ed:delete_scene("main"))

-- a placed door remembers where it goes (and undo keeps it)
ed.tool, ed.object_to = "object", "cellar"
ed:push_undo()
table.insert(ed.map.objects, { x = 0, y = 0, type = "door", to = ed.object_to })
ed:push_undo()
ed:restore(ed.undo, ed.redo)
check("undo keeps door targets", ed.map.objects[#ed.map.objects].to == "cellar")

-- exported games include every scene
local love_path = export.love_file(p)
local data = love.filesystem.read(love_path)
check("export has the scenes", data:find("scenes/cellar.json", 1, true) ~= nil)

-- a code-free game walks through a door
local e = events.default()
e.player.move = "platformer"
e.rules = {}
events.save(p.dir, e)
local src = love.filesystem.read(p.dir .. "/main.lua")
check("code-free games get doors when there are scenes", src:find("use_door(p)", 1, true) ~= nil)
local g2 = Player.new(p)
check("runs", not g2.error, g2.error and g2.error.message)
for _ = 1, 10 do g2:tick() end
g2.env.p.x, g2.env.p.y = 160, 144
g2:tick()
check("walks through the door", g2.env.scene() == "cellar" and not g2.error)
local e2 = events.default()
check("no door code in a one-scene game", not events.generate(e2, 16, false):find("use_door", 1, true))

projects.delete(p.id)
return passed, failed
