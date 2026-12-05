-- The map editor: paint tiles from your sprite sheet onto a big grid.
--
-- Tools (keys): B brush, E eraser, G fill, R rectangle.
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

function Map:tiles() return self.map.layers[1].tiles end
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

function Map:push_undo()
  self.undo[#self.undo + 1] = copy(self:tiles())
  if #self.undo > 60 then table.remove(self.undo, 1) end
  self.redo = {}
end

function Map:restore(from, to)
  local t = table.remove(from)
  if not t then return end
  to[#to + 1] = copy(self:tiles())
  self.map.layers[1].tiles = t
  self.dirty = true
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
  love.graphics.setColor(1, 1, 1)
  local tiles = self:tiles()
  for ty = ty0, ty1 do
    for tx = tx0, tx1 do
      local n = tiles[ty * self.map.width + tx + 1]
      if n and n ~= 0 then
        love.graphics.draw(self.sheet, self:quad(n), ox + tx * ts, oy + ty * ts, 0, self.zoom, self.zoom)
      end
    end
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
    end
    if love.mouse.isDown(2) then
      local n = self:get(mtx, mty)
      if n then self.stamp = { x = n % self.cols, y = math.floor(n / self.cols), w = 1, h = 1 } end
    end
  end
  if self.stroke then
    if ui.down and not panning then
      if self.tool == "brush" then self:paint(mtx, mty)
      elseif self.tool == "eraser" then self:set(mtx, mty, 0) end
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
    if self.tool == "eraser" then pw, ph = 1, 1 end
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
  local bw = math.floor((panel_w - 32 - 3 * 8) / 4)
  for i, t in ipairs(TOOLS) do
    if ui.button(t.label .. " " .. t.key:upper(), bx + (i - 1) * (bw + 8), y + 14, bw, 30,
        { style = self.tool == t.id and "accent" or "normal", font = theme.font("sans", 13) }) then
      self.tool = t.id
    end
  end
  local scale = math.max(1, math.floor(math.min((panel_w - 32) / self.sheet:getWidth(), (h - 150) / self.sheet:getHeight())))
  local sx, sy = bx, y + 58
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
  ui.text("right-click: pick tile  ·  wheel: zoom\nmiddle drag / space+drag / arrows: pan", bx, info_y + 62, "faint",
          theme.font("sans", 12))
end

return Map
