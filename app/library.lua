-- The Library: every sprite, sound and song in a project, with names, where each one is used, and safe
-- rename and delete. Also asset packs (share a few things with another project) and templates (start new
-- projects from one of yours).
--
-- Names live in names.json (see runtime/assets.lua). Everything has a name even before you give it one:
-- sprite_12, sfx_3, music_0. Giving it your own name means code can say spr("hero"), and if you rename it
-- later, the Library changes your code to match.

local assets = require("runtime.assets")
local audio = require("runtime.audio")
local music = require("runtime.music")
local json = require("lib.json")
local zip = require("lib.zip")
local projects = require("app.projects")
local history = require("app.history")

local library = {}

library.KINDS = {
  sprites = { what = "sprite", calls = { "spr", "fget", "fset" } },
  sfx = { what = "sound", calls = { "sfx" } },
  music = { what = "song", calls = { "music" } },
}

-- code without comments (so a commented-out spr(3) isn't "used")
local function strip(src)
  src = src:gsub("%-%-%[(=*)%[.-%]%1%]", function(c) return (c:gsub("[^\n]", "")) end)
  return (src:gsub("%-%-[^\n]*", ""))
end

-- every script in the project: { path = "main.lua", file = full path }
function library.scripts(dir)
  local out = {}
  local function walk(sub)
    for _, f in ipairs(love.filesystem.getDirectoryItems(dir .. sub)) do
      local rel = sub == "" and f or (sub:sub(2) .. "/" .. f)
      local info = love.filesystem.getInfo(dir .. sub .. "/" .. f)
      if info and info.type == "directory" and f ~= "sprite-layers" and f ~= "sounds" and f ~= "scenes" then
        walk(sub .. "/" .. f)
      elseif info and info.type == "file" and f:match("%.lua$") then
        out[#out + 1] = { path = rel, file = dir .. "/" .. rel }
      end
    end
  end
  walk("")
  table.sort(out, function(a, b) return a.path < b.path end)
  return out
end

-- the sheets to change: sprites.png and, if the sheet has layers, every layer picture
local function sheets(project)
  local dir = project.dir
  local size = project.data.sprite_size or 16
  local list = { { path = dir .. "/sprites.png", data = assets.load_sheet_data(dir, assets.sheet_size_for(size)), first = true } }
  for i = 1, 16 do
    local path = dir .. "/sprite-layers/" .. i .. ".png"
    if love.filesystem.getInfo(path) then
      list[#list + 1] = { path = path, data = love.image.newImageData(path), first = i == 1, layer = true }
    end
  end
  return list
end
local function save_sheets(list)
  for _, s in ipairs(list) do
    if s.layer then love.filesystem.write(s.path, s.data:encode("png"):getString())
    else assets.save_sheet_data(s.path:match("^(.*)/sprites%.png$"), s.data) end
  end
end

-- sprites.json as it is (so fields this module doesn't know about are kept)
local function sprite_json(dir)
  local raw = assets.read(dir .. "/sprites.json")
  local t = raw and json.decode(raw) or {}
  t.flags, t.anims, t.sizes = t.flags or {}, t.anims or {}, t.sizes or {}
  return t
end
local function save_sprite_json(dir, t)
  if not next(t.sizes) then t.sizes = nil end
  love.filesystem.write(dir .. "/sprites.json", json.encode(t, true))
end

local function sfx_json(dir)
  local raw = assets.read(dir .. "/sfx.json")
  local t = raw and json.decode(raw) or {}
  t.sfx = t.sfx or {}
  return t
end

-- is a block of the sheet empty (every pixel see-through)?
local function empty_block(data, x0, y0, w, h)
  for y = y0, math.min(y0 + h, data:getHeight()) - 1 do
    for x = x0, math.min(x0 + w, data:getWidth()) - 1 do
      local _, _, _, a = data:getPixel(x, y)
      if a > 0 then return false end
    end
  end
  return true
end

-- everything in the project ------------------------------------------------------------------------------
-- returns { sprites = { { n, w, h, name, named } }, sfx = {...}, music = {...}, scenes = {...}, sounds = {...} }
function library.items(project)
  local dir = project.dir
  local names = assets.load_names(dir)
  local size = project.data.sprite_size or 16
  local data = assets.load_sheet_data(dir, assets.sheet_size_for(size))
  local _, _, sizes = assets.load_sprite_info(dir)
  local cols, rows = data:getWidth() / size, data:getHeight() / size
  local out = { sprites = {}, sfx = {}, music = {}, scenes = assets.scenes(dir), sounds = {} }
  -- (cells inside a big sprite belong to it)
  local owned = {}
  for n, s in pairs(sizes) do
    for dy = 0, s[2] - 1 do for dx = 0, s[1] - 1 do
      if dx > 0 or dy > 0 then owned[n + dy * cols + dx] = true end
    end end
  end
  for n = 0, cols * rows - 1 do
    if not owned[n] then
      local w, h = sizes[n] and sizes[n][1] or 1, sizes[n] and sizes[n][2] or 1
      local name, named = assets.name_of(names, "sprites", n)
      if named or not empty_block(data, (n % cols) * size, math.floor(n / cols) * size, w * size, h * size) then
        out.sprites[#out.sprites + 1] = { n = n, w = w, h = h, name = name, named = named }
      end
    end
  end
  local bank = audio.load_bank(dir, json)
  for n = 0, audio.SLOTS - 1 do
    local name, named = assets.name_of(names, "sfx", n)
    if named or (bank[n] and audio.length(bank[n]) > 0) then
      out.sfx[#out.sfx + 1] = { n = n, name = name, named = named }
    end
  end
  local m = music.load(dir, json)
  for n = 0, music.PATTERNS - 1 do
    local name, named = assets.name_of(names, "music", n)
    if named or #(m.patterns[n] or {}) > 0 then
      out.music[#out.music + 1] = { n = n, name = name, named = named }
    end
  end
  if love.filesystem.getInfo(dir .. "/sounds") then
    for _, f in ipairs(love.filesystem.getDirectoryItems(dir .. "/sounds")) do
      if f:match("%.%a+$") then out.sounds[#out.sounds + 1] = f end
    end
  end
  return out
end

-- where is it used? ---------------------------------------------------------------------------------------
-- returns a list of { text = "main.lua line 12", file = "main.lua", line = 12 } (file/line for code)
function library.used_by(project, kind, n)
  local dir = project.dir
  local names = assets.load_names(dir)
  local own = assets.name_of(names, kind, n)
  local auto = assets.AUTO[kind] .. n
  local out = {}
  for _, s in ipairs(library.scripts(dir)) do
    local ln = 0
    for line in (strip(love.filesystem.read(s.file) or "") .. "\n"):gmatch("(.-)\n") do
      ln = ln + 1
      local hit = false
      for _, call in ipairs(library.KINDS[kind].calls) do
        local pre = "%f[%w_]" .. call .. "%s*%(%s*"
        if line:find(pre .. n .. "%f[^%w_.]") or line:find(pre .. "[\"']" .. own:gsub("%p", "%%%0") .. "[\"']")
            or line:find(pre .. "[\"']" .. auto .. "[\"']") then
          hit = true
        end
      end
      if kind == "sprites" and line:find("%f[%w_]mset%s*%(") and
          (line:find("[\"']" .. own:gsub("%p", "%%%0") .. "[\"']") or line:find(",%s*" .. n .. "%s*[,%)]")) then
        hit = true
      end
      if hit then out[#out + 1] = { text = ("%s line %d"):format(s.path, ln), file = s.path, line = ln } end
    end
  end
  if kind == "sprites" then
    -- the map, in every scene
    local list = { "main" }
    for _, sc in ipairs(assets.scenes(dir)) do if sc ~= "main" then list[#list + 1] = sc end end
    for _, sc in ipairs(list) do
      local m = assets.load_map(dir, sc)
      local count = 0
      for _, layer in ipairs(m.layers or {}) do
        for _, t in pairs(layer.tiles or {}) do if t == n then count = count + 1 end end
      end
      if count > 0 then
        out[#out + 1] = { text = ("map%s: %d tile%s"):format(sc == "main" and "" or (" (" .. sc .. ")"), count, count == 1 and "" or "s"),
                          map = true }
      end
    end
    -- animations that show it
    local _, anims = assets.load_sprite_info(dir)
    for name, a in pairs(anims) do
      local step = a.step or 1
      for f = 0, a.frames - 1 do
        if a.start + f * step == n then out[#out + 1] = { text = "animation " .. name }; break end
      end
    end
  end
  -- code-free games (Events)
  local raw = assets.read(dir .. "/events.json")
  if raw then
    local key = ({ sprites = "sprite", sfx = "sfx", music = "music" })[kind]
    local count = 0
    local function walk(t)
      for k, v in pairs(t) do
        if type(v) == "table" then walk(v)
        elseif k == key and (v == n or v == own) then count = count + 1 end
      end
    end
    local ok, ev = pcall(json.decode, raw)
    if ok and type(ev) == "table" then walk(ev) end
    if count > 0 then out[#out + 1] = { text = ("events: %d block%s"):format(count, count == 1 and "" or "s") } end
  end
  return out
end

-- take a sprite off the map, in every scene and layer (the sprite itself stays). Returns how many tiles.
function library.clear_from_map(project, n)
  local dir = project.dir
  pcall(history.snapshot, project, "before_clear_map", 0)
  local total = 0
  local list = { "main" }
  for _, sc in ipairs(assets.scenes(dir)) do if sc ~= "main" then list[#list + 1] = sc end end
  for _, sc in ipairs(list) do
    local m = assets.load_map(dir, sc)
    local count = 0
    for _, layer in ipairs(m.layers or {}) do
      for i, t in pairs(layer.tiles or {}) do
        if t == n then layer.tiles[i] = 0; count = count + 1 end
      end
    end
    if count > 0 then assets.save_map(dir, m, sc); total = total + count end
  end
  return total
end

-- naming --------------------------------------------------------------------------------------------------
-- can this be a name? returns true, or false and why
function library.check_name(project, kind, n, name)
  if not name:match("^[%a_][%w_]*$") then
    return false, "Names use letters, numbers and _ (and don't start with a number)."
  end
  local auto = name:match("^" .. assets.AUTO[kind] .. "(%d+)$")
  if auto and tonumber(auto) ~= n then return false, ("%s is the automatic name of another one."):format(name) end
  local names = assets.load_names(project.dir)
  local other = names[kind][name]
  if other and other ~= n then return false, ("Another %s is already called %s."):format(library.KINDS[kind].what, name) end
  return true
end

-- give something a name (or a new one). Code that used the old name is changed to match.
-- Returns true and how many lines of code changed, or false and why.
function library.rename(project, kind, n, name)
  local ok, why = library.check_name(project, kind, n, name)
  if not ok then return false, why end
  local dir = project.dir
  local names = assets.load_names(dir)
  local old = assets.name_of(names, kind, n)
  if old == name then return true, 0 end
  pcall(history.snapshot, project, "before_rename", 0)
  for k, m in pairs(names[kind]) do if m == n then names[kind][k] = nil end end
  if not name:match("^" .. assets.AUTO[kind] .. "%d+$") then names[kind][name] = n end
  assets.save_names(dir, names)
  -- change the code: spr("old") -> spr("new") (only inside the calls that use this kind of thing)
  local changed = 0
  local esc = old:gsub("%p", "%%%0")
  for _, s in ipairs(library.scripts(dir)) do
    local src = love.filesystem.read(s.file) or ""
    local new, count = src, 0
    local calls = {}
    for _, c in ipairs(library.KINDS[kind].calls) do calls[#calls + 1] = c end
    if kind == "sprites" then calls[#calls + 1] = "mset" end
    for _, call in ipairs(calls) do
      local pat = "(%f[%w_]" .. call .. "%s*%([^\n%)]-)([\"'])" .. esc .. "%2"
      local c
      new, c = new:gsub(pat, function(pre, q) return pre .. q .. name .. q end)
      count = count + c
    end
    if count > 0 then
      love.filesystem.write(s.file, new)
      changed = changed + count
    end
  end
  return true, changed
end

-- delete --------------------------------------------------------------------------------------------------
-- removes the thing (a copy of the project goes in the time machine first). Returns true.
function library.delete(project, kind, n)
  local dir = project.dir
  pcall(history.snapshot, project, "before_delete", 0)
  local names = assets.load_names(dir)
  for k, m in pairs(names[kind]) do if m == n then names[kind][k] = nil end end
  assets.save_names(dir, names)
  if kind == "sprites" then
    local size = project.data.sprite_size or 16
    local t = sprite_json(dir)
    local s = t.sizes[tostring(n)]
    local w, h = s and s[1] or 1, s and s[2] or 1
    local list = sheets(project)
    local cols = list[1].data:getWidth() / size
    local x0, y0 = (n % cols) * size, math.floor(n / cols) * size
    for _, sh in ipairs(list) do
      for y = y0, y0 + h * size - 1 do for x = x0, x0 + w * size - 1 do sh.data:setPixel(x, y, 0, 0, 0, 0) end end
    end
    save_sheets(list)
    t.sizes[tostring(n)], t.flags[tostring(n)] = nil, nil
    save_sprite_json(dir, t)
  elseif kind == "sfx" then
    local t = sfx_json(dir)
    t.sfx[tostring(n)] = nil
    love.filesystem.write(dir .. "/sfx.json", json.encode(t))
  elseif kind == "music" then
    local m = music.load(dir, json)
    m.patterns[n] = {}
    music.save(dir, json, m)
  end
  return true
end

-- asset packs ----------------------------------------------------------------------------------------------
-- A pack is a .kpack file (a zip) with pack.json and a picture per sprite. Packs keep their names, so code
-- that says spr("hero") works in the project you add the pack to.
library.PACKS = "packs"

function library.pack_list()
  love.filesystem.createDirectory(library.PACKS)
  local out = {}
  for _, f in ipairs(love.filesystem.getDirectoryItems(library.PACKS)) do
    if f:match("%.kpack$") then out[#out + 1] = f:gsub("%.kpack$", "") end
  end
  table.sort(out)
  return out
end

-- picks = { sprites = { n, ... }, sfx = { n, ... }, music = { n, ... } }. Returns the pack's file path.
function library.save_pack(project, picks, name)
  local dir = project.dir
  local names = assets.load_names(dir)
  local size = project.data.sprite_size or 16
  local data = assets.load_sheet_data(dir, assets.sheet_size_for(size))
  local cols = data:getWidth() / size
  local info = sprite_json(dir)
  local files = {}
  local pack = { kotatsu_pack = 1, name = name, sprite_size = size, sprites = {}, sfx = {}, music = {} }
  for i, n in ipairs(picks.sprites or {}) do
    local s = info.sizes[tostring(n)]
    local w, h = (s and s[1] or 1) * size, (s and s[2] or 1) * size
    local img = love.image.newImageData(w, h)
    img:paste(data, 0, 0, (n % cols) * size, math.floor(n / cols) * size, w, h)
    local file = "sprites/" .. i .. ".png"
    files[#files + 1] = { name = file, data = img:encode("png"):getString() }
    pack.sprites[#pack.sprites + 1] = { name = (assets.name_of(names, "sprites", n)), file = file, flags = info.flags[tostring(n)] }
  end
  local sx = sfx_json(dir)
  for _, n in ipairs(picks.sfx or {}) do
    if sx.sfx[tostring(n)] then
      pack.sfx[#pack.sfx + 1] = { name = (assets.name_of(names, "sfx", n)), def = sx.sfx[tostring(n)] }
    end
  end
  local m = music.load(dir, json)
  pack.bpm = m.bpm
  for _, n in ipairs(picks.music or {}) do
    pack.music[#pack.music + 1] = { name = (assets.name_of(names, "music", n)), notes = m.patterns[n] or {} }
  end
  table.insert(files, 1, { name = "pack.json", data = json.encode(pack, true) })
  love.filesystem.createDirectory(library.PACKS)
  local path = ("%s/%s.kpack"):format(library.PACKS, projects.slug(name))
  love.filesystem.write(path, zip.build(files))
  return path
end

-- a free name: hero, hero_2, hero_3... (things that only had an automatic name, like sprite_12, are named
-- after the pack instead, since their old number means nothing here: forest_1, forest_2...)
local function free_name(names, kind, name, pack_base)
  local auto = not name or name:match("^" .. assets.AUTO[kind] .. "%d+$")
  if not auto and not names[kind][name] then return name end
  local base = auto and pack_base or name
  local i = auto and 1 or 2
  while names[kind][base .. "_" .. i] do i = i + 1 end
  return base .. "_" .. i
end

-- add a pack (a path in the save folder) to a project. Returns a summary
-- { sprites = 3, sfx = 1, music = 0, names = { "hero", ... } } or nil and why.
function library.add_pack(project, path)
  local mp = "kpack-" .. os.time() .. "-" .. math.random(1000)
  if not love.filesystem.mount(path, mp) then return nil, "Kotatsu couldn't open that pack." end
  local ok, pack = pcall(function() return json.decode(love.filesystem.read(mp .. "/pack.json")) end)
  if not ok or type(pack) ~= "table" or not pack.kotatsu_pack then
    love.filesystem.unmount(path)
    return nil, "That isn't a Kotatsu pack."
  end
  local dir = project.dir
  pcall(history.snapshot, project, "before_pack", 0)
  local names = assets.load_names(dir)
  local base = projects.slug(tostring(pack.name or "pack")):gsub("%-", "_")
  if not base:match("^[%a_]") then base = "pack_" .. base end
  local summary = { sprites = 0, sfx = 0, music = 0, names = {}, full = false }
  -- sprites: each goes into the first free spot big enough for it
  if pack.sprites and #pack.sprites > 0 then
    local size = project.data.sprite_size or 16
    local list = sheets(project)
    local sheet = list[1].data
    local cols, rows = sheet:getWidth() / size, sheet:getHeight() / size
    local info = sprite_json(dir)
    local busy = { [0] = true }        -- (sprite 0 means "empty" in the map, so it stays free)
    for n = 1, cols * rows - 1 do
      if not empty_block(sheet, (n % cols) * size, math.floor(n / cols) * size, size, size) then busy[n] = true end
    end
    for k, s in pairs(info.sizes) do
      local n = tonumber(k)
      for dy = 0, s[2] - 1 do for dx = 0, s[1] - 1 do busy[n + dy * cols + dx] = true end end
    end
    for _, sp in ipairs(pack.sprites) do
      local pok, img = pcall(love.image.newImageData, mp .. "/" .. sp.file)
      if pok then
        local bw, bh = math.ceil(img:getWidth() / size), math.ceil(img:getHeight() / size)
        local spot
        for n = 1, cols * rows - 1 do
          if n % cols + bw <= cols and math.floor(n / cols) + bh <= rows then
            local free = true
            for dy = 0, bh - 1 do for dx = 0, bw - 1 do if busy[n + dy * cols + dx] then free = false end end end
            if free then spot = n; break end
          end
        end
        if not spot then summary.full = true; break end
        for dy = 0, bh - 1 do for dx = 0, bw - 1 do busy[spot + dy * cols + dx] = true end end
        local x0, y0 = (spot % cols) * size, math.floor(spot / cols) * size
        for _, sh in ipairs(list) do
          if sh.first then
            sh.data:paste(img, x0, y0, 0, 0, img:getWidth(), img:getHeight())
          else
            for y = y0, y0 + bh * size - 1 do for x = x0, x0 + bw * size - 1 do sh.data:setPixel(x, y, 0, 0, 0, 0) end end
          end
        end
        -- (with layers, sprites.png is rebuilt from them, so the flat sheet gets the picture too)
        if list[2] then list[1].data:paste(img, x0, y0, 0, 0, img:getWidth(), img:getHeight()) end
        if bw > 1 or bh > 1 then info.sizes[tostring(spot)] = { bw, bh } end
        if sp.flags then info.flags[tostring(spot)] = sp.flags end
        local nm = free_name(names, "sprites", sp.name, base)
        names.sprites[nm] = spot
        summary.names[#summary.names + 1] = nm
        summary.sprites = summary.sprites + 1
      end
    end
    save_sheets(list)
    save_sprite_json(dir, info)
  end
  -- sounds and songs: the first empty slots
  if pack.sfx and #pack.sfx > 0 then
    local t = sfx_json(dir)
    local bank = audio.load_bank(dir, json)
    for _, s in ipairs(pack.sfx) do
      local spot
      for n = 0, audio.SLOTS - 1 do
        if not t.sfx[tostring(n)] and not (bank[n] and audio.length(bank[n]) > 0) then spot = n; break end
      end
      if not spot then summary.full = true; break end
      t.sfx[tostring(spot)] = s.def
      local nm = free_name(names, "sfx", s.name, base)
      names.sfx[nm] = spot
      summary.names[#summary.names + 1] = nm
      summary.sfx = summary.sfx + 1
    end
    love.filesystem.write(dir .. "/sfx.json", json.encode(t))
  end
  if pack.music and #pack.music > 0 then
    local m = music.load(dir, json)
    for _, s in ipairs(pack.music) do
      local spot
      for n = 0, music.PATTERNS - 1 do
        if #(m.patterns[n] or {}) == 0 then spot = n; break end
      end
      if not spot then summary.full = true; break end
      m.patterns[spot] = s.notes or {}
      local nm = free_name(names, "music", s.name, base)
      names.music[nm] = spot
      summary.names[#summary.names + 1] = nm
      summary.music = summary.music + 1
    end
    music.save(dir, json, m)
  end
  assets.save_names(dir, names)
  love.filesystem.unmount(path)
  return summary
end

-- templates ---------------------------------------------------------------------------------------------
-- A template is a whole project kept in templates/, offered when you make a new project.
library.TEMPLATES = "templates"

function library.save_template(project, name)
  love.filesystem.createDirectory(library.TEMPLATES)
  local id = projects.slug(name)
  local dst = library.TEMPLATES .. "/" .. id
  local function clear(d)
    for _, f in ipairs(love.filesystem.getDirectoryItems(d)) do
      if love.filesystem.getInfo(d .. "/" .. f, "directory") then clear(d .. "/" .. f) end
      love.filesystem.remove(d .. "/" .. f)
    end
  end
  if love.filesystem.getInfo(dst) then clear(dst) end
  projects.copy_folder(project.dir, dst)
  local raw = love.filesystem.read(dst .. "/project.json")
  local data = raw and json.decode(raw) or {}
  data.template_name = name
  love.filesystem.write(dst .. "/project.json", json.encode(data, true))
  return id
end

function library.templates()
  love.filesystem.createDirectory(library.TEMPLATES)
  local out = {}
  for _, id in ipairs(love.filesystem.getDirectoryItems(library.TEMPLATES)) do
    local raw = love.filesystem.read(library.TEMPLATES .. "/" .. id .. "/project.json")
    local ok, data = pcall(json.decode, raw or "")
    if ok and type(data) == "table" then
      out[#out + 1] = { id = id, name = data.template_name or data.name or id,
                        thumb = library.TEMPLATES .. "/" .. id .. "/thumb.png" }
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

function library.delete_template(id)
  local function clear(d)
    for _, f in ipairs(love.filesystem.getDirectoryItems(d)) do
      if love.filesystem.getInfo(d .. "/" .. f, "directory") then clear(d .. "/" .. f) end
      love.filesystem.remove(d .. "/" .. f)
    end
  end
  local d = library.TEMPLATES .. "/" .. id
  clear(d)
  love.filesystem.remove(d)
end

-- a new project from a template
function library.from_template(id, name)
  local p = projects.create(name)
  for _, f in ipairs(love.filesystem.getDirectoryItems(p.dir)) do love.filesystem.remove(p.dir .. "/" .. f) end
  projects.copy_folder(library.TEMPLATES .. "/" .. id, p.dir)
  local fresh = projects.load(p.id)
  fresh.data.name, fresh.data.template_name = name, nil
  projects.save_data(fresh)
  return fresh
end

return library
