-- The time machine: a copy of a project is kept every time you save (at most every few minutes when
-- saving happens by itself), so you can always go back to an earlier version.
--
-- Copies live outside the project, in history/<project id>/<time>.zip, so they never end up in an
-- exported game, and deleting a project's history never touches the project itself.
-- Also here: packing a whole project into one .zip to share, and unpacking one.

local zip = require("lib.zip")
local json = require("lib.json")
local projects = require("app.projects")

local history = {}
history.KEEP = 40          -- how many copies to keep per project
history.AUTO_GAP = 5 * 60  -- seconds between automatic copies

-- every file in a folder (and its folders), as { name = "path/inside", data = ... }
local function collect(dir, prefix, skip)
  local out = {}
  local function walk(rel)
    local full = rel == "" and dir or (dir .. "/" .. rel)
    for _, f in ipairs(love.filesystem.getDirectoryItems(full)) do
      local path = rel == "" and f or (rel .. "/" .. f)
      local info = love.filesystem.getInfo(full .. "/" .. f)
      if info and info.type == "file" and not (skip and skip(path)) then
        out[#out + 1] = { name = (prefix or "") .. path, data = love.filesystem.read(full .. "/" .. f) }
      elseif info and info.type == "directory" and not (skip and skip(path .. "/")) then
        walk(path)
      end
    end
  end
  walk("")
  return out
end

local function remove_all(path)
  local info = love.filesystem.getInfo(path)
  if not info then return end
  if info.type == "directory" then
    for _, f in ipairs(love.filesystem.getDirectoryItems(path)) do remove_all(path .. "/" .. f) end
  end
  love.filesystem.remove(path)
end

local function copy_all(src, dst)
  love.filesystem.createDirectory(dst)
  for _, f in ipairs(love.filesystem.getDirectoryItems(src)) do
    local info = love.filesystem.getInfo(src .. "/" .. f)
    if info and info.type == "file" then
      love.filesystem.write(dst .. "/" .. f, love.filesystem.read(src .. "/" .. f))
    elseif info and info.type == "directory" then
      copy_all(src .. "/" .. f, dst .. "/" .. f)
    end
  end
end

function history.dir(p) return "history/" .. p.id end

-- the copies, newest first: { file =, time =, reason =, size = }
function history.list(p)
  local out = {}
  local d = history.dir(p)
  for _, f in ipairs(love.filesystem.getDirectoryItems(d)) do
    local t, reason = f:match("^(%d+)%-?([%w_]*)%.zip$")
    if t then
      local info = love.filesystem.getInfo(d .. "/" .. f)
      out[#out + 1] = { file = d .. "/" .. f, time = tonumber(t), reason = reason ~= "" and reason or "saved",
                        size = info and info.size or 0 }
    end
  end
  table.sort(out, function(a, b) return a.time > b.time end)
  return out
end

-- keep a copy of the project now. reason: "saved", "auto", "before_going_back"...
-- min_gap: skip it if the last copy is newer than this many seconds (0 = always keep one)
function history.snapshot(p, reason, min_gap)
  local list = history.list(p)
  local now = os.time()
  min_gap = min_gap or history.AUTO_GAP
  if min_gap > 0 and list[1] and now - list[1].time < min_gap then return nil end
  -- several copies in the same second get a later number, so none is overwritten
  if list[1] and list[1].time >= now then now = list[1].time + 1 end
  love.filesystem.createDirectory(history.dir(p))
  local name = ("%s/%d-%s.zip"):format(history.dir(p), now, (reason or "saved"):gsub("[^%w_]", "_"))
  love.filesystem.write(name, zip.build(collect(p.dir)))
  -- forget the oldest ones
  list = history.list(p)
  for i = history.KEEP + 1, #list do love.filesystem.remove(list[i].file) end
  return name
end

-- unpack a zip (already in the save folder) into a folder: everything in it, or only what's under `inside`
local function unpack(zip_path, dst, inside)
  local mp = "unpack-" .. tostring(os.time()) .. "-" .. math.random(1000, 9999)
  if not love.filesystem.mount(zip_path, mp) then return false end
  copy_all(inside and (mp .. "/" .. inside) or mp, dst)
  love.filesystem.unmount(zip_path)
  return true
end

-- go back to a copy. The project as it is now is kept first, so going back can be undone too.
function history.restore(p, file)
  history.snapshot(p, "before_going_back", 0)
  for _, f in ipairs(love.filesystem.getDirectoryItems(p.dir)) do remove_all(p.dir .. "/" .. f) end
  local ok = unpack(file, p.dir)
  -- the project's settings may have changed with it
  local fresh = projects.load(p.id)
  if fresh then p.data = fresh.data end
  return ok
end

-- one .zip with the whole project (inside a folder named after it), to share. Returns the save-folder path
function history.export_zip(p)
  love.filesystem.createDirectory("exports")
  local name = "exports/" .. p.id .. "-project.zip"
  love.filesystem.write(name, zip.build(collect(p.dir, p.id .. "/")))
  return name
end

-- a project .zip someone gave you (bytes) becomes a new project. Returns the project, or nil + why
function history.import_zip(bytes, filename)
  if not bytes or bytes:sub(1, 2) ~= "PK" then return nil, "that isn't a .zip file" end
  local tmp = "import-" .. os.time() .. ".zip"
  love.filesystem.write(tmp, bytes)
  local mp = "import-check-" .. os.time()
  if not love.filesystem.mount(tmp, mp) then love.filesystem.remove(tmp); return nil, "Kotatsu couldn't open that .zip" end
  -- project.json at the top, or inside one folder
  local inside
  if love.filesystem.getInfo(mp .. "/project.json") then inside = ""
  else
    for _, f in ipairs(love.filesystem.getDirectoryItems(mp)) do
      if love.filesystem.getInfo(mp .. "/" .. f .. "/project.json") then inside = f; break end
    end
  end
  local raw = inside and love.filesystem.read(mp .. "/" .. (inside ~= "" and (inside .. "/") or "") .. "project.json")
  love.filesystem.unmount(tmp)
  if not inside then love.filesystem.remove(tmp); return nil, "there's no Kotatsu project in that .zip" end
  local data = json.decode(raw or "") or {}
  local name = data.name or (filename or "Imported"):gsub("%.zip$", "")
  local p = projects.create(name)
  for _, f in ipairs(love.filesystem.getDirectoryItems(p.dir)) do remove_all(p.dir .. "/" .. f) end
  unpack(tmp, p.dir, inside ~= "" and inside or nil)
  love.filesystem.remove(tmp)
  return projects.load(p.id)
end

-- a copy of a project, as a new project ("Meadow copy")
function history.duplicate(p)
  local q = projects.create((p.data.name or p.id) .. " copy", p.data.sprite_size)
  for _, f in ipairs(love.filesystem.getDirectoryItems(q.dir)) do remove_all(q.dir .. "/" .. f) end
  copy_all(p.dir, q.dir)
  local fresh = projects.load(q.id)
  fresh.data.name = (p.data.name or p.id) .. " copy"
  projects.save_data(fresh)
  return fresh
end

return history
