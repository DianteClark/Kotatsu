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
local assets = require("runtime.assets")

local Map = {}
Map.__index = Map

local TOOLS = {
  { id = "brush", key = "b", label = "Brush" },
  { id = "eraser", key = "e", label = "Eraser" },
  { id = "fill", key = "g", label = "Fill" },
  { id = "rect", key = "r", label = "Rect" },
  { id = "terrain", key = "t", label = "Terrain" },
  { id = "object", key = "j", label = "Object" },
}

function Map.new(project)
  local self = setmetatable({ project = project }, Map)
  self.size = project.data.sprite_size or 16
  self.screen_w, self.screen_h = project.data.width or 480, project.data.height or 270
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

function Map:tiles() return self.map.layers[self.layer].tiles end
function Map:get(tx, ty)
  if tx < 0 or ty < 0 or tx >= self.map.width or ty >= self.map.height then return nil end
  return self:tiles()[ty * self.map.width + tx + 1]
end
function Map:set(tx, ty, v)
  if tx < 0 or ty < 0 or tx >= self.map.width or ty >= self.map.height then return end
  self:tiles()[ty * self.map.width + tx + 1] = v
  self.dirty = true
end

function Map:save()
  if not self.dirty then return false end
  assets.save_map(self.project.dir, self.map)
  self.dirty = false
  return true
end

local function copy(t)
  local c = {}
  for i = 1, #t do c[i] = t[i] end    -- (unpack can't handle big maps)
  return c
end

local function copy_objects(list)
  local c = {}
  for i, o in ipairs(list) do c[i] = { x = o.x, y = o.y, type = o.type } end
  return c
end

function Map:state()
  return { layer = self.layer, tiles = copy(self:tiles()), objects = copy_objects(self.map.objects) }
end

function Map:push_undo()
  self.undo[#self.undo + 1] = self:state()
  if #self.undo > 60 then table.remove(self.undo, 1) end
  self.redo = {}
end

function Map:restore(from, to)
  local s = table.remove(from)
  if not s then return end
  to[#to + 1] = self:state()
  if self.map.layers[s.layer] then self.map.layers[s.layer].tiles = s.tiles end
  self.map.objects = s.objects
  self.dirty = true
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

function Map:draw(x, y, w, h)
  ui.rect(theme.hex("16131a"), x, y, w, h)
  local font = theme.font("sans", 13)
  local panel_w = math.min(560, math.floor(w * 0.36))
  local vw = w - panel_w
  local ts = self.size * self.zoom

  -- pan and zoom
  local over_view = ui.inside(x, y, vw, h)
  if over_view and ui.wheel ~= 0 then
    local wx, wy = self.camx + (ui.mx - x) / self.zoom, self.camy + (ui.my - y) / self.zoom
    self.zoom = math.max(1, math.min(6, self.zoom + (ui.wheel > 0 and 1 or -1)))
    self.camx, self.camy = wx - (ui.mx - x) / self.zoom, wy - (ui.my - y) / self.zoom
    ts = self.size * self.zoom
  end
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
  love.graphics.setScissor(x, y, vw, h)
  local ox, oy = x - self.camx * self.zoom, y - self.camy * self.zoom
  local mw, mh = self.map.width * ts, self.map.height * ts
  ui.rect("bg", ox, oy, mw, mh)
  local tx0 = math.max(0, math.floor(self.camx / self.size))
  local ty0 = math.max(0, math.floor(self.camy / self.size))
  local tx1 = math.min(self.map.width - 1, tx0 + math.ceil(vw / ts) + 1)
  local ty1 = math.min(self.map.height - 1, ty0 + math.ceil(h / ts) + 1)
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
            love.graphics.draw(self.sheet, self:quad(n), ox + tx * ts, oy + ty * ts, 0, self.zoom, self.zoom)
          end
        end
      end
    end
  end
  -- objects: little pins with their type written on them
  local ofont = theme.font("bold", 11)
  for _, o in ipairs(self.map.objects) do
    local px, py = ox + o.x * self.zoom, oy + o.y * self.zoom
    local sz = self.size * self.zoom
    ui.rect(theme.hex("8ec9ff", 0.25), px, py, sz, sz, 4)
    ui.border(theme.hex("8ec9ff"), px, py, sz, sz, 4)
    ui.text(o.type, px + 2, py - 14, "fn", ofont)
  end
  if self.grid then
    theme.set(theme.hex("ffffff", 0.05))
    for tx = tx0, tx1 + 1 do love.graphics.rectangle("fill", ox + tx * ts, y, 1, h) end
    for ty = ty0, ty1 + 1 do love.graphics.rectangle("fill", x, oy + ty * ts, vw, 1) end
  end
  -- one screen, dashed
  theme.set(theme.hex("ff9e5e", 0.7))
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
      if self.tool == "fill" then self:flood(mtx, mty, self.stamp.y * self.cols + self.stamp.x) end
      if self.tool == "object" and self:get(mtx, mty) then
        local kind = self.object_kind.text ~= "" and self.object_kind.text or "thing"
        table.insert(self.map.objects, { x = mtx * self.size, y = mty * self.size, type = kind })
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
      elseif self.tool == "eraser" then self:set(mtx, mty, 0)
      elseif self.tool == "terrain" then self:paint_terrain(mtx, mty) end
    elseif not ui.down then
      if self.tool == "rect" then
        local x0, x1 = math.min(self.stroke.x0, mtx), math.max(self.stroke.x0, mtx)
        local y0, y1 = math.min(self.stroke.y0, mty), math.max(self.stroke.y0, mty)
        for ty = y0, y1 do
          for tx = x0, x1 do
            local sx = self.stamp.x + (tx - x0) % self.stamp.w
            local sy = self.stamp.y + (ty - y0) % self.stamp.h
            self:set(tx, ty, sy * self.cols + sx)
          end
        end
      end
      self.stroke = nil
    end
  end
  -- cursor preview
  if over_view then
    local pw, ph = self.stamp.w, self.stamp.h
    if self.tool ~= "brush" and self.tool ~= "rect" then pw, ph = 1, 1 end
    if self.stroke and self.tool == "rect" then
      local x0, y0 = math.min(self.stroke.x0, mtx), math.min(self.stroke.y0, mty)
      ui.rect(theme.hex("ff9e5e", 0.25), ox + x0 * ts, oy + y0 * ts,
              (math.abs(mtx - self.stroke.x0) + 1) * ts, (math.abs(mty - self.stroke.y0) + 1) * ts)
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
  love.graphics.setScissor()

  -- side panel: tools and the sheet
  local px = x + vw
  ui.rect("panel", px, y, panel_w, h)
  ui.rect("line", px, y, 1, h)
  local bx = px + 16
  local bw = math.floor((panel_w - 32 - 2 * 8) / 3)
  for i, t in ipairs(TOOLS) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    if ui.button(t.label .. " " .. t.key:upper(), bx + col * (bw + 8), y + 12 + row * 36, bw, 30,
        { style = self.tool == t.id and "accent" or "normal", font = theme.font("sans", 13) }) then
      self.tool = t.id
    end
  end
  local oy2 = y + 88
  -- tool options
  if self.tool == "object" then
    ui.text("object type", bx, oy2 + 6, "dim", font)
    ui.textbox(self.object_kind, bx + 86, oy2, 160, 28, "player")
    ui.text(#self.map.objects .. " objects", bx + 260, oy2 + 6, "faint", font)
  elseif self.tool == "terrain" then
    local name = self.terrain and ("terrain from tile " .. self.map.terrains[self.terrain].base) or "no terrain yet"
    ui.text(name, bx, oy2 + 6, "dim", font)
    if ui.button("Make terrain from picked tile", bx + 170, oy2, 210, 28, { font = font }) then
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
    -- layers
    ui.text("layers", bx, oy2 + 6, "dim", font)
    local lx = bx + 50
    for li, layer in ipairs(self.map.layers) do
      local lw = theme.font("sans", 13):getWidth(layer.name) + 34
      local label = layer.name .. (self.hidden[li] and " (off)" or "")
      lw = theme.font("sans", 13):getWidth(label) + 24
      if ui.button(label, lx, oy2, lw, 28,
          { style = li == self.layer and "accent" or "normal", font = font }) then
        if li == self.layer then self.hidden[li] = not self.hidden[li] else self.layer = li end
      end
      lx = lx + lw + 6
    end
    if #self.map.layers < 6 and ui.button("+", lx, oy2, 28, 28, { font = font }) then
      local tiles = {}
      for i = 1, self.map.width * self.map.height do tiles[i] = 0 end
      table.insert(self.map.layers, { name = "layer" .. (#self.map.layers + 1), tiles = tiles })
      self.layer = #self.map.layers
      self.dirty = true
    end
  end
  local scale = math.max(1, math.floor(math.min((panel_w - 32) / self.sheet:getWidth(), (h - 220) / self.sheet:getHeight())))
  local sx, sy = bx, y + 128
  local sheet_w, sheet_h = self.sheet:getWidth() * scale, self.sheet:getHeight() * scale
  ui.rect("bg", sx, sy, sheet_w, sheet_h)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.sheet, sx, sy, 0, scale, scale)
  local cell = self.size * scale
  if ui.clicked(sx, sy, sheet_w, sheet_h) then
    self.pick = { math.floor((ui.mx - sx) / cell), math.floor((ui.my - sy) / cell) }
    if self.tool == "eraser" then self.tool = "brush" end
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

  local info_y = sy + sheet_h + 12
  local n = self.stamp.y * self.cols + self.stamp.x
  ui.text(("tile %d%s"):format(n, (self.stamp.w > 1 or self.stamp.h > 1) and
          ("  (stamp %dx%d)"):format(self.stamp.w, self.stamp.h) or ""), bx, info_y, "text", font)
  if over_view then
    ui.text(("map x %d  y %d"):format(mtx, mty), bx, info_y + 20, "dim", font)
  end
  ui.text(("map %dx%d tiles  ·  zoom %dx"):format(self.map.width, self.map.height, self.zoom), bx, info_y + 40, "faint", font)
  ui.text("right-click: pick tile  ·  wheel: zoom  ·  click the active layer to hide it\nmiddle drag / space+drag / arrows: pan",
          bx, info_y + 62, "faint", theme.font("sans", 12))
end

return Map
