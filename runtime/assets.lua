-- Loading and saving a project's art and maps. Shared by games and the editors.
--
--   sprites.png   the sprite sheet (sheet_size x sheet_size pixels, cells of sprite_size)
--   sprites.json  sprite flags: { "flags": { "12": 3, ... } }  (8 on/off flags per sprite)
--   map.json      { "width": 128, "height": 64, "layers": [ { "name": "main", "tiles": [...] } ] }
--                 tiles are sprite numbers, row by row; 0 means empty

local json = require("lib.json")
local assets = {}

assets.SHEET_SIZE = 256
assets.MAP_W, assets.MAP_H = 128, 64

function assets.load_sheet_data(dir)
  local path = dir .. "/sprites.png"
  if love.filesystem.getInfo(path) then
    local ok, data = pcall(love.image.newImageData, path)
    if ok then return data end
  end
  return love.image.newImageData(assets.SHEET_SIZE, assets.SHEET_SIZE)   -- fully transparent
end

function assets.save_sheet_data(dir, data)
  local file = data:encode("png")
  love.filesystem.write(dir .. "/sprites.png", file:getString())
end

function assets.load_flags(dir)
  local raw = love.filesystem.read(dir .. "/sprites.json")
  local flags = {}
  if raw then
    local t = json.decode(raw)
    if t and t.flags then
      for k, v in pairs(t.flags) do flags[tonumber(k)] = v end
    end
  end
  return flags
end

function assets.save_flags(dir, flags)
  local out = {}
  for k, v in pairs(flags) do if v ~= 0 then out[tostring(k)] = v end end
  love.filesystem.write(dir .. "/sprites.json", json.encode({ flags = out }, true))
end

function assets.new_map(w, h)
  w, h = w or assets.MAP_W, h or assets.MAP_H
  local tiles = {}
  for i = 1, w * h do tiles[i] = 0 end
  return { width = w, height = h, layers = { { name = "main", tiles = tiles } } }
end

function assets.load_map(dir)
  local raw = love.filesystem.read(dir .. "/map.json")
  local m = raw and json.decode(raw)
  if not (m and m.width and m.layers and m.layers[1]) then return assets.new_map() end
  for _, layer in ipairs(m.layers) do
    for i = 1, m.width * m.height do layer.tiles[i] = layer.tiles[i] or 0 end
  end
  return m
end

function assets.save_map(dir, m)
  love.filesystem.write(dir .. "/map.json", json.encode(m))
end

return assets
