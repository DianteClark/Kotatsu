-- The scripts in a project: main.lua plus any other .lua files, in folders if you like.
-- Paths are relative to the project folder, with "/" between folders: "main.lua", "enemies/slime.lua".
-- Games load other scripts with include("enemies/slime") (see runtime/api.lua).

local scripts = {}

-- folder names we never show (exports and backups aren't scripts)
-- (folders that hold Kotatsu's own files, not scripts: map scenes, sprite layers, dropped-in sound files)
local SKIP = { [".git"] = true, scenes = true, ["sprite-layers"] = true, sounds = true }

-- every script and folder, as a sorted tree turned into a flat list:
-- { { path = "enemies", name = "enemies", folder = true, depth = 0 }, { path = "enemies/slime.lua", ... } }
-- main.lua always comes first.
function scripts.list(dir)
  local out = {}
  local function walk(rel, depth)
    local full = rel == "" and dir or (dir .. "/" .. rel)
    local folders, files = {}, {}
    for _, name in ipairs(love.filesystem.getDirectoryItems(full)) do
      local path = rel == "" and name or (rel .. "/" .. name)
      local info = love.filesystem.getInfo(full .. "/" .. name)
      if info and info.type == "directory" and not SKIP[name] and name:sub(1, 1) ~= "." then
        folders[#folders + 1] = { path = path, name = name }
      elseif info and info.type == "file" and name:match("%.lua$") then
        files[#files + 1] = { path = path, name = name }
      end
    end
    local function by_name(a, b)
      if a.path == "main.lua" then return true end
      if b.path == "main.lua" then return false end
      return a.name:lower() < b.name:lower()
    end
    table.sort(folders, by_name)
    table.sort(files, by_name)
    -- main.lua on top, then folders, then the other files (like most code editors)
    if rel == "" and files[1] and files[1].path == "main.lua" then
      out[#out + 1] = { path = "main.lua", name = "main.lua", depth = 0 }
      table.remove(files, 1)
    end
    for _, f in ipairs(folders) do
      out[#out + 1] = { path = f.path, name = f.name, folder = true, depth = depth }
      walk(f.path, depth + 1)
    end
    for _, f in ipairs(files) do out[#out + 1] = { path = f.path, name = f.name, depth = depth } end
  end
  walk("", 0)
  return out
end

-- just the script paths
function scripts.paths(dir)
  local out = {}
  for _, e in ipairs(scripts.list(dir)) do if not e.folder then out[#out + 1] = e.path end end
  return out
end

-- tidy up a name someone typed: "Enemies / Slime" -> "enemies/slime.lua" (nil + reason if it can't be used)
function scripts.clean_name(name, want_folder)
  name = name:gsub("\\", "/"):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*/%s*", "/"):gsub("^/+", ""):gsub("/+$", "")
  name = name:gsub("%s+", "_")
  if name == "" then return nil, "type a name first" end
  if name:find("%.%.") then return nil, "names can't contain .." end
  if name:find("[^%w_%-%./]") then return nil, "use letters, numbers, _ and - only" end
  if not want_folder and not name:match("%.lua$") then name = name .. ".lua" end
  if want_folder and name:match("%.lua$") then return nil, "folders don't end in .lua" end
  return name
end

local function exists(dir, path) return love.filesystem.getInfo(dir .. "/" .. path) ~= nil end

local function parent(path) return path:match("^(.*)/[^/]+$") end

local function make_parents(dir, path)
  local p = parent(path)
  if p then love.filesystem.createDirectory(dir .. "/" .. p) end
end

-- a starter script, so a new file is never a scary blank page
function scripts.template(path)
  local name = path:match("([^/]+)%.lua$")
  local inc = path:gsub("%.lua$", "")
  return ("-- %s\n-- use it from main.lua with: include(%q)\n\n"):format(name, inc)
end

function scripts.create(dir, path, text)
  if exists(dir, path) then return nil, path .. " already exists" end
  make_parents(dir, path)
  love.filesystem.write(dir .. "/" .. path, text or scripts.template(path))
  return true
end

-- copy a script from another project (its folders come too). If the name is taken, it becomes name_2.lua
-- (or _3...). Returns the path it got here.
function scripts.import(dir, from_dir, path)
  local text = love.filesystem.read(from_dir .. "/" .. path)
  if not text then return nil, "couldn't read " .. path end
  local target, n = path, 1
  while exists(dir, target) do
    n = n + 1
    target = path:gsub("%.lua$", "") .. "_" .. n .. ".lua"
  end
  make_parents(dir, target)
  love.filesystem.write(dir .. "/" .. target, text)
  return target
end

function scripts.create_folder(dir, path)
  if exists(dir, path) then return nil, path .. " already exists" end
  love.filesystem.createDirectory(dir .. "/" .. path)
  return true
end

-- rename or move a script or a whole folder. returns a table of old path -> new path for every script moved
function scripts.rename(dir, from, to)
  if from == "main.lua" then return nil, "main.lua is where your game starts, so it keeps its name" end
  if from == to then return {} end
  if exists(dir, to) then return nil, to .. " already exists" end
  if (to .. "/"):sub(1, #from + 1) == from .. "/" then return nil, "a folder can't go inside itself" end
  local moved = {}
  local info = love.filesystem.getInfo(dir .. "/" .. from)
  if not info then return nil, from .. " is gone" end
  if info.type == "file" then
    make_parents(dir, to)
    love.filesystem.write(dir .. "/" .. to, love.filesystem.read(dir .. "/" .. from) or "")
    love.filesystem.remove(dir .. "/" .. from)
    moved[from] = to
  else
    love.filesystem.createDirectory(dir .. "/" .. to)
    for _, name in ipairs(love.filesystem.getDirectoryItems(dir .. "/" .. from)) do
      local m, err = scripts.rename(dir, from .. "/" .. name, to .. "/" .. name)
      if not m then return nil, err end
      for k, v in pairs(m) do moved[k] = v end
    end
    love.filesystem.remove(dir .. "/" .. from)
  end
  return moved
end

-- delete a script, or a folder and everything in it. returns the list of scripts removed
function scripts.delete(dir, path)
  if path == "main.lua" then return nil, "main.lua is where your game starts, so it can't be deleted" end
  local removed = {}
  local full = dir .. "/" .. path
  local info = love.filesystem.getInfo(full)
  if not info then return removed end
  if info.type == "directory" then
    for _, name in ipairs(love.filesystem.getDirectoryItems(full)) do
      local r = scripts.delete(dir, path .. "/" .. name)
      for _, p in ipairs(r or {}) do removed[#removed + 1] = p end
    end
  else
    removed[#removed + 1] = path
  end
  love.filesystem.remove(full)
  return removed
end

-- how many scripts live inside a folder (for "are you sure?")
function scripts.count_in(dir, folder)
  local n = 0
  for _, p in ipairs(scripts.paths(dir)) do
    if p:sub(1, #folder + 1) == folder .. "/" then n = n + 1 end
  end
  return n
end

return scripts
