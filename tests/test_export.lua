local json = require("lib.json")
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
-- every module the runtime needs is packed (a forgotten one would crash every exported game)
love.filesystem.write("export-check.love", blob)
love.filesystem.mount("export-check.love", "export-check")
local missing = {}
for _, path in ipairs(export.runtime_files()) do
  if path:match("%.lua$") then
    for mod in (love.filesystem.read(path) or ""):gmatch('require%("([%w_%.]+)"%)') do
      if (mod:match("^runtime%.") or mod:match("^lib%.")) and
          not love.filesystem.getInfo("export-check/" .. mod:gsub("%.", "/") .. ".lua") then
        missing[#missing + 1] = mod
      end
    end
  end
end
love.filesystem.unmount("export-check.love")
love.filesystem.remove("export-check.love")
-- (a real game using the kit, kept for running by hand: love <save folder>/export-kit-game.love)
do
  local kp = projects.create("Export kit game")
  love.filesystem.write(kp.dir .. "/main.lua", 'function _init() say("hello from an exported game", { name = "owl" }) ' ..
    'm = machine({ a = {} }, "a") end\nfunction _draw() cls(1) darkness(0.5) light(240, 135, 60) print(t("hi"), 8, 8, 7) end\n')
  love.filesystem.write(kp.dir .. "/text.csv", "key,en\nhi,hello\n")
  love.filesystem.write("export-kit-game.love", export.build_love(kp))
  projects.delete(kp.id)
end
for _, m in ipairs(missing) do print("FAIL missing from exports: " .. m) end
check(".love has every module the runtime needs", #missing == 0 and blob:find("runtime/kit.lua", 1, true) ~= nil)

-- a pretend LÖVE folder
love.filesystem.createDirectory("fakewin")
love.filesystem.write("fakewin/love-runtime.exe", "MZ-FAKE-RUNTIME")
love.filesystem.write("fakewin/SDL2.dll", "dll")
local dir, exe = export.windows_app(p, { base = love.filesystem.getSaveDirectory() .. "/fakewin" })
local out = love.filesystem.read(dir .. "/" .. exe)
check("exe = runtime first", out and out:sub(1, 15) == "MZ-FAKE-RUNTIME")
check("exe = then the game", out and out:sub(16, 19) == "PK\3\4")
check("dlls copied", love.filesystem.read(dir .. "/SDL2.dll") == "dll")

-- map.json: one row per line, and it reads back exactly
local assets = require("runtime.assets")
local m = assets.new_map(4, 3)
m.layers[1].tiles[6] = 12
m.layers[2] = { name = "deco", tiles = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5 }, parallax = 0.5 }
m.objects = { { x = 16, y = 32, type = "coin" }, { x = 0, y = 0, type = "player" } }
m.terrains = { { name = "grass", base = 32 } }
m.extra_thing = "kept"
local text = assets.encode_map(m)
local back = json.decode(text)
check("map.json reads back", back and back.width == 4 and back.layers[1].tiles[6] == 12 and back.layers[2].tiles[12] == 5
  and back.layers[2].parallax == 0.5 and back.objects[1].type == "coin" and back.terrains[1].base == 32 and back.extra_thing == "kept")
check("one row per line", text:find("\n      0,12,0,0,\n", 1, true) ~= nil)
local lines = select(2, text:gsub("\n", ""))
check("readable size", lines > 10)
return passed, failed
