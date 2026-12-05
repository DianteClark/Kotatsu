-- Exporting a game: packs the Kotatsu runtime (no editors) + the project into a .love file.
-- A .love file runs on Windows, Mac and Linux with LÖVE 11.5 installed, and can be turned into a standalone
-- app with LÖVE's standard "fusing" (see docs/EXPORT.md).

local zip = require("lib.zip")
local json = require("lib.json")
local export = {}

-- everything a game needs to run, and nothing from the editors
local RUNTIME = {
  "runtime/api.lua", "runtime/assets.lua", "runtime/audio.lua", "runtime/font.lua", "runtime/input.lua",
  "runtime/lexer.lua", "runtime/music.lua", "runtime/palette.lua", "runtime/player.lua",
  "runtime/preprocess.lua", "runtime/fonts/spleen5x8.lua", "runtime/fonts/LICENSE-Spleen.txt",
  "lib/json.lua", "LICENSE",
}

local BOOT_MAIN = [[
-- Made with Kotatsu (https://github.com/DianteClark/Kotatsu)
-- F11 or Alt+Enter: fullscreen   Esc: quit
local Player = require("runtime.player")
local json = require("lib.json")
local player

function love.load()
  love.graphics.setDefaultFilter("nearest", "nearest")
  local data = json.decode(love.filesystem.read("game/project.json")) or {}
  player = Player.new({ id = data.id or "game", dir = "game", data = data })
end

function love.update(dt) player:update(dt) end

function love.draw()
  love.graphics.clear(0, 0, 0, 1)
  player:render()
  local w, h = love.graphics.getDimensions()
  player:present(0, 0, w, h)
  if player.error then
    love.graphics.setColor(1, 0.4, 0.4)
    love.graphics.print("Error: " .. player.error.message .. (player.error.line and (" (line " .. player.error.line .. ")") or ""), 10, 10)
  end
end

function love.keypressed(k)
  if k == "escape" then love.event.quit() end
  if k == "f11" or (k == "return" and love.keyboard.isDown("lalt", "ralt")) then
    love.window.setFullscreen(not love.window.getFullscreen())
  end
end

function love.focus(f) player.focused = f end
]]

local function boot_conf(data, id)
  return ([[
function love.conf(t)
  t.identity = %q
  t.version = "11.5"
  t.window.title = %q
  t.window.width = %d
  t.window.height = %d
  t.window.resizable = true
  t.window.vsync = 1
  t.modules.physics = false
end
]]):format("kotatsu-" .. id, data.name or id, (data.width or 480) * 2, (data.height or 270) * 2)
end

-- returns the save-folder path of the new .love file, its size in bytes
function export.love_file(project)
  local files = {}
  for _, path in ipairs(RUNTIME) do
    local data = love.filesystem.read(path)
    if data then files[#files + 1] = { name = path, data = data } end
  end
  local data = {}
  for k, v in pairs(project.data) do data[k] = v end
  data.id = project.id
  for _, f in ipairs(love.filesystem.getDirectoryItems(project.dir)) do
    local info = love.filesystem.getInfo(project.dir .. "/" .. f)
    if info and info.type == "file" and f ~= "project.json" then
      files[#files + 1] = { name = "game/" .. f, data = love.filesystem.read(project.dir .. "/" .. f) }
    end
  end
  files[#files + 1] = { name = "game/project.json", data = json.encode(data, true) }
  files[#files + 1] = { name = "main.lua", data = BOOT_MAIN }
  files[#files + 1] = { name = "conf.lua", data = boot_conf(project.data, project.id) }
  love.filesystem.createDirectory("exports")
  local out = "exports/" .. project.id .. ".love"
  local blob = zip.build(files)
  love.filesystem.write(out, blob)
  return out, #blob
end

return export
