-- time machine, project zips, copying projects
local projects = require("app.projects")
local history = require("app.history")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.from_example("meadow")
love.filesystem.write(p.dir .. "/main.lua", "-- version 1")
history.snapshot(p, "saved", 0)
check("one copy", #history.list(p) == 1)
check("too soon for an automatic copy", history.snapshot(p, "auto") == nil)
love.filesystem.write(p.dir .. "/main.lua", "-- version 2")
love.filesystem.write(p.dir .. "/extra.lua", "-- new script")
history.snapshot(p, "saved", 0)
local list = history.list(p)
check("two copies, newest first", #list == 2 and list[1].time > list[2].time)
check("copy reasons", list[1].reason == "saved")

-- go back to version 1: version 2 and the extra script disappear, and version 2 is kept as a copy
check("restore works", history.restore(p, list[2].file))
check("back to version 1", love.filesystem.read(p.dir .. "/main.lua") == "-- version 1")
check("newer script gone", love.filesystem.getInfo(p.dir .. "/extra.lua") == nil)
check("other files back", love.filesystem.getInfo(p.dir .. "/sprites.png") ~= nil)
local after = history.list(p)
check("version 2 kept before going back", #after == 3 and after[1].reason == "before_going_back")

-- only the newest copies are kept
history.KEEP = 3
history.snapshot(p, "saved", 0)
check("old copies tidied", #history.list(p) == 3)
history.KEEP = 40

-- a project zip, and opening it again as a new project
local zip_path = history.export_zip(p)
local bytes = love.filesystem.read(zip_path)
local q = history.import_zip(bytes, "meadow-project.zip")
check("imported as a new project", q and q.id ~= p.id and love.filesystem.read(q.dir .. "/main.lua") == "-- version 1")
check("imported with its art", love.filesystem.getInfo(q.dir .. "/sprites.png") ~= nil)
check("not a zip", history.import_zip("hello", "x.zip") == nil)

-- a copy of a project
local c = history.duplicate(p)
check("copy has the files", love.filesystem.read(c.dir .. "/main.lua") == "-- version 1")
check("copy is named", c.data.name:find("copy", 1, true) ~= nil)
return passed, failed
