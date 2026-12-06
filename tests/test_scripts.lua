-- several scripts: the file list, making/renaming/deleting, include() and errors in the right file
local scripts = require("app.scripts")
local projects = require("app.projects")
local Player = require("runtime.player")
local export = require("app.export")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

check("clean name adds .lua", scripts.clean_name(" Enemies / Big Slime ") == "Enemies/Big_Slime.lua")
check("clean name refuses ..", scripts.clean_name("../x") == nil)
check("clean folder", scripts.clean_name("scenes", true) == "scenes")

local p = projects.from_example("cozy-steam")
local d = p.dir
check("make a script", scripts.create(d, "player.lua", "function hello() return 7 end"))
check("make it in a folder", scripts.create(d, "enemies/slime.lua", "slime_hp = 3\nreturn \"blob\""))
check("no doubles", not scripts.create(d, "player.lua"))
local list = scripts.list(d)
check("main.lua first", list[1].path == "main.lua")
check("folder before loose files", list[2].folder and list[2].path == "enemies" and list[3].path == "enemies/slime.lua")
check("4 entries", #list == 4)

-- include runs the scripts in the game's world
love.filesystem.write(d .. "/main.lua", [[
include("player")
kind = include("enemies/slime")
function _init() answer = hello() + slime_hp end
]])
local pl = Player.new(p)
check("include works", pl.error == nil and pl.env.answer == 10 and pl.env.kind == "blob")

-- an error inside an included script names that script
scripts.create(d, "boom.lua", "local x = 1\nfunction go() return nil + 1 end")
love.filesystem.write(d .. "/main.lua", "include(\"boom\")\nfunction _init() go() end")
pl = Player.new(p)
check("error names the script", pl.error and pl.error.file == "boom.lua" and pl.error.line == 2)
love.filesystem.write(d .. "/main.lua", "include(\"nope\")")
pl = Player.new(p)
check("missing script explained", pl.error and pl.error.message:find("no script called nope.lua", 1, true))
love.filesystem.write(d .. "/main.lua", "x = 1 +")
pl = Player.new(p)
check("typo in main.lua still says main.lua", pl.error and pl.error.file == "main.lua" and pl.error.line == 1)

-- the exported game carries scripts in folders
local blob = export.build_love(p)
check("export has folder scripts", blob:find("game/enemies/slime.lua", 1, true) ~= nil)

-- rename moves, delete removes
local moved = scripts.rename(d, "enemies", "monsters")
check("rename folder moves scripts", moved and moved["enemies/slime.lua"] == "monsters/slime.lua"
      and love.filesystem.read(d .. "/monsters/slime.lua"):find("slime_hp", 1, true))
check("main.lua can't be renamed", not scripts.rename(d, "main.lua", "start.lua"))
check("folder can't go inside itself", not scripts.rename(d, "monsters", "monsters/inner"))
local removed = scripts.delete(d, "monsters")
check("delete folder", removed and #removed == 1 and not love.filesystem.getInfo(d .. "/monsters"))
check("main.lua can't be deleted", not scripts.delete(d, "main.lua"))
-- the guide's "scenes in their own scripts" recipe, exactly as written
local g = projects.from_example("cozy-steam")
scripts.create(g.dir, "scenes/title.lua", [[
title = {}
function title.update() if btnp(4) then go(play) end end
function title.draw() cls(1) print("my game!", 200, 120, 7) end
]])
scripts.create(g.dir, "scenes/play.lua", [[
play = {}
function play.start() frames = 0 end
function play.update() frames += 1 end
function play.draw() cls(0) end
]])
love.filesystem.write(g.dir .. "/main.lua", [[
include("scenes/title")
include("scenes/play")

function go(scene) current = scene if scene.start then scene.start() end end
function _init() go(title) end
function _update() current.update() end
function _draw() current.draw() end
]])
local gp = Player.new(g)
for _ = 1, 5 do gp:update(1 / 60); gp:render() end
check("scenes recipe starts on the title", gp.error == nil and gp.env.current == gp.env.title)
gp.env.go(gp.env.play)
for _ = 1, 5 do gp:update(1 / 60); gp:render() end
check("scenes recipe switches to play", gp.error == nil and gp.env.frames == 5)

-- bringing a script in from another project: folders come too, and nothing is overwritten
local other = projects.create("Other game")
love.filesystem.createDirectory(other.dir .. "/enemies")
love.filesystem.write(other.dir .. "/enemies/slime.lua", "slime = 1")
love.filesystem.write(other.dir .. "/helpers.lua", "help = 1")
local here = projects.create("Here game")
love.filesystem.write(here.dir .. "/helpers.lua", "mine = 1")
check("import with folder", scripts.import(here.dir, other.dir, "enemies/slime.lua") == "enemies/slime.lua"
  and love.filesystem.read(here.dir .. "/enemies/slime.lua") == "slime = 1")
check("taken name gets _2", scripts.import(here.dir, other.dir, "helpers.lua") == "helpers_2.lua"
  and love.filesystem.read(here.dir .. "/helpers.lua") == "mine = 1")
check("missing script", scripts.import(here.dir, other.dir, "nope.lua") == nil)
local ws2 = require("app.workspace").new({ go_home = function() end }, here)
ws2:open_importer()
local found
for _, e in ipairs(ws2.importer.list) do if e.p.id == other.id then found = e end end
check("importer lists other projects with scripts", found and #found.paths >= 2)
projects.delete(other.id)
projects.delete(here.id)
return passed, failed
