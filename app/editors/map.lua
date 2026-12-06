-- The map editor: paint tiles from your sprite sheet onto a big grid.
--
-- Tools (keys): B brush, E eraser, G fill, R rectangle, T terrain (auto-tiles), J objects.
-- Terrain: pick the first of 16 tiles in a row of the sheet, press "Make terrain", then paint;
-- edges and corners pick themselves (see docs/API.md for the 16-tile layout).
-- Objects: type a kind ("player", "coin"...) and click to place; right-click removes.
-- Left mouse paints, right mouse picks the tile under the cursor.
-- Drag on the sprite sheet to pick a multi-tile stamp.
-- Pan: middle mouse drag, Space + drag, or the arrow keys. Zoom: mouse wheel.
-- Ctrl+Z / Ctrl+Y undo and redo. The dashed box shows one screen.

local ui = require("ui.ui")
local theme = require("ui.theme")
local Panel = require("ui.panel")
local assets = require("runtime.assets")

local Map = {}
Map.__index = Map

local TOOLS = {
  { id = "brush", key = "b", label = "Brush", tip = "Paint the picked tile(s) (B). Drag on the sheet to pick a big stamp." },
  { id = "eraser", key = "e", label = "Eraser", tip = "Clear tiles (E)" },
  { id = "fill", key = "g", label = "Fill", tip = "Fill an area with the picked tile (G)" },
  { id = "rect", key = "r", label = "Rect", tip = "Drag to fill a box with the picked tile (R)" },
  { id = "terrain", key = "t", label = "Terrain", tip = "Paint auto-tiling ground that joins up by itself (T). Right-click erases." },
  { id = "object", key = "j", label = "Object", tip = "Place things your code can find with objects(\"type\") (J). Right-click removes." },
}

function Map.new(project)
  local self = setmetatable({ project = project }, Map)
  self.size = project.data.sprite_size or 16
  self.screen_w, self.screen_h = project.data.width or 480, project.data.height or 270
  self.scene = "main"
  self.map = assets.load_map(project.dir)
  self:reload_sheet()
  self.tool = "brush"
  self.stamp = { x = 1, y = 0, w = 1, h = 1 }   -- in sheet cells
  self.zoom = 2
  self.camx, self.camy = -40, -40
  self.undo, self.redo = {}, {}
  self.dirty = false
  self.grid = true
  self.layer = 1
  self.hidden = {}
  self.object_kind = { text = "player" }
  self.coll_kind = 1           -- 1 solid, 2 platform, 3 ladder, 4 hazard
  self.terrain = self.map.terrains[1] and 1 or nil
  return self
end

-- the sprite editor may change the sheet; pick up its latest pixels
function Map:reload_sheet(data)
  data = data or assets.load_sheet_data(self.project.dir)
  if self.sheet and self.sheet:getWidth() == data:getWidth() and self.sheet:getHeight() == data:getHeight() then
    self.sheet:replacePixels(data)
  else
    self.sheet = love.graphics.newImage(data)
    self.sheet:setFilter("nearest", "nearest")
  end
  self.sheet_data, self.tile_colours, self.mini_t = data, nil, 0
  self.cols = math.floor(self.sheet:getWidth() / self.size)
  self.quads = {}
end

function Map:quad(n)
  local q = self.quads[n]
  if not q then
    q = love.graphics.newQuad((n % self.cols) * self.size, math.floor(n / self.cols) * self.size,
                              self.size, self.size, self.sheet:getWidth(), self.sheet:getHeight())
    self.quads[n] = q
  end
  return q
end

-- self.layer is a layer number, or "coll" while painting collision
function Map:coll_mode() return self.layer == "coll" end
function Map:tiles()
  if self.layer == "coll" then return self.map.collision end
  return self.map.layers[self.layer].tiles
end
-- what painting puts down: a tile from the stamp, or the collision kind
function Map:paint_value(dx, dy)
  if self.layer == "coll" then return self.coll_kind end
  return (self.stamp.y + (dy or 0)) * self.cols + self.stamp.x + (dx or 0)
end
function Map:get(tx, ty)
  if tx < 0 or ty < 0 or tx >= self.map.width or ty >= self.map.height then return nil end
  return self:tiles()[ty * self.map.width + tx + 1]
end
function Map:set(tx, ty, v)
  if tx < 0 or ty < 0 or tx >= self.map.width or ty >= self.map.height then return end
  self:tiles()[ty * self.map.width + tx + 1] = v
  self.map.collision_painted = nil
  self.dirty = true
end

function Map:save()
  if not self.dirty then return false end
  assets.save_map(self.project.dir, self.map, self.scene)
  self.dirty = false
  return true
end

-- scenes: other maps in the same project ("main" is map.json) ---------------------------------------
function Map:scenes() return assets.scenes(self.project.dir) end

function Map:switch_scene(name)
  if name == self.scene then return end
  self:save()
  self.scene = name
  self.map = assets.load_map(self.project.dir, name)
  self.undo, self.redo = {}, {}
  if self.layer ~= "coll" then self.layer = 1 end
  self.hidden = {}
  self.version = (self.version or 0) + 1
  self.fitted = false          -- (the next draw shows the whole new map)
end

function Map:new_scene(name)
  name = (name or ""):gsub("[^%w_%-]", "_")
  if name == "" or name == "main" then return nil, "Pick another name" end
  for _, n in ipairs(self:scenes()) do if n == name then return nil, name .. " already exists" end end
  local m = assets.new_map(self.map.width, self.map.height)
  assets.save_map(self.project.dir, m, name)
  self:switch_scene(name)
  return name
end

-- renaming a scene also fixes every door that goes to it
function Map:rename_scene(old, new)
  new = (new or ""):gsub("[^%w_%-]", "_")
  if old == "main" then return nil, "The first scene is always called main" end
  if new == "" or new == "main" then return nil, "Pick another name" end
  for _, n in ipairs(self:scenes()) do if n == new then return nil, new .. " already exists" end end
  self:save()
  local dir = self.project.dir
  love.filesystem.write(assets.scene_path(dir, new), love.filesystem.read(assets.scene_path(dir, old)))
  love.filesystem.remove(assets.scene_path(dir, old))
  for _, n in ipairs(self:scenes()) do
    local m = assets.load_map(dir, n)
    local changed = false
    for _, o in ipairs(m.objects) do if o.to == old then o.to = new; changed = true end end
    if changed then assets.save_map(dir, m, n) end
  end
  if self.scene == old then self.scene = new end
  self.map = assets.load_map(dir, self.scene)
  self.version = (self.version or 0) + 1
  return new
end

function Map:delete_scene(name)
  if name == "main" then return false end
  love.filesystem.remove(assets.scene_path(self.project.dir, name))
  if self.scene == name then
    self.dirty = false
    self.scene = nil
    self:switch_scene("main")
  end
  return true
end

local function copy(t)
  local c = {}
  for i = 1, #t do c[i] = t[i] end    -- (unpack can't handle big maps)
  return c
end

local function copy_objects(list)
  local c = {}
  for i, o in ipairs(list) do
    c[i] = {}
    for k, v in pairs(o) do c[i][k] = v end
  end
  return c
end

function Map:state()
  return { layer = self.layer, tiles = copy(self:tiles()), objects = copy_objects(self.map.objects) }
end

function Map:push_undo()
  self.version = (self.version or 0) + 1      -- (a game running beside the editors watches this)
  self.undo[#self.undo + 1] = self:state()
  if #self.undo > 60 then table.remove(self.undo, 1) end
  self.redo = {}
end

-- the whole map (every layer and its size), for undoing a resize
function Map:full_state()
  local layers = {}
  for i, l in ipairs(self.map.layers) do layers[i] = { name = l.name, tiles = copy(l.tiles) } end
  return { full = true, width = self.map.width, height = self.map.height, layers = layers,
           objects = copy_objects(self.map.objects), collision = copy(self.map.collision) }
end

function Map:restore(from, to)
  local s = table.remove(from)
  if not s then return end
  self.version = (self.version or 0) + 1
  to[#to + 1] = s.full and self:full_state() or self:state()
  if s.full then
    self.map.width, self.map.height, self.map.layers = s.width, s.height, s.layers
    self.map.collision = s.collision or self.map.collision
    if self.layer ~= "coll" then self.layer = math.min(self.layer, #s.layers) end
  elseif s.layer == "coll" then
    self.map.collision = s.tiles
  elseif self.map.layers[s.layer] then
    self.map.layers[s.layer].tiles = s.tiles
  end
  self.map.objects = s.objects
  self.dirty = true
end

-- make the map bigger or smaller (tiles keep their place from the top-left; things outside are dropped)
function Map:resize(nw, nh)
  nw, nh = math.max(8, math.min(1024, nw)), math.max(8, math.min(1024, nh))
  if nw == self.map.width and nh == self.map.height then return end
  self.undo[#self.undo + 1] = self:full_state()
  self.redo = {}
  local ow = self.map.width
  for _, l in ipairs(self.map.layers) do
    local t = {}
    for ty = 0, nh - 1 do
      for tx = 0, nw - 1 do
        local v = 0
        if tx < ow and ty < self.map.height then v = l.tiles[ty * ow + tx + 1] or 0 end
        t[ty * nw + tx + 1] = v
      end
    end
    l.tiles = t
  end
  local c = {}
  for ty = 0, nh - 1 do
    for tx = 0, nw - 1 do
      c[ty * nw + tx + 1] = (tx < ow and ty < self.map.height) and (self.map.collision[ty * ow + tx + 1] or 0) or 0
    end
  end
  self.map.collision = c
  local keep = {}
  for _, o in ipairs(self.map.objects) do
    if o.x < nw * self.size and o.y < nh * self.size then keep[#keep + 1] = o end
  end
  self.map.objects = keep
  self.map.width, self.map.height = nw, nh
  self.version = (self.version or 0) + 1
  self.dirty = true
end

-- zoom steps: from a quarter size (see a whole big map) up to six times bigger
local ZOOMS = { 0.25, 0.5, 1, 2, 3, 4, 6 }

function Map:zoom_by(dir, cx, cy)
  -- cx, cy: the point on screen that should stay still while zooming (the mouse, or the view's middle)
  local i = 1
  for k, z in ipairs(ZOOMS) do if z <= self.zoom + 0.001 then i = k end end
  local nz = ZOOMS[math.max(1, math.min(#ZOOMS, i + dir))]
  local v = self.view
  local wx, wy = self.camx + (cx - v.x) / self.zoom, self.camy + (cy - v.y) / self.zoom
  self.zoom = nz
  self.camx, self.camy = wx - (cx - v.x) / self.zoom, wy - (cy - v.y) / self.zoom
end

-- pick the biggest zoom that shows the whole map, and centre it
function Map:fit()
  local v = self.view
  local mw, mh = self.map.width * self.size, self.map.height * self.size
  self.zoom = ZOOMS[1]
  for _, z in ipairs(ZOOMS) do if mw * z <= v.w - 40 and mh * z <= v.h - 40 then self.zoom = z end end
  self.camx = (mw - v.w / self.zoom) / 2
  self.camy = (mh - v.h / self.zoom) / 2
end

-- keep the map from getting lost off-screen: at least a bit of it always stays in view
function Map:clamp_camera()
  local v = self.view
  local mw, mh = self.map.width * self.size, self.map.height * self.size
  local vw, vh = v.w / self.zoom, v.h / self.zoom
  local margin = 120 / self.zoom
  self.camx = math.max(-vw + margin, math.min(mw - margin, self.camx))
  self.camy = math.max(-vh + margin, math.min(mh - margin, self.camy))
end

-- a tiny picture of the whole map: one pixel per tile, coloured like the tile's sprite
function Map:minimap_image()
  self.mini_t = (self.mini_t or 0) - 1
  if self.mini and self.mini_t > 0 and self.mini_w == self.map.width and self.mini_h == self.map.height then
    return self.mini
  end
  self.mini_t = 30
  if not self.tile_colours then
    self.tile_colours = {}
    local d = self.sheet_data
    for n = 0, (self.cols * self.cols) - 1 do
      local ox, oy = (n % self.cols) * self.size, math.floor(n / self.cols) * self.size
      local r, g, b, k = 0, 0, 0, 0
      for yy = oy, oy + self.size - 1, 2 do
        for xx = ox, ox + self.size - 1, 2 do
          local pr, pg, pb, pa = d:getPixel(xx, yy)
          if pa > 0.5 then r, g, b, k = r + pr, g + pg, b + pb, k + 1 end
        end
      end
      self.tile_colours[n] = k > 0 and { r / k, g / k, b / k } or false
    end
  end
  local W, H = self.map.width, self.map.height
  local img = love.image.newImageData(W, H)
  local bg = theme.c.bg
  for ty = 0, H - 1 do
    for tx = 0, W - 1 do
      local c
      for li = #self.map.layers, 1, -1 do
        if not self.hidden[li] then
          local n = self.map.layers[li].tiles[ty * W + tx + 1]
          if n and n ~= 0 and self.tile_colours[n] then c = self.tile_colours[n]; break end
        end
      end
      if c then img:setPixel(tx, ty, c[1], c[2], c[3], 1) else img:setPixel(tx, ty, bg[1], bg[2], bg[3], 1) end
    end
  end
  if self.mini and self.mini_w == W and self.mini_h == H then self.mini:replacePixels(img)
  else
    self.mini = love.graphics.newImage(img)
    self.mini:setFilter("nearest", "nearest")
  end
  self.mini_w, self.mini_h = W, H
  return self.mini
end

-- where the minimap and scroll bars sit inside the view
function Map:overlay_layout(x, y, vw, h)
  local W, H = self.map.width, self.map.height
  local ms = math.min(200 / W, 120 / H)
  local mw, mh = math.floor(W * ms), math.floor(H * ms)
  return {
    mini = { x = x + vw - mw - 22, y = y + h - mh - 22, w = mw, h = mh, s = ms },
    vbar = { x = x + vw - 12, y = y + 4, w = 10, h = h - 20 },
    hbar = { x = x + 4, y = y + h - 12, w = vw - 20, h = 10 },
    zoom = { x = x + 10, y = y + 10, w = 196, h = 30 },
  }
end

-- terrain auto-tiling: tile = base + (N=1, E=2, S=4, W=8 for each matching neighbour)
function Map:terrain_of(n)
  for i, t in ipairs(self.map.terrains) do
    if n and n >= t.base and n < t.base + 16 then return i end
  end
end

function Map:retile(tx, ty)
  local n = self:get(tx, ty)
  local ti = self:terrain_of(n)
  if not ti then return end
  local base = self.map.terrains[ti].base
  local mask = 0
  if self:terrain_of(self:get(tx, ty - 1)) == ti then mask = mask + 1 end
  if self:terrain_of(self:get(tx + 1, ty)) == ti then mask = mask + 2 end
  if self:terrain_of(self:get(tx, ty + 1)) == ti then mask = mask + 4 end
  if self:terrain_of(self:get(tx - 1, ty)) == ti then mask = mask + 8 end
  self:set(tx, ty, base + mask)
end

function Map:paint_terrain(tx, ty, erase)
  if not self.terrain or not self:get(tx, ty) then return end
  self:set(tx, ty, erase and 0 or self.map.terrains[self.terrain].base)
  for _, d in ipairs({ { 0, 0 }, { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
    self:retile(tx + d[1], ty + d[2])
  end
end

function Map:object_at(wx, wy)
  for i = #self.map.objects, 1, -1 do
    local o = self.map.objects[i]
    if math.abs(o.x + self.size / 2 - wx) < self.size / 2 and math.abs(o.y + self.size / 2 - wy) < self.size / 2 then
      return i
    end
  end
end

-- paint the stamp with its top-left at tx, ty
function Map:paint(tx, ty)
  if self:coll_mode() then self:set(tx, ty, self.coll_kind); return end
  for dy = 0, self.stamp.h - 1 do
    for dx = 0, self.stamp.w - 1 do
      self:set(tx + dx, ty + dy, (self.stamp.y + dy) * self.cols + self.stamp.x + dx)
    end
  end
end

function Map:flood(tx, ty, v)
  local target = self:get(tx, ty)
  if target == nil or target == v then return end
  local stack, count = { { tx, ty } }, 0
  while #stack > 0 and count < 200000 do
    local p = table.remove(stack)
    if self:get(p[1], p[2]) == target then
      self:set(p[1], p[2], v)
      count = count + 1
      stack[#stack + 1] = { p[1] + 1, p[2] }; stack[#stack + 1] = { p[1] - 1, p[2] }
      stack[#stack + 1] = { p[1], p[2] + 1 }; stack[#stack + 1] = { p[1], p[2] - 1 }
    end
  end
end

function Map:keypressed(key)
  local ctrl = ui.ctrl()
  if ctrl then
    if key == "z" then self:restore(self.undo, self.redo)
    elseif key == "y" then self:restore(self.redo, self.undo) end
    return
  end
  for _, t in ipairs(TOOLS) do if key == t.key then self.tool = t.id end end
  if key == "#" or key == "tab" then self.grid = not self.grid end
end

function Map:update(dt)
  local speed = 600 * dt / self.zoom
  if love.keyboard.isDown("left") then self.camx = self.camx - speed end
  if love.keyboard.isDown("right") then self.camx = self.camx + speed end
  if love.keyboard.isDown("up") then self.camy = self.camy - speed end
  if love.keyboard.isDown("down") then self.camy = self.camy + speed end
end

-- zoom buttons, scroll bars and the minimap, drawn over the map view
function Map:draw_overlays(L, x, y, vw, h)
  local f = theme.font("sans", 12)
  local mw, mh = self.map.width * self.size, self.map.height * self.size
  local view_w, view_h = vw / self.zoom, h / self.zoom

  -- zoom buttons
  local z = L.zoom
  ui.rect(theme.a("panel", 0.92), z.x, z.y, z.w, z.h, 8)
  if ui.button("-", z.x + 4, z.y + 3, 26, 24, { font = f, tip = "Zoom out (Ctrl+wheel)" }) then self:zoom_by(-1, x + vw / 2, y + h / 2) end
  local pct = self.zoom < 1 and (math.floor(self.zoom * 100) .. "%") or (self.zoom .. "x")
  ui.text(pct, z.x + 30, z.y + 8, "text", f, "center", 44)
  if ui.button("+", z.x + 74, z.y + 3, 26, 24, { font = f, tip = "Zoom in (Ctrl+wheel)" }) then self:zoom_by(1, x + vw / 2, y + h / 2) end
  if ui.button("Fit map", z.x + 106, z.y + 3, 84, 24, { font = f, tip = "Zoom out until the whole map fits" }) then self:fit() end

  -- scroll bars: the thumb shows which part of the map you're looking at; drag it to move
  local function bar(r, horizontal)
    ui.rect(theme.a("panel", 0.7), r.x, r.y, r.w, r.h, 4)
    local total = horizontal and mw or mh
    local shown = horizontal and view_w or view_h
    local pos = horizontal and self.camx or self.camy
    local len = r[horizontal and "w" or "h"]
    local tl = math.max(24, math.min(len, len * shown / math.max(1, total)))
    local t0 = (horizontal and r.x or r.y) + (len - tl) * math.max(0, math.min(1, pos / math.max(1, total - shown)))
    local key = horizontal and "hdrag" or "vdrag"
    local hover = ui.inside(r.x, r.y, r.w, r.h)
    if hover and ui.pressed and not ui.consumed then
      ui.consumed = true
      self[key] = { m = horizontal and ui.mx or ui.my, pos = pos }
      -- clicking the track (not the thumb) jumps there
      local m = horizontal and ui.mx or ui.my
      if m < t0 or m > t0 + tl then
        local frac = (m - (horizontal and r.x or r.y) - tl / 2) / math.max(1, len - tl)
        local np = frac * (total - shown)
        if horizontal then self.camx = np else self.camy = np end
        self[key].pos = np
      end
    end
    if self[key] then
      if not ui.down then self[key] = nil
      else
        local d = (horizontal and ui.mx or ui.my) - self[key].m
        local np = self[key].pos + d * (total - shown) / math.max(1, len - tl)
        if horizontal then self.camx = np else self.camy = np end
      end
    end
    local active = hover or self[key]
    if horizontal then ui.rect(active and "dim" or "faint", t0, r.y + 2, tl, r.h - 4, 3)
    else ui.rect(active and "dim" or "faint", r.x + 2, t0, r.w - 4, tl, 3) end
  end
  bar(L.vbar, false)
  bar(L.hbar, true)

  -- minimap: click or drag on it to jump
  local m = L.mini
  ui.rect(theme.a("panel", 0.92), m.x - 4, m.y - 4, m.w + 8, m.h + 8, 6)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self:minimap_image(), m.x, m.y, 0, m.w / self.map.width, m.h / self.map.height)
  local k = m.s / self.size
  -- the "you are here" box, kept inside the minimap
  local bx0 = math.max(m.x, m.x + self.camx * k)
  local by0 = math.max(m.y, m.y + self.camy * k)
  local bx1 = math.min(m.x + m.w, m.x + (self.camx + view_w) * k)
  local by1 = math.min(m.y + m.h, m.y + (self.camy + view_h) * k)
  if bx1 > bx0 and by1 > by0 then ui.border("text", bx0, by0, bx1 - bx0, by1 - by0) end
  ui.tip("The whole map. Click or drag to jump around.", m.x, m.y, m.w, m.h)
  local function jump()
    self.camx = (ui.mx - m.x) / k - view_w / 2
    self.camy = (ui.my - m.y) / k - view_h / 2
  end
  if ui.inside(m.x, m.y, m.w, m.h) and ui.pressed and not ui.consumed then
    ui.consumed = true
    self.mdrag = true
    jump()                       -- a quick click jumps too (not only a drag)
  elseif self.mdrag then
    if ui.down then jump() else self.mdrag = nil end
  end
end

-- the scenes list: click one to edit it; + makes a new one; the picked one can be renamed or deleted
function Map:draw_scenes(x, y, w, list)
  local font, f12 = theme.font("sans", 13), theme.font("sans", 12)
  for _, name in ipairs(list) do
    local on = name == self.scene
    if on or ui.inside(x, y, w, 28) then ui.rect(on and "panel2" or "hover", x, y, w, 28, 6) end
    if on then ui.rect("accent", x, y + 5, 3, 18, 2) end
    ui.text(theme.fit(name, font, w - 90), x + 10, y + 6, on and "text" or "dim", font)
    if name == "main" then ui.text("map.json", x, y + 7, "faint", f12, "right", w - 8) end
    if ui.clicked(x, y, w, 28) then self:switch_scene(name) end
    y = y + 30
  end
  self.scene_box = self.scene_box or { text = "" }
  if self.scene_ask then
    ui.textbox(self.scene_box, x, y, w - 70, 28, self.scene_ask == "new" and "name, e.g. cave" or "new name")
    if ui.button("OK", x + w - 64, y, 64, 28, { font = f12 }) or self.scene_box.committed then
      self.scene_box.committed = false
      local ok, why
      if self.scene_ask == "new" then ok, why = self:new_scene(self.scene_box.text)
      else ok, why = self:rename_scene(self.scene, self.scene_box.text) end
      if ok then self.scene_note = nil else self.scene_note = why end
      if ok then self.scene_ask = nil end
    elseif ui.focus ~= self.scene_box and not ui.inside(x, y, w, 28) and ui.pressed then
      self.scene_ask = nil
    end
    y = y + 34
  else
    local fl = ui.flow(x, y, w, 28, 6)
    local nw = font:getWidth("New scene") + 48
    local bx, by = fl:place(nw)
    if ui.icon_button("plus", bx, by, nw, 28, { label = "New scene", style = "normal",
        tip = "Another map in this game: a cave, a house, level 2..." }) then
      self.scene_ask, self.scene_box.text, self.scene_note = "new", "", nil
      ui.focus = self.scene_box
    end
    if self.scene ~= "main" then
      bx, by = fl:place(74)
      if ui.button("Rename", bx, by, 74, 28, { font = f12, tip = "Doors that go here are updated too" }) then
        self.scene_ask, self.scene_box.text, self.scene_note = "rename", self.scene, nil
        ui.focus = self.scene_box
      end
      bx, by = fl:place(28)
      if self.scene_confirm == self.scene then
        fl:newline()
        bx, by = fl:place(w)
        if ui.button("Delete \"" .. self.scene .. "\" for good?", bx, by, w, 28, { font = f12, style = "accent" }) then
          self:delete_scene(self.scene)
          self.scene_confirm = nil
        end
      elseif ui.icon_button("trash", bx, by, 28, 28, { style = "normal", tip = "Delete this scene" }) then
        self.scene_confirm = self.scene
      end
    end
    y = fl:bottom() + 6
  end
  if self.scene_note then
    ui.text(self.scene_note, x, y, "bad", f12, "left", w)
    y = y + 20
  end
  return y
end

-- how each collision kind looks on the map
Map.COLL = {
  { name = "Solid", tip = "Walls and floors: nothing goes through", colour = "bad" },
  { name = "Platform", tip = "One-way: stand on top, jump up through from below", colour = "accent" },
  { name = "Ladder", tip = "Climbable (touching(p, \"ladder\") is true here)", colour = "good" },
  { name = "Hazard", tip = "Spikes, lava, water... (touching(p, \"hazard\") is true here)", colour = "fn" },
}
function Map:draw_coll_cell(k, x, y, ts, alpha)
  local info = Map.COLL[k]
  if not info then return end
  local col = info.colour
  if k == 1 then
    ui.rect(theme.a(col, 0.35 * alpha), x, y, ts, ts)
    ui.border(theme.a(col, 0.8 * alpha), x, y, ts, ts)
  elseif k == 2 then
    ui.rect(theme.a(col, 0.18 * alpha), x, y, ts, ts)
    ui.rect(theme.a(col, 0.95 * alpha), x, y, ts, math.max(2, ts / 6))
  elseif k == 3 then
    theme.set(theme.a(col, 0.85 * alpha))
    love.graphics.rectangle("fill", x + ts * 0.2, y, math.max(1, ts / 10), ts)
    love.graphics.rectangle("fill", x + ts * 0.7, y, math.max(1, ts / 10), ts)
    for r = 1, 3 do love.graphics.rectangle("fill", x + ts * 0.2, y + ts * r / 4, ts * 0.55, math.max(1, ts / 12)) end
  else
    ui.rect(theme.a(col, 0.35 * alpha), x, y, ts, ts)
    theme.set(theme.a(col, 0.9 * alpha))
    love.graphics.setLineWidth(math.max(1, ts / 10))
    love.graphics.line(x + ts * 0.2, y + ts * 0.8, x + ts * 0.5, y + ts * 0.25, x + ts * 0.8, y + ts * 0.8)
  end
end

-- walls from sprite flag 0 (how games found walls before collision painting), painted as Solid
function Map:collision_from_flags()
  local flags = require("runtime.assets").load_sprite_info(self.project.dir)
  self:push_undo()
  local n = 0
  for i = 1, self.map.width * self.map.height do
    for _, l in ipairs(self.map.layers) do
      local t = l.tiles[i]
      if t and t > 0 and flags[t] and flags[t] % 2 == 1 then
        if self.map.collision[i] ~= 1 then n = n + 1 end
        self.map.collision[i] = 1
      end
    end
  end
  self.map.collision_painted = nil
  self.dirty = true
  return n
end

function Map:draw(x, y, w, h)
  ui.rect("deep", x, y, w, h)
  -- the side panel (the shared tidy one): fold it away, drag its edge, sections fold open and closed
  self.panel = self.panel or Panel.new("map", 340, 260)
  local panel_w = self.panel:width(w)
  local vw = w - panel_w
  self.view = { x = x, y = y, w = vw, h = h }
  if not self.fitted then self.fitted = true; self:fit() end

  -- the minimap, scroll bars and zoom buttons sit on top of the map, so they get the mouse first
  local L = self:overlay_layout(x, y, vw, h)
  local function on(r) return ui.inside(r.x, r.y, r.w, r.h) end
  local over_view = ui.inside(x, y, vw, h) and not (on(L.mini) or on(L.vbar) or on(L.hbar) or on(L.zoom))

  -- wheel scrolls (Shift+wheel sideways), Ctrl+wheel zooms; a trackpad's two-finger swipe moves both ways
  if ui.inside(x, y, vw, h) and ui.wheel_x ~= 0 then self.camx = self.camx + ui.wheel_x * 80 / self.zoom end
  if ui.inside(x, y, vw, h) and ui.wheel ~= 0 then
    if ui.ctrl() then self:zoom_by(ui.wheel > 0 and 1 or -1, ui.mx, ui.my)
    elseif ui.shift() then self.camx = self.camx - ui.wheel * 80 / self.zoom
    else self.camy = self.camy - ui.wheel * 80 / self.zoom end
  end
  self:clamp_camera()
  local ts = self.size * self.zoom
  local panning = love.mouse.isDown(3) or (love.keyboard.isDown("space") and ui.down)
  if panning and (over_view or self.pan) then
    if self.pan then
      self.camx = self.camx - (ui.mx - self.pan[1]) / self.zoom
      self.camy = self.camy - (ui.my - self.pan[2]) / self.zoom
    end
    self.pan = { ui.mx, ui.my }
  else
    self.pan = nil
  end

  -- map view
  ui.scissor(x, y, vw, h)
  local ox, oy = x - self.camx * self.zoom, y - self.camy * self.zoom
  local mw, mh = self.map.width * ts, self.map.height * ts
  ui.rect("bg", ox, oy, mw, mh)
  local tx0 = math.max(0, math.floor(self.camx / self.size))
  local ty0 = math.max(0, math.floor(self.camy / self.size))
  local tx1 = math.min(self.map.width - 1, tx0 + math.ceil(vw / ts) + 1)
  local ty1 = math.min(self.map.height - 1, ty0 + math.ceil(h / ts) + 1)
  -- tiles that start a "plays on the map" animation move here too
  local moving = {}
  local frame = math.floor(love.timer.getTime() * 60)
  for _, a in pairs(self.anims or {}) do
    if a.map then moving[a.start] = a.start + (math.floor(frame / a.speed) % a.frames) * (a.step or 1) end
  end
  for li, layer in ipairs(self.map.layers) do
    if not self.hidden[li] then
      -- other layers are dimmed a little so you can see which one you're painting
      local a = (li == self.layer) and 1 or 0.55
      love.graphics.setColor(1, 1, 1, a)
      local tiles = layer.tiles
      for ty = ty0, ty1 do
        for tx = tx0, tx1 do
          local n = tiles[ty * self.map.width + tx + 1]
          if n and n ~= 0 then
            love.graphics.draw(self.sheet, self:quad(moving[n] or n), ox + tx * ts, oy + ty * ts, 0, self.zoom, self.zoom)
          end
        end
      end
    end
  end
  -- objects: little pins with their type written on them
  local ofont = theme.font("bold", 11)
  -- (a row of the same thing, like coins, gets one name at its start, so the names don't pile up)
  local at = {}
  for _, o in ipairs(self.map.objects) do at[o.x .. "," .. o.y] = o.type end
  for _, o in ipairs(self.map.objects) do
    local px, py = ox + o.x * self.zoom, oy + o.y * self.zoom
    local sz = self.size * self.zoom
    ui.rect(theme.a("fn", 0.25), px, py, sz, sz, 4)
    ui.border("fn", px, py, sz, sz, 4)
    local label = o.to and (o.type .. " → " .. o.to) or o.type
    if (o.to or at[(o.x - self.size) .. "," .. o.y] ~= o.type) and ofont:getWidth(label) < sz * 8 then
      ui.text(label, px + 2, py - 14, o.to and "accent" or "fn", ofont)
    end
  end
  -- collision (while painting it)
  if self:coll_mode() then
    local c = self.map.collision
    for ty = ty0, ty1 do
      for tx = tx0, tx1 do
        local k = c[ty * self.map.width + tx + 1]
        if k and k > 0 then self:draw_coll_cell(k, ox + tx * ts, oy + ty * ts, ts, 1) end
      end
    end
  end
  if self.grid then
    theme.set(theme.a("text", 0.05))
    for tx = tx0, tx1 + 1 do love.graphics.rectangle("fill", ox + tx * ts, y, 1, h) end
    for ty = ty0, ty1 + 1 do love.graphics.rectangle("fill", x, oy + ty * ts, vw, 1) end
  end
  -- one screen, dashed
  theme.set(theme.a("accent", 0.7))
  local sw, sh = self.screen_w * self.zoom, self.screen_h * self.zoom
  for i = 0, sw, 12 do
    love.graphics.rectangle("fill", ox + i, oy, 6, 2)
    love.graphics.rectangle("fill", ox + i, oy + sh - 2, 6, 2)
  end
  for i = 0, sh, 12 do
    love.graphics.rectangle("fill", ox, oy + i, 2, 6)
    love.graphics.rectangle("fill", ox + sw - 2, oy + i, 2, 6)
  end
  ui.border("line", ox - 1, oy - 1, mw + 2, mh + 2)

  -- painting
  local mtx = math.floor((ui.mx - ox) / ts)
  local mty = math.floor((ui.my - oy) / ts)
  if over_view and not panning then
    if ui.clicked(x, y, vw, h) then
      self:push_undo()
      self.stroke = { x0 = mtx, y0 = mty }
      if self.tool == "fill" then self:flood(mtx, mty, self:paint_value()) end
      if self.tool == "object" and self:get(mtx, mty) then
        local kind = self.object_kind.text ~= "" and self.object_kind.text or "thing"
        table.insert(self.map.objects, { x = mtx * self.size, y = mty * self.size, type = kind, to = self.object_to })
        self.dirty = true
      end
    end
    if love.mouse.isDown(2) then
      if self.tool == "object" then
        local wx, wy = (ui.mx - ox) / self.zoom, (ui.my - oy) / self.zoom
        local i = self:object_at(wx, wy)
        if i then self:push_undo(); table.remove(self.map.objects, i); self.dirty = true end
      elseif self.tool == "terrain" then
        if not self.rerase then self:push_undo(); self.rerase = true end
        self:paint_terrain(mtx, mty, true)
      elseif self:coll_mode() then
        local n = self:get(mtx, mty)
        if n and n > 0 then self.coll_kind = n end
      else
        local n = self:get(mtx, mty)
        if n then self.stamp = { x = n % self.cols, y = math.floor(n / self.cols), w = 1, h = 1 } end
      end
    else
      self.rerase = nil
    end
  end
  if self.stroke then
    if ui.down and not panning then
      if self.tool == "brush" then self:paint(mtx, mty)
      elseif self.tool == "eraser" then
        local es = self.erase_size or 1                -- (a bigger eraser clears a square of tiles)
        for dy = 0, es - 1 do for dx = 0, es - 1 do self:set(mtx + dx, mty + dy, 0) end end
      elseif self.tool == "terrain" then self:paint_terrain(mtx, mty) end
    elseif not ui.down then
      if self.tool == "rect" then
        local x0, x1 = math.min(self.stroke.x0, mtx), math.max(self.stroke.x0, mtx)
        local y0, y1 = math.min(self.stroke.y0, mty), math.max(self.stroke.y0, mty)
        for ty = y0, y1 do
          for tx = x0, x1 do
            if self:coll_mode() then
              self:set(tx, ty, self.coll_kind)
            else
              local sx = self.stamp.x + (tx - x0) % self.stamp.w
              local sy = self.stamp.y + (ty - y0) % self.stamp.h
              self:set(tx, ty, sy * self.cols + sx)
            end
          end
        end
      end
      self.stroke = nil
    end
  end
  -- cursor preview
  if over_view then
    local pw, ph = self.stamp.w, self.stamp.h
    if (self.tool ~= "brush" and self.tool ~= "rect") or self:coll_mode() then pw, ph = 1, 1 end
    if self.tool == "eraser" then pw, ph = self.erase_size or 1, self.erase_size or 1 end
    if self.stroke and self.tool == "rect" then
      local x0, y0 = math.min(self.stroke.x0, mtx), math.min(self.stroke.y0, mty)
      ui.rect(theme.a("accent", 0.25), ox + x0 * ts, oy + y0 * ts,
              (math.abs(mtx - self.stroke.x0) + 1) * ts, (math.abs(mty - self.stroke.y0) + 1) * ts)
    elseif self.tool == "brush" and self:coll_mode() then
      self:draw_coll_cell(self.coll_kind, ox + mtx * ts, oy + mty * ts, ts, 0.8)
    elseif self.tool == "brush" then
      love.graphics.setColor(1, 1, 1, 0.55)
      for dy = 0, ph - 1 do
        for dx = 0, pw - 1 do
          local n = (self.stamp.y + dy) * self.cols + self.stamp.x + dx
          love.graphics.draw(self.sheet, self:quad(n), ox + (mtx + dx) * ts, oy + (mty + dy) * ts, 0, self.zoom, self.zoom)
        end
      end
    end
    ui.border("accent", ox + mtx * ts, oy + mty * ts, pw * ts, ph * ts)
  end
  self:draw_overlays(L, x, y, vw, h)
  ui.scissor()

  -- side panel: tools, tiles, and the map's size
  self.panel:draw(x + vw, y, panel_w, h, function(bx, py, pw)
    return self:draw_panel(bx, py, pw, over_view and mtx, mty)
  end)
end

function Map:draw_panel(bx, y, pw, mtx, mty)
  local font = theme.font("sans", 13)
  local f12 = theme.font("sans", 12)
  local panel = self.panel
  local open
  local list = self:scenes()
  open, y = panel:section("scenes", "Scenes", bx, y, panel.first_row_w, { right = #list > 1 and tostring(#list) or nil })
  if open then y = self:draw_scenes(bx, y, pw, list) + 10 end
  open, y = panel:section("tools", "Tools", bx, y, pw)
  if open then
    local bw = math.floor((pw - 2 * 6) / 3)
    for i, t in ipairs(TOOLS) do
      local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
      if ui.button(t.label .. " " .. t.key:upper(), bx + col * (bw + 6), y + row * 34, bw, 30,
          { style = self.tool == t.id and "accent" or "normal", font = font, tip = t.tip }) then
        self.tool = t.id
        -- (terrain and objects are about tiles, so they leave collision painting)
        if (t.id == "terrain" or t.id == "object") and self:coll_mode() then self.layer = 1 end
      end
    end
    y = y + 2 * 34 + 4
    -- what the tool needs (it wraps onto more rows when the panel is narrow)
    local fl = ui.flow(bx, y, pw, 28, 6)
    if self.tool == "object" then
      fl:text("object type", font, "dim")
      local tbx, tby = fl:place(150)
      ui.textbox(self.object_kind, tbx, tby, 150, 28, "player")
      fl:text(#self.map.objects .. " objects", f12, "faint")
      -- a door: an object that goes to another scene
      fl:newline()
      fl:text("goes to", font, "dim")
      local to_label = self.object_to or "nowhere"
      local gw = math.max(110, font:getWidth(to_label) + 30)
      tbx, tby = fl:place(gw)
      if ui.button(to_label, tbx, tby, gw, 28, { font = font, style = self.object_to and "accent" or "normal",
          tip = "Click to pick a scene: the object becomes a door. In code, use_door(p) takes p through it." }) then
        -- (cycle through the other scenes, then back to nowhere)
        local others = {}
        for _, n in ipairs(list) do if n ~= self.scene then others[#others + 1] = n end end
        local nxt
        if not self.object_to then nxt = others[1]
        else for i, n in ipairs(others) do if n == self.object_to then nxt = others[i + 1] end end end
        self.object_to = nxt
        if nxt and (self.object_kind.text == "" or self.object_kind.text == "player") then self.object_kind.text = "door" end
      end
    elseif self.tool == "terrain" then
      fl:text(self.terrain and ("terrain from tile " .. self.map.terrains[self.terrain].base) or "no terrain yet", font, "dim")
      local tbx, tby = fl:place(210)
      if ui.button("Make terrain from picked tile", tbx, tby, 210, 28, { font = font }) then
        local base = self.stamp.y * self.cols + self.stamp.x
        local found
        for i, t in ipairs(self.map.terrains) do if t.base == base then found = i end end
        if not found then
          table.insert(self.map.terrains, { name = "terrain" .. (#self.map.terrains + 1), base = base })
          found = #self.map.terrains
        end
        self.terrain = found
        self.dirty = true
      end
    else
      if self.tool == "eraser" then
        fl:text("eraser size", font, "dim")
        local es = self.erase_size or 1
        local ex, ey = fl:place(28)
        if ui.button("−", ex, ey, 28, 28, { font = font, tip = "Smaller eraser" }) then self.erase_size = math.max(1, es - 1) end
        local nx, ny = fl:place(28)
        ui.text(tostring(es), nx, ny + 6, "text", font, "center", 28)
        local px2, py2 = fl:place(28)
        if ui.button("+", px2, py2, 28, 28, { font = font, tip = "Bigger eraser (up to 6 × 6 tiles)" }) then
          self.erase_size = math.min(6, es + 1)
        end
        fl:newline()
      end
      fl:text("layers", font, "dim")
      for li, layer in ipairs(self.map.layers) do
        local label = layer.name .. (self.hidden[li] and " (off)" or "")
        local lw = font:getWidth(label) + 24
        local lbx, lby = fl:place(lw)
        if ui.button(label, lbx, lby, lw, 28, { style = li == self.layer and "accent" or "normal", font = font,
            tip = "Click the active layer again to hide or show it" }) then
          if li == self.layer then self.hidden[li] = not self.hidden[li] else self.layer = li end
        end
      end
      if #self.map.layers < 6 then
        local lbx, lby = fl:place(28)
        if ui.icon_button("plus", lbx, lby, 28, 28, { style = "normal", tip = "Add a layer" }) then
          local tiles = {}
          for i = 1, self.map.width * self.map.height do tiles[i] = 0 end
          table.insert(self.map.layers, { name = "layer" .. (#self.map.layers + 1), tiles = tiles })
          self.layer = #self.map.layers
          self.dirty = true
        end
      end
      fl:skip(6)
      local cbx, cby = fl:place(96)
      if ui.button("Collision", cbx, cby, 96, 28, { style = self:coll_mode() and "accent" or "normal", font = font,
          tip = "Paint where things are solid, one-way platforms, ladders and hazards (separate from the art)" }) then
        if self:coll_mode() then self.layer = 1 else self.layer = "coll" end
      end
    end
    if self:coll_mode() then
      -- the kind of collision to paint
      fl:newline()
      for k, info in ipairs(Map.COLL) do
        local kw = font:getWidth(info.name) + 34
        local kx, ky = fl:place(kw)
        if ui.button("", kx, ky, kw, 28, { style = self.coll_kind == k and "accent" or "normal", tip = info.tip }) then
          self.coll_kind = k
        end
        self:draw_coll_cell(k, kx + 6, ky + 6, 16, 1)
        ui.audit_skip = true          -- (the button's own label, next to its little picture)
        ui.text(info.name, kx + 28, ky + 6, self.coll_kind == k and "on_accent" or "text", font)
        ui.audit_skip = false
      end
      fl:newline()
      local fbx, fby = fl:place(math.min(pw, 220))
      if ui.button("Walls from flag 0", fbx, fby, math.min(pw, 220), 28, { font = f12,
          tip = "Paints Solid wherever a tile has sprite flag 0 on (how walls worked before collision painting)" }) then
        local n = self:collision_from_flags()
        self.coll_note = n .. " cells made solid"
      end
      if self.coll_note then fl:text(self.coll_note, f12, "good") end
    end
    y = fl:bottom() + 12
  end

  local n = self.stamp.y * self.cols + self.stamp.x
  open, y = panel:section("tiles", "Tiles", bx, y, pw, { right = ("tile %d%s"):format(n,
    (self.stamp.w > 1 or self.stamp.h > 1) and (" · %dx%d"):format(self.stamp.w, self.stamp.h) or "") })
  if open then
    local scale = math.min(pw / self.sheet:getWidth(), 2)
    if scale >= 1 then scale = math.floor(scale) end
    local sx, sy = bx, y
    local sheet_w, sheet_h = self.sheet:getWidth() * scale, self.sheet:getHeight() * scale
    ui.rect("bg", sx, sy, sheet_w, sheet_h)
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(self.sheet, sx, sy, 0, scale, scale)
    local cell = self.size * scale
    ui.tip("Click a tile to paint with it, or drag over several to paint a bigger stamp. Right-click on the map picks one.",
           sx, sy, sheet_w, sheet_h)
    if ui.clicked(sx, sy, sheet_w, sheet_h) then
      self.pick = { math.floor((ui.mx - sx) / cell), math.floor((ui.my - sy) / cell) }
      if self.tool == "eraser" then self.tool = "brush" end
      -- a big sprite (2x2, 4x4...) is picked whole
      local _, _, sizes = require("runtime.assets").load_sprite_info(self.project.dir)
      for top, b in pairs(sizes) do
        local tx, ty = top % self.cols, math.floor(top / self.cols)
        if self.pick[1] >= tx and self.pick[1] < tx + b[1] and self.pick[2] >= ty and self.pick[2] < ty + b[2] then
          self.stamp = { x = tx, y = ty, w = b[1], h = b[2] }
          self.pick = nil
          break
        end
      end
    end
    if self.pick then
      local cx = math.max(0, math.min(self.cols - 1, math.floor((ui.mx - sx) / cell)))
      local cy = math.max(0, math.min(self.cols - 1, math.floor((ui.my - sy) / cell)))
      local x0, x1 = math.min(self.pick[1], cx), math.max(self.pick[1], cx)
      local y0, y1 = math.min(self.pick[2], cy), math.max(self.pick[2], cy)
      self.stamp = { x = x0, y = y0, w = x1 - x0 + 1, h = y1 - y0 + 1 }
      if not ui.down then self.pick = nil end
    end
    ui.border("accent", sx + self.stamp.x * cell - 1, sy + self.stamp.y * cell - 1,
              self.stamp.w * cell + 2, self.stamp.h * cell + 2)
    y = y + sheet_h + 8
    if mtx then ui.text(("map x %d  y %d"):format(mtx, mty), bx, y, "dim", f12) end
    y = y + 22
  end

  -- the map's size (not needed often, so it starts folded)
  open, y = panel:section("size", "Map size", bx, y, pw, { closed = true,
    right = ("%d x %d"):format(self.map.width, self.map.height) })
  if open then
    local fl = ui.flow(bx, y, pw, 26, 10)
    local function size_stepper(label, value, set)
      local sx, sy = fl:place(106, 26)
      if ui.button("-", sx, sy, 22, 24, { font = f12, tip = "16 tiles smaller" }) then set(value - 16) end
      ui.text(value .. " " .. label, sx + 22, sy + 5, "text", f12, "center", 62)
      if ui.button("+", sx + 84, sy, 22, 24, { font = f12, tip = "16 tiles bigger" }) then set(value + 16) end
    end
    size_stepper("wide", self.map.width, function(v) self:resize(v, self.map.height) end)
    size_stepper("high", self.map.height, function(v) self:resize(self.map.width, v) end)
    y = fl:bottom() + 10
  end
  -- the mouse and key help lives in a tooltip, so it never crowds the panel
  local help = "Right-click: pick a tile\nWheel or two fingers: scroll (Shift+wheel: sideways)\nCtrl+wheel: zoom\nSpace+drag or middle-drag: move around\n" ..
               "Arrows: move around\nClick the active layer again to hide it\nTab: grid on/off\nCtrl+Z / Ctrl+Y: undo / redo"
  ui.text("ℹ mouse & keys", bx, y + 4, "faint", f12)
  ui.tip(help, bx, y, 120, 22)
  return y + 30
end

return Map
