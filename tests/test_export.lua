-- export: the .love must contain the game, and a Windows app must be runtime + .love glued together
local export = require("app.export")
local projects = require("app.projects")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local p = projects.from_example("cozy-steam")
local blob = export.build_love(p)
check(".love starts like a zip", blob:sub(1, 4) == "PK\3\4")
check(".love has the game code", blob:find("game/main.lua", 1, true) ~= nil)
check(".love has the runtime", blob:find("runtime/player.lua", 1, true) ~= nil)
check(".love has no editors", blob:find("app/editors", 1, true) == nil)

-- a pretend LÖVE folder
love.filesystem.createDirectory("fakewin")
love.filesystem.write("fakewin/love-runtime.exe", "MZ-FAKE-RUNTIME")
love.filesystem.write("fakewin/SDL2.dll", "dll")
local dir, exe = export.windows_app(p, { base = love.filesystem.getSaveDirectory() .. "/fakewin" })
local out = love.filesystem.read(dir .. "/" .. exe)
check("exe = runtime first", out and out:sub(1, 15) == "MZ-FAKE-RUNTIME")
check("exe = then the game", out and out:sub(16, 19) == "PK\3\4")
check("dlls copied", love.filesystem.read(dir .. "/SDL2.dll") == "dll")
return passed, failed
