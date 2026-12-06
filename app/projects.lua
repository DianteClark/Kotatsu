-- Projects live in Kotatsu's save folder as plain, readable files:
--
--   projects/<id>/project.json   settings (name, screen size, sprite size...)
--   projects/<id>/main.lua       your game code
--   projects/<id>/sprites.png    your sprite sheet (optional for now)
--
-- Nothing is hidden or packed, so Git and other tools can open them too.

local json = require("lib.json")
local projects = {}

local ROOT = "projects"
local SETTINGS = "settings.json"
projects.VERSION = "0.13.0"

local TEMPLATE = [[
-- welcome to kotatsu!
-- press f5 (or the play button) to run your game, esc to stop.

function _init()
  t = 0
  steam = {}
  -- the middle of the screen (whatever size it is)
  cx, cy = screen_width / 2, screen_height / 2
end

function _update()
  t += 1
  -- a new puff of steam every few frames
  if t % 6 == 0 then
    add(steam, { x = cx - 4 + rnd(8), y = cy - 4, life = 50 })
  end
  for s in all(steam) do
    s.y -= 0.6
    s.x += sin(s.life / 40) * 0.3
    s.life -= 1
    if s.life <= 0 then del(steam, s) end
  end
end

function _draw()
  cls(17)
  -- the mug
  rectfill(cx - 16, cy, cx + 16, cy + 30, 15)
  rectfill(cx - 13, cy + 3, cx + 13, cy + 6, 4)
  circ(cx + 22, cy + 14, 6, 15)
  -- steam
  for s in all(steam) do
    circfill(s.x, s.y, s.life / 20, 6)
  end
  local hi = "hello, kotatsu!"
  print(hi, cx - text_width(hi) / 2, cy - 50 + sin(t / 120) * 3, 7)
  local hint = screen_width < 240 and "f5: play" or "edit main.lua and press f5"
  print(hint, cx - text_width(hint) / 2, screen_height - 20, 13)
end
]]

-- Kotatsu's own settings (recent projects, theme, updates): settings.json in the save folder
function projects.settings()
  if love.filesystem.getInfo(SETTINGS) then
    local s = json.decode(love.filesystem.read(SETTINGS))
    if type(s) == "table" then return s end
  end
  return { recent = {} }
end

function projects.save_settings(s)
  love.filesystem.write(SETTINGS, json.encode(s, true))
end

function projects.slug(name)
  local id = name:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  if id == "" then id = "game" end
  return id
end

local function unique_id(base)
  local id, n = base, 2
  while love.filesystem.getInfo(ROOT .. "/" .. id) do
    id = base .. "-" .. n
    n = n + 1
  end
  return id
end

function projects.default_data(name, sprite_size)
  return {
    name = name,
    kotatsu = projects.VERSION,
    width = 480,
    height = 270,
    sprite_size = sprite_size or 16,
    palette = "kotatsu32",
    limits = { enabled = false, tokens = 8192 },
  }
end

function projects.load(id)
  local dir = ROOT .. "/" .. id
  local raw = love.filesystem.read(dir .. "/project.json")
  if not raw then return nil end
  local data = json.decode(raw) or {}
  -- fill in anything missing so older projects keep working
  for k, v in pairs(projects.default_data(id)) do
    if data[k] == nil then data[k] = v end
  end
  return { id = id, dir = dir, data = data }
end

function projects.save_data(p)
  love.filesystem.write(p.dir .. "/project.json", json.encode(p.data, true))
end

-- sprite_size: 8 (tiny, like PICO-8), 16 (the default) or 32 (big and detailed)
-- screen sizes to start from (any size works; these are the usual ones)
projects.SCREENS = {
  { 480, 270, "Wide", "480 x 270: Kotatsu's usual size" },
  { 320, 180, "Small", "320 x 180: chunky pixels, still wide" },
  { 128, 128, "PICO-8", "128 x 128, like PICO-8" },
  { 160, 144, "Game Boy", "160 x 144, like the Game Boy" },
  { 640, 360, "Big", "640 x 360: lots of room" },
}

-- opts (all optional): width, height, colors (a palette preset's 32 colours)
function projects.create(name, sprite_size, opts)
  opts = opts or {}
  name = (name and name ~= "") and name or "My Game"
  local id = unique_id(projects.slug(name))
  local dir = ROOT .. "/" .. id
  love.filesystem.createDirectory(dir)
  local p = { id = id, dir = dir, data = projects.default_data(name, sprite_size) }
  if opts.width then p.data.width, p.data.height = opts.width, opts.height end
  if opts.colors then p.data.colors = opts.colors end
  projects.save_data(p)
  love.filesystem.write(dir .. "/main.lua", TEMPLATE)
  return p
end

-- copy a folder and everything in it (folders too)
function projects.copy_folder(src, dst)
  love.filesystem.createDirectory(dst)
  for _, f in ipairs(love.filesystem.getDirectoryItems(src)) do
    local info = love.filesystem.getInfo(src .. "/" .. f)
    if info and info.type == "file" then
      love.filesystem.write(dst .. "/" .. f, love.filesystem.read(src .. "/" .. f))
    elseif info and info.type == "directory" then
      projects.copy_folder(src .. "/" .. f, dst .. "/" .. f)
    end
  end
end

-- copy a bundled example into the user's projects so they can change it freely
function projects.from_example(example)
  local src = "examples/" .. example
  local raw = love.filesystem.read(src .. "/project.json")
  local data = raw and json.decode(raw) or projects.default_data(example)
  local id = unique_id(projects.slug(data.name or example))
  local dir = ROOT .. "/" .. id
  projects.copy_folder(src, dir)
  return projects.load(id)
end

function projects.examples()
  local out = {}
  for _, name in ipairs(love.filesystem.getDirectoryItems("examples")) do
    local raw = love.filesystem.read("examples/" .. name .. "/project.json")
    local data = raw and json.decode(raw) or {}
    out[#out + 1] = { id = name, name = data.name or name, about = data.about or "" }
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- all projects, most recently opened first
function projects.list()
  love.filesystem.createDirectory(ROOT)
  local s = projects.settings()
  local rank = {}
  for i, id in ipairs(s.recent or {}) do rank[id] = i end
  local out = {}
  for _, id in ipairs(love.filesystem.getDirectoryItems(ROOT)) do
    local p = projects.load(id)
    if p then
      local info = love.filesystem.getInfo(p.dir .. "/main.lua")
      p.modtime = info and info.modtime or 0
      out[#out + 1] = p
    end
  end
  table.sort(out, function(a, b)
    local ra, rb = rank[a.id] or math.huge, rank[b.id] or math.huge
    if ra ~= rb then return ra < rb end
    return a.modtime > b.modtime
  end)
  return out
end

function projects.touch(id)
  local s = projects.settings()
  local recent = { id }
  for _, r in ipairs(s.recent or {}) do
    if r ~= id and #recent < 20 then recent[#recent + 1] = r end
  end
  s.recent = recent
  projects.save_settings(s)
end

-- delete a project folder and everything in it (there's an "are you sure?" on the home screen first)
local function remove_all(path)
  local info = love.filesystem.getInfo(path)
  if not info then return end
  if info.type == "directory" then
    for _, f in ipairs(love.filesystem.getDirectoryItems(path)) do remove_all(path .. "/" .. f) end
  end
  love.filesystem.remove(path)
end

function projects.delete(id)
  if not id or id == "" or id:find("%.%.") or id:find("/") then return false end
  remove_all(ROOT .. "/" .. id)
  local s = projects.settings()
  local keep = {}
  for _, r in ipairs(s.recent or {}) do if r ~= id then keep[#keep + 1] = r end end
  s.recent = keep
  projects.save_settings(s)
  return love.filesystem.getInfo(ROOT .. "/" .. id) == nil
end

-- the name shown everywhere (the folder keeps its first name, so nothing breaks)
function projects.rename(p, name)
  name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return false end
  p.data.name = name
  projects.save_data(p)
  return true
end

-- the real folder on disk, for "Open folder" / "Open in editor"
function projects.real_path(p, file)
  return love.filesystem.getSaveDirectory() .. "/" .. p.dir .. (file and ("/" .. file) or "")
end

function projects.open_in_os(path)
  love.system.openURL("file://" .. path)
end

return projects
