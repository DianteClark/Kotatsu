-- Loading and saving a project's art and maps. Shared by games and the editors.
--
--   sprites.png   the sprite sheet (sheet_size x sheet_size pixels, cells of sprite_size)
--   sprites.json  { "flags": { "12": 3 }, "anims": { "walk": { "start": 1, "frames": 4, "speed": 8 } } }
--                 8 on/off flags per sprite; animations are runs of sprites in a row
--   map.json      { "width": 128, "height": 64,
--                   "layers": [ { "name": "main", "tiles": [...] } ],      row by row, 0 = empty
--                   "objects": [ { "x": 64, "y": 32, "type": "coin" } ],   pixel positions
--                   "terrains": [ { "name": "grass", "base": 32 } ] }      16 auto-tiles from base
--   names.json    { "sprites": { "hero": 1 }, "sfx": { "jump": 3 }, "music": { "theme": 0 } }
--                 names for things, so code can say spr("hero") (made in the Library)

local json = require("lib.json")
local assets = {}

-- read a file, or nil if it isn't there. (In browsers, LÖVE stops with an error when a file is missing,
-- instead of just saying "nothing here", so games always ask first.)
function assets.read(path)
  if love.filesystem.getInfo(path) then return love.filesystem.read(path) end
  return nil
end

assets.SHEET_SIZE = 256
assets.MAP_W, assets.MAP_H = 128, 64

-- how big a new sheet is: 256 sprites for 8x8 (like PICO-8), 256 for 16x16, 256 for 32x32
function assets.sheet_size_for(sprite_size)
  return (sprite_size or 16) * 16
end

function assets.load_sheet_data(dir, new_size)
  local path = dir .. "/sprites.png"
  if love.filesystem.getInfo(path) then
    local ok, data = pcall(love.image.newImageData, path)
    if ok then return data end
  end
  new_size = new_size or assets.SHEET_SIZE
  return love.image.newImageData(new_size, new_size)   -- fully transparent
end

function assets.save_sheet_data(dir, data)
  local file = data:encode("png")
  love.filesystem.write(dir .. "/sprites.png", file:getString())
end

-- returns flags (sprite number -> bits) and anims (name -> { start, frames, speed })
function assets.load_sprite_info(dir)
  local raw = assets.read(dir .. "/sprites.json")
  local flags, anims, sizes = {}, {}, {}
  local t = raw and json.decode(raw)
  if t then
    for k, v in pairs(t.flags or {}) do flags[tonumber(k)] = v end
    -- big sprites: "sizes": { "34": [2, 2] } (sprite 34 is 2 x 2 cells)
    for k, v in pairs(t.sizes or {}) do
      if type(v) == "table" and tonumber(v[1]) and tonumber(v[2]) then sizes[tonumber(k)] = { v[1], v[2] } end
    end
    for name, a in pairs(t.anims or {}) do
      anims[name] = { start = a.start or 1, frames = math.max(1, a.frames or 1), speed = math.max(1, a.speed or 8),
                      -- big sprites (made of several cells) jump `step` cells per frame and are w x h cells
                      step = a.step, w = a.w, h = a.h }
    end
  end
  return flags, anims, sizes
end

function assets.load_flags(dir) return (assets.load_sprite_info(dir)) end

-- extra: more fields to keep in sprites.json (the editor keeps its layer list there)
function assets.save_sprite_info(dir, flags, anims, extra, sizes)
  local out = {}
  for k, v in pairs(flags) do if v ~= 0 then out[tostring(k)] = v end end
  local t = { flags = out, anims = anims or {} }
  if sizes and next(sizes) then
    t.sizes = {}
    for k, v in pairs(sizes) do t.sizes[tostring(k)] = { v[1], v[2] } end
  end
  for k, v in pairs(extra or {}) do t[k] = v end
  love.filesystem.write(dir .. "/sprites.json", json.encode(t, true))
end

function assets.new_map(w, h)
  w, h = w or assets.MAP_W, h or assets.MAP_H
  local tiles, coll = {}, {}
  for i = 1, w * h do tiles[i] = 0; coll[i] = 0 end
  return { width = w, height = h, layers = { { name = "main", tiles = tiles } }, objects = {}, terrains = {},
           collision = coll }
end

-- scenes: the first map is map.json ("main"); every other scene is scenes/<name>.json
function assets.scene_path(dir, scene)
  if scene == nil or scene == "main" then return dir .. "/map.json" end
  return dir .. "/scenes/" .. scene .. ".json"
end

-- every scene in a project: "main" first, then the others in a-z order
function assets.scenes(dir)
  local out = { "main" }
  if love.filesystem.getInfo(dir .. "/scenes") then
    local more = {}
    for _, f in ipairs(love.filesystem.getDirectoryItems(dir .. "/scenes")) do
      local n = f:match("^(.+)%.json$")
      if n and n ~= "main" then more[#more + 1] = n end
    end
    table.sort(more)
    for _, n in ipairs(more) do out[#out + 1] = n end
  end
  return out
end

function assets.load_map(dir, scene)
  local raw = assets.read(assets.scene_path(dir, scene))
  local m = raw and json.decode(raw)
  if not (m and m.width and m.layers and m.layers[1]) then return assets.new_map() end
  for _, layer in ipairs(m.layers) do
    layer.tiles = layer.tiles or {}
    for i = 1, m.width * m.height do layer.tiles[i] = layer.tiles[i] or 0 end
  end
  m.objects = m.objects or {}
  m.terrains = m.terrains or {}
  assets.fix_collision(m)
  return m
end

-- collision: one number per map cell (0 nothing, 1 solid, 2 platform, 3 ladder, 4 hazard)
assets.COLLISION = { "solid", "platform", "ladder", "hazard" }
function assets.fix_collision(m)
  m.collision = m.collision or {}
  for i = 1, m.width * m.height do m.collision[i] = m.collision[i] or 0 end
  for i = m.width * m.height + 1, #m.collision do m.collision[i] = nil end
end
function assets.has_collision(m)
  for _, v in ipairs(m.collision or {}) do if v ~= 0 then return true end end
  return false
end

-- map.json is written so people (and Git) can read it: one map row per line, one object per line.
-- (Kotatsu reads it with the normal JSON reader, so hand edits work too.)
function assets.encode_map(m)
  local out = { "{" }
  local function add(s) out[#out + 1] = s end
  add(('  "width": %d, "height": %d,'):format(m.width, m.height))
  add('  "layers": [')
  for li, layer in ipairs(m.layers) do
    add(('    { "name": %s, "tiles": ['):format(json.encode(layer.name or ("layer" .. li))))
    for row = 0, m.height - 1 do
      local cells = {}
      for col = 1, m.width do cells[col] = tostring(layer.tiles[row * m.width + col] or 0) end
      add("      " .. table.concat(cells, ",") .. (row < m.height - 1 and "," or ""))
    end
    -- anything else a layer carries (kept as it was)
    local extra = {}
    for k, v in pairs(layer) do if k ~= "name" and k ~= "tiles" then extra[#extra + 1] = json.encode(k) .. ": " .. json.encode(v) end end
    table.sort(extra)
    add("    ]" .. (#extra > 0 and (", " .. table.concat(extra, ", ")) or "") .. " }" .. (li < #m.layers and "," or ""))
  end
  add("  ],")
  if assets.has_collision(m) then
    add('  "collision": [')
    for row = 0, m.height - 1 do
      local cells = {}
      for col = 1, m.width do cells[col] = tostring(m.collision[row * m.width + col] or 0) end
      add("    " .. table.concat(cells, ",") .. (row < m.height - 1 and "," or ""))
    end
    add("  ],")
  end
  local function list(name, items, last)
    if #items == 0 then add(('  "%s": []%s'):format(name, last and "" or ",")); return end
    add(('  "%s": ['):format(name))
    for i, it in ipairs(items) do add("    " .. json.encode(it) .. (i < #items and "," or "")) end
    add("  ]" .. (last and "" or ","))
  end
  -- other top-level things a map might have (kept as they were)
  local rest = {}
  for k, v in pairs(m) do
    if k ~= "width" and k ~= "height" and k ~= "layers" and k ~= "objects" and k ~= "terrains" and k ~= "collision" then
      rest[#rest + 1] = "  " .. json.encode(k) .. ": " .. json.encode(v) .. ","
    end
  end
  table.sort(rest)
  for _, r in ipairs(rest) do add(r) end
  list("objects", m.objects or {})
  list("terrains", m.terrains or {}, true)
  add("}")
  return table.concat(out, "\n") .. "\n"
end

-- names --------------------------------------------------------------------------------------------
assets.NAME_KINDS = { "sprites", "sfx", "music" }
-- every thing without a name of its own still has one: sprite_12, sfx_3, music_0
assets.AUTO = { sprites = "sprite_", sfx = "sfx_", music = "music_" }

function assets.load_names(dir)
  local raw = assets.read(dir .. "/names.json")
  local ok, t = pcall(function() return raw and json.decode(raw) end)
  t = ok and type(t) == "table" and t or {}
  local out = {}
  for _, kind in ipairs(assets.NAME_KINDS) do
    out[kind] = {}
    for name, n in pairs(type(t[kind]) == "table" and t[kind] or {}) do
      if type(n) == "number" then out[kind][name] = n end
    end
  end
  return out
end

function assets.save_names(dir, names)
  local empty = true
  for _, kind in ipairs(assets.NAME_KINDS) do
    if next(names[kind] or {}) then empty = false end
  end
  if empty then
    if love.filesystem.getInfo(dir .. "/names.json") then love.filesystem.remove(dir .. "/names.json") end
    return
  end
  love.filesystem.write(dir .. "/names.json", json.encode(names))
end

-- a name (or a number) to a number: "hero" -> 1, "sprite_12" -> 12, 12 -> 12; nil if there's no such name
function assets.resolve(names, kind, v)
  if type(v) ~= "string" then return v end
  local n = names and names[kind] and names[kind][v]
  if n then return n end
  local auto = v:match("^" .. assets.AUTO[kind] .. "(%d+)$")
  return auto and tonumber(auto) or nil
end

-- the name to show for a number: its own name, or the automatic one
function assets.name_of(names, kind, n)
  for name, m in pairs(names and names[kind] or {}) do
    if m == n then return name, true end
  end
  return assets.AUTO[kind] .. n, false
end

function assets.save_map(dir, m, scene)
  if scene and scene ~= "main" then love.filesystem.createDirectory(dir .. "/scenes") end
  love.filesystem.write(assets.scene_path(dir, scene), assets.encode_map(m))
end

return assets
