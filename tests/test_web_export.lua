-- web export: unpacking love.js from its .tgz, and the files the export makes
local web = require("app.web_export")
local projects = require("app.projects")
local json = require("lib.json")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

-- (a pretend love.js package, so the test needs no internet)
local saved_dir = web.DIR
web.DIR = "web-runtime-test"
local function clean()
  for _, f in ipairs(love.filesystem.getDirectoryItems(web.DIR)) do love.filesystem.remove(web.DIR .. "/" .. f) end
end
clean()
check("not ready before", not web.ready())
check("unpacks the 3 files", web.unpack(love.filesystem.read("tests/fixtures/fake-lovejs.tgz")))
check("ready after", web.ready())
check("broken download refused", not web.unpack("not a tgz"))

local p = projects.from_example("meadow")
local dir, zipf = web.build(p)
check("folder made", dir and love.filesystem.getInfo(dir .. "/index.html") ~= nil)
check("itch.io zip made", zipf and love.filesystem.read(zipf):sub(1, 2) == "PK")
local page = love.filesystem.read(dir .. "/index.html")
check("page has the title", page:find("<title>Meadow</title>", 1, true) ~= nil)
check("page canvas is 2x the game", page:find('width="960" height="540"', 1, true) ~= nil)
local data = love.filesystem.read(dir .. "/game.data")
check("game.data is a .love", data:sub(1, 2) == "PK")
local loader = love.filesystem.read(dir .. "/game.js")
local meta = json.decode(loader:match("loadPackage%((.-)%);"))
check("loader knows the size", meta and meta.remote_package_size == #data and meta.files[1]["end"] == #data)
check("made for LÖVE 11.4", data:find('t.version = "11.4"', 1, true) ~= nil)
clean()
web.DIR = saved_dir
return passed, failed
