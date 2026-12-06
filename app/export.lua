-- Exporting a game: packs the Kotatsu runtime (no editors) + the project into a .love file.
-- A .love file runs on Windows, Mac and Linux with LÖVE 11.5 installed, and can be turned into a standalone
-- app with LÖVE's standard "fusing" (see docs/EXPORT.md).

local zip = require("lib.zip")
local json = require("lib.json")
local export = {}

-- everything a game needs to run, and nothing from the editors: every file in runtime/ (found when exporting,
-- so a new runtime file can never be forgotten), plus the JSON reader and the licence
local function runtime_files()
  local out = {}
  local function walk(dir)
    for _, f in ipairs(love.filesystem.getDirectoryItems(dir)) do
      local path = dir .. "/" .. f
      local info = love.filesystem.getInfo(path)
      if info and info.type == "directory" then walk(path)
      elseif info and info.type == "file" then out[#out + 1] = path end
    end
  end
  walk("runtime")
  table.sort(out)
  out[#out + 1] = "lib/json.lua"
  out[#out + 1] = "LICENSE"
  return out
end
export.runtime_files = runtime_files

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
    local e = player.error
    love.graphics.print("Error: " .. e.message .. (e.line and (" (" .. (e.file or "main.lua") .. " line " .. e.line .. ")") or ""), 10, 10)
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

local function boot_conf(data, id, version)
  return ([[
function love.conf(t)
  t.identity = %q
  t.version = "]] .. (version or "11.5") .. [["
  t.window.title = %q
  t.window.width = %d
  t.window.height = %d
  t.window.resizable = true
  t.window.vsync = 1
  t.modules.physics = false
end
]]):format("kotatsu-" .. id, data.name or id, (data.width or 480) * 2, (data.height or 270) * 2)
end

-- the .love contents for a project, as one string (love_version: which LÖVE it says it's made for)
function export.build_love(project, love_version)
  local files = {}
  for _, path in ipairs(runtime_files()) do
    local data = love.filesystem.read(path)
    if data then files[#files + 1] = { name = path, data = data } end
  end
  local data = {}
  for k, v in pairs(project.data) do data[k] = v end
  data.id = project.id
  -- every file in the project, folders too (so scripts in folders come along for include())
  local function walk(rel)
    local full = rel == "" and project.dir or (project.dir .. "/" .. rel)
    for _, f in ipairs(love.filesystem.getDirectoryItems(full)) do
      local path = rel == "" and f or (rel .. "/" .. f)
      local info = love.filesystem.getInfo(full .. "/" .. f)
      if info and info.type == "file" and path ~= "project.json" and not f:match("%.bak$")
          and path ~= "thumb.png" then
        files[#files + 1] = { name = "game/" .. path, data = love.filesystem.read(full .. "/" .. f) }
      elseif info and info.type == "directory" and f:sub(1, 1) ~= "." and f ~= "sprite-layers" then
        -- (sprite-layers/ is only for the editor; the game uses the flattened sprites.png)
        walk(path)
      end
    end
  end
  walk("")
  files[#files + 1] = { name = "game/project.json", data = json.encode(data, true) }
  files[#files + 1] = { name = "main.lua", data = BOOT_MAIN }
  files[#files + 1] = { name = "conf.lua", data = boot_conf(project.data, project.id, love_version) }
  return zip.build(files)
end

-- returns the save-folder path of the new .love file, its size in bytes
function export.love_file(project)
  love.filesystem.createDirectory("exports")
  local out = "exports/" .. project.id .. ".love"
  local blob = export.build_love(project)
  love.filesystem.write(out, blob)
  return out, #blob
end

-- One-click Windows app. Only works in the Windows download of Kotatsu, which ships a plain copy of LÖVE
-- (love-runtime.exe) next to Kotatsu.exe. The game .exe is that runtime with the game's .love glued on the end
-- (LÖVE's standard "fusing"), plus LÖVE's DLLs.
local WINDOWS_FILES = { "SDL2.dll", "OpenAL32.dll", "love.dll", "lua51.dll", "mpg123.dll", "msvcp120.dll",
                        "msvcr120.dll", "license.txt" }

function export.windows_available()
  if not love.filesystem.isFused() or love.system.getOS() ~= "Windows" then return false end
  local f = io.open(love.filesystem.getSourceBaseDirectory() .. "/love-runtime.exe", "rb")
  if f then f:close() return true end
  return false
end

local function read_real(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

-- opts.base lets tests point at a fake LÖVE folder
function export.windows_app(project, opts)
  opts = opts or {}
  local base = opts.base or love.filesystem.getSourceBaseDirectory()
  local runtime = read_real(base .. "/love-runtime.exe")
  if not runtime then error("love-runtime.exe not found next to Kotatsu.exe") end
  local name = (project.data.name or project.id):gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then name = project.id end
  local dir = "exports/" .. project.id .. "-windows"
  love.filesystem.createDirectory(dir)
  love.filesystem.write(dir .. "/" .. name .. ".exe", runtime .. export.build_love(project))
  for _, f in ipairs(WINDOWS_FILES) do
    local data = read_real(base .. "/" .. f)
    if data then love.filesystem.write(dir .. "/" .. f, data) end
  end
  return dir, name .. ".exe"
end

return export
