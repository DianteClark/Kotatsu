-- The sprite editor: draw sprites pixel by pixel, pick them from the sheet, set flags.
--
-- Tools (keys): B pencil, E eraser, G fill, L line, R rectangle, O circle, I eyedropper.
-- Left mouse draws, right mouse picks a colour. [ and ] change sprite.
-- Ctrl+C / Ctrl+V copy and paste a sprite, Ctrl+Z / Ctrl+Y undo and redo, H / V flip.

local ui = require("ui.ui")
local theme = require("ui.theme")
local palette = require("runtime.palette")
local assets = require("runtime.assets")

local Sprite = {}
Sprite.__index = Sprite

local TOOLS = {
  { id = "pencil", key = "b", label = "Pencil", tip = "Draw pixels (B). Right-click picks a colour." },
  { id = "eraser", key = "e", label = "Eraser", tip = "Make pixels see-through (E)" },
  { id = "fill", key = "g", label = "Fill", tip = "Fill an area of one colour (G)" },
  { id = "line", key = "l", label = "Line", tip = "Drag to draw a straight line (L)" },
  { id = "rect", key = "r", label = "Rect", tip = "Drag to draw a box (R)" },
  { id = "circle", key = "o", label = "Circle", tip = "Drag to draw a circle (O)" },
  { id = "picker", key = "i", label = "Picker", tip = "Click a pixel to use its colour (I)" },
}
local FLAG_COLORS = { 8, 9, 10, 11, 12, 13, 14, 15 }

function Sprite.new(project)
  local self = setmetatable({ project = project }, Sprite)
  self.size = project.data.sprite_size or 16
  self.data = assets.load_sheet_data(project.dir)
  self.image = love.graphics.newImage(self.data)
  self.image:setFilter("nearest", "nearest")
  self.flags, self.anims = assets.load_sprite_info(project.dir)
  self.onion = false
  self.anim_sel = next(self.anims)
  self.anim_name = { text = self.anim_sel or "" }
  self.current = 1                -- sprite 0 is the "empty" tile in maps, so start at 1
  self.color = 7
  self.tool = "pencil"
  self.undo, self.redo = {}, {}
  self.dirty = false
  self.checker = self:make_checker()
  return self
end

function Sprite:make_checker()
  local d = love.image.newImageData(2, 2)
  local a, b = { 0.16, 0.14, 0.19, 1 }, { 0.2, 0.18, 0.23, 1 }
  d:setPixel(0, 0, unpack(a)); d:setPixel(1, 1, unpack(a))
  d:setPixel(1, 0, unpack(b)); d:setPixel(0, 1, unpack(b))
  local img = love.graphics.newImage(d)
  img:setFilter("nearest", "nearest")
  img:setWrap("repeat", "repeat")
  return img
end

function Sprite:cols() return math.floor(self.data:getWidth() / self.size) end
function Sprite:count() return self:cols() * math.floor(self.data:getHeight() / self.size) end
function Sprite:origin(n)
  n = n or self.current
  return (n % self:cols()) * self.size, math.floor(n / self:cols()) * self.size
end

function Sprite:save()
  if not self.dirty then return false end
  assets.save_sheet_data(self.project.dir, self.data)
  assets.save_sprite_info(self.project.dir, self.flags, self.anims)
  self.dirty = false
  return true
end

-- undo ------------------------------------------------------------------------------
function Sprite:push_undo()
  self.undo[#self.undo + 1] = { data = self.data:clone(), flags = self:copy_flags() }
  if #self.undo > 60 then table.remove(self.undo, 1) end
  self.redo = {}
end

function Sprite:copy_flags()
  local t = {}
  for k, v in pairs(self.flags) do t[k] = v end
  return t
end

function Sprite:restore(from, to)
  local s = table.remove(from)
  if not s then return end
  to[#to + 1] = { data = self.data:clone(), flags = self:copy_flags() }
  self.data, self.flags = s.data, s.flags
  self:refresh()
  self.dirty = true
end

function Sprite:refresh() self.image:replacePixels(self.data) end

-- importing art ----------------------------------------------------------------------
-- Drop an .aseprite / .ase / .png file on the window. Each frame goes into the sheet starting at the
-- sprite you have selected. Aseprite tags become animations. Colours snap to the nearest palette colour.
local function nearest_colour(r, g, b)
  local best, bd = 0, math.huge
  for i = 0, palette.size - 1 do
    local p = palette.rgb[i]
    local d = (p[1] - r) ^ 2 + (p[2] - g) ^ 2 + (p[3] - b) ^ 2
    if d < bd then best, bd = i, d end
  end
  return best
end

-- which sprites have nothing drawn in them? (empty[n] = true)
function Sprite:empty_cells()
  local empty, size, cols = {}, self.size, self:cols()
  for n = 0, self:count() - 1 do
    local ox, oy = (n % cols) * size, math.floor(n / cols) * size
    local blank = true
    for y = oy, oy + size - 1 do
      for x = ox, ox + size - 1 do
        local _, _, _, a = self.data:getPixel(x, y)
        if a > 0 then blank = false; break end
      end
      if not blank then break end
    end
    empty[n] = blank
  end
  return empty
end

-- read the picture(s) out of a file's bytes
function Sprite.read_art(bytes, filename)
  if filename:lower():match("%.png$") then
    local img = love.image.newImageData(love.filesystem.newFileData(bytes, "art.png"))
    return { width = img:getWidth(), height = img:getHeight(), frames = { { image = img, duration = 100 } }, tags = {} }
  end
  return require("lib.aseprite").read(bytes)
end

-- opts.at = first sprite number (default: the selected one, but never sprite 0)
-- returns a friendly message, or nil + an error message
function Sprite:import_art(bytes, filename, opts)
  opts = opts or {}
  local ok, art = pcall(Sprite.read_art, bytes, filename)
  if not ok then return nil, "Couldn't read " .. filename .. ": " .. tostring(art):gsub("^.-:%d+: ", "") end
  local size, cols = self.size, self:cols()
  local cw, ch = math.ceil(art.width / size), math.ceil(art.height / size)
  local nf = #art.frames

  -- where would each frame go if we start at sprite `at`? (nil when it doesn't fit)
  -- big frames sit side by side in blocks; one-cell frames just follow each other
  local function layout(at)
    local c0, r0 = at % cols, math.floor(at / cols)
    if c0 + cw > cols then return nil, "wide" end
    local per_row = (cw == 1 and ch == 1) and math.huge or math.floor((cols - c0) / cw)
    local cells = {}
    for k = 1, nf do
      if per_row == math.huge then cells[k] = at + k - 1
      else cells[k] = (r0 + math.floor((k - 1) / per_row) * ch) * cols + c0 + ((k - 1) % per_row) * cw end
    end
    if cells[nf] + (ch - 1) * cols + (cw - 1) >= self:count() then return nil, "room" end
    return cells, per_row
  end
  -- is every cell the art would cover still empty?
  local empty = self:empty_cells()
  local function free(cells)
    for _, c in ipairs(cells) do
      for dy = 0, ch - 1 do
        for dx = 0, cw - 1 do
          if not empty[c + dy * cols + dx] then return false end
        end
      end
    end
    return true
  end

  local at = opts.at
  if not at then
    -- the selected sprite if there's space there, otherwise the first empty spot that fits
    local here = layout(math.max(1, self.current))
    if here and free(here) then at = math.max(1, self.current)
    else
      for n = 1, self:count() - 1 do
        local cells = layout(n)
        if cells and free(cells) then at = n; break end
      end
    end
    if not at then
      return nil, ("No empty space left for %d frame(s) of %dx%d. Clear some sprites first"):format(nf, art.width, art.height)
    end
  end
  local cells, per_row = layout(at)
  if not cells then
    return nil, per_row == "wide" and ("%s is %d cells wide: pick a sprite further left"):format(filename, cw)
      or ("Not enough room for %d frame(s) of %dx%d: pick an earlier sprite"):format(nf, art.width, art.height)
  end
  local function cell_of(k) return cells[k] end

  self:push_undo()
  for k, fr in ipairs(art.frames) do
    local ox, oy = self:origin(cell_of(k))
    for y = 0, ch * size - 1 do
      for x = 0, cw * size - 1 do
        local r, g, b, a = 0, 0, 0, 0
        if x < art.width and y < art.height then r, g, b, a = fr.image:getPixel(x, y) end
        if a < 0.5 then
          self.data:setPixel(ox + x, oy + y, 0, 0, 0, 0)
        else
          local c = palette.rgb[nearest_colour(r, g, b)]
          self.data:setPixel(ox + x, oy + y, c[1], c[2], c[3], 1)
        end
      end
    end
  end

  -- tags -> animations (a file with frames but no tags gets one animation named after it)
  local base = filename:gsub("^.*[/\\]", ""):gsub("%.%w+$", ""):gsub("[^%w_]", "_")
  local tags = art.tags
  if #tags == 0 and #art.frames > 1 then tags = { { name = base, from = 1, to = #art.frames } } end
  local made = {}
  for _, t in ipairs(tags) do
    local total = 0
    for f = t.from, t.to do total = total + ((art.frames[f] or {}).duration or 100) end
    local n = t.to - t.from + 1
    local speed = math.max(1, math.floor(total / n * 60 / 1000 + 0.5))
    local step = (per_row == math.huge) and 1 or cw
    if per_row ~= math.huge and n > per_row then step = nil end -- frames wrap to a new row: can't animate by steps
    if step then
      self.anims[t.name] = { start = cell_of(t.from), frames = n, speed = speed,
                             step = step > 1 and step or nil, w = cw > 1 and cw or nil, h = ch > 1 and ch or nil }
      made[#made + 1] = t.name
      self.anim_sel, self.anim_name = t.name, { text = t.name }
    end
  end

  self:refresh()
  self.dirty = true
  self.current = at
  local msg = ("Imported %d frame(s) into sprite %d"):format(#art.frames, at)
  if cw > 1 or ch > 1 then msg = msg .. (" (draw with spr(%d, x, y, %d, %d))"):format(at, cw, ch) end
  if #made > 0 then msg = msg .. ". Animations: " .. table.concat(made, ", ") end
  return msg, { at = at, frames = #art.frames, w = cw, h = ch }
end

-- pixel helpers (x, y inside the current sprite) ----------------------------------
function Sprite:get(x, y)
  local ox, oy = self:origin()
  return self.data:getPixel(ox + x, oy + y)
end

function Sprite:set(x, y, c)
  if x < 0 or y < 0 or x >= self.size or y >= self.size then return end
  local ox, oy = self:origin()
  if c == nil then
    self.data:setPixel(ox + x, oy + y, 0, 0, 0, 0)
  else
    local rgb = palette.color(c)
    self.data:setPixel(ox + x, oy + y, rgb[1], rgb[2], rgb[3], 1)
  end
end

-- which palette colour is at x, y (nil = transparent)
function Sprite:index_at(x, y)
  local r, g, b, a = self:get(x, y)
  if a < 0.5 then return nil end
  local best, bd = 0, math.huge
  for i = 0, palette.size - 1 do
    local p = palette.rgb[i]
    local d = (p[1] - r) ^ 2 + (p[2] - g) ^ 2 + (p[3] - b) ^ 2
    if d < bd then best, bd = i, d end
  end
  return best
end

local function line_points(x0, y0, x1, y1, f)
  local dx, dy = math.abs(x1 - x0), -math.abs(y1 - y0)
  local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
  local err = dx + dy
  while true do
    f(x0, y0)
    if x0 == x1 and y0 == y1 then break end
    local e2 = 2 * err
    if e2 >= dy then err = err + dy; x0 = x0 + sx end
    if e2 <= dx then err = err + dx; y0 = y0 + sy end
  end
end

local function rect_points(x0, y0, x1, y1, f)
  if x0 > x1 then x0, x1 = x1, x0 end
  if y0 > y1 then y0, y1 = y1, y0 end
  for x = x0, x1 do f(x, y0); f(x, y1) end
  for y = y0, y1 do f(x0, y); f(x1, y) end
end

local function ellipse_points(x0, y0, x1, y1, f)
  if x0 > x1 then x0, x1 = x1, x0 end
  if y0 > y1 then y0, y1 = y1, y0 end
  local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
  local rx, ry = (x1 - x0) / 2 + 0.5, (y1 - y0) / 2 + 0.5
  for y = y0, y1 do
    for x = x0, x1 do
      local d = ((x - cx) / rx) ^ 2 + ((y - cy) / ry) ^ 2
      if d <= 1 then
        local edge = false
        for _, n in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local nx, ny = x + n[1], y + n[2]
          if ((nx - cx) / rx) ^ 2 + ((ny - cy) / ry) ^ 2 > 1 then edge = true end
        end
        if edge then f(x, y) end
      end
    end
  end
end

function Sprite:flood(x, y, c)
  local target = self:index_at(x, y)
  if target == c then return end
  local stack, seen = { { x, y } }, {}
  while #stack > 0 do
    local p = table.remove(stack)
    local px, py = p[1], p[2]
    local key = py * 1024 + px
    if px >= 0 and py >= 0 and px < self.size and py < self.size and not seen[key]
        and self:index_at(px, py) == target then
      seen[key] = true
      self:set(px, py, c)
      stack[#stack + 1] = { px + 1, py }; stack[#stack + 1] = { px - 1, py }
      stack[#stack + 1] = { px, py + 1 }; stack[#stack + 1] = { px, py - 1 }
    end
  end
end

-- keyboard ------------------------------------------------------------------------
function Sprite:keypressed(key)
  local ctrl = ui.ctrl()
  if ctrl then
    if key == "z" then self:restore(self.undo, self.redo)
    elseif key == "y" then self:restore(self.redo, self.undo)
    elseif key == "c" then
      local ox, oy = self:origin()
      self.clip = love.image.newImageData(self.size, self.size)
      self.clip:paste(self.data, 0, 0, ox, oy, self.size, self.size)
    elseif key == "v" and self.clip then
      self:push_undo()
      local ox, oy = self:origin()
      self.data:paste(self.clip, ox, oy, 0, 0, self.size, self.size)
      self:refresh(); self.dirty = true
    end
    return
  end
  for _, t in ipairs(TOOLS) do if key == t.key then self.tool = t.id end end
  if key == "[" then self.current = math.max(0, self.current - 1) end
  if key == "]" then self.current = math.min(self:count() - 1, self.current + 1) end
  if key == "h" or key == "v" then
    self:push_undo()
    local copy = {}
    for y = 0, self.size - 1 do
      copy[y] = {}
      for x = 0, self.size - 1 do copy[y][x] = { self:get(x, y) } end
    end
    local ox, oy = self:origin()
    for y = 0, self.size - 1 do
      for x = 0, self.size - 1 do
        local sx, sy = x, y
        if key == "h" then sx = self.size - 1 - x else sy = self.size - 1 - y end
        self.data:setPixel(ox + x, oy + y, unpack(copy[sy][sx]))
      end
    end
    self:refresh(); self.dirty = true
  end
  if key == "delete" then
    self:push_undo()
    for y = 0, self.size - 1 do for x = 0, self.size - 1 do self:set(x, y, nil) end end
    self:refresh(); self.dirty = true
  end
end

-- drawing --------------------------------------------------------------------------
function Sprite:draw(x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local font = theme.font("sans", 13)

  -- layout: tools | big canvas | palette + flags | sheet
  local sheet_scale = math.max(1, math.floor(math.min((h - 60) / self.data:getHeight(), (w * 0.4) / self.data:getWidth())))
  local sheet_w = self.data:getWidth() * sheet_scale
  local sheet_x = x + w - sheet_w - 20
  local tools_x, tools_w = x + 16, 96
  local area_x = tools_x + tools_w + 16
  local area_w = sheet_x - area_x - 20
  local zoom = math.max(1, math.floor(math.min((area_w - 20) / self.size, (h - 270) / self.size)))
  local canvas_px = self.size * zoom
  local cx = area_x + math.floor((area_w - canvas_px) / 2)
  local cy = y + 20

  -- tool buttons
  for i, t in ipairs(TOOLS) do
    local by = y + 20 + (i - 1) * 40
    local active = self.tool == t.id
    if ui.button(t.label .. "  " .. t.key:upper(), tools_x, by, tools_w, 32,
        { style = active and "accent" or "normal", font = theme.font(active and "bold" or "sans", 13), tip = t.tip }) then
      self.tool = t.id
    end
  end
  ui.text("H / V flip\nDel clear\n[ ] sprite\nCtrl+C/V copy", tools_x, y + 20 + #TOOLS * 40 + 10, "faint",
          theme.font("sans", 12))

  -- the big canvas
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, self.size, self.size, 2, 2), cx, cy, 0, zoom, zoom)
  if self.onion and self.current > 0 then
    -- onion skin: the previous sprite, faint, underneath
    local px0, py0 = self:origin(self.current - 1)
    love.graphics.setColor(1, 1, 1, 0.3)
    love.graphics.draw(self.image, love.graphics.newQuad(px0, py0, self.size, self.size, self.data:getWidth(),
      self.data:getHeight()), cx, cy, 0, zoom, zoom)
    love.graphics.setColor(1, 1, 1, 1)
  end
  local ox, oy = self:origin()
  local q = love.graphics.newQuad(ox, oy, self.size, self.size, self.data:getWidth(), self.data:getHeight())
  love.graphics.draw(self.image, q, cx, cy, 0, zoom, zoom)
  -- grid
  theme.set(theme.a("text", 0.07))
  for i = 1, self.size - 1 do
    love.graphics.rectangle("fill", cx + i * zoom, cy, 1, canvas_px)
    love.graphics.rectangle("fill", cx, cy + i * zoom, canvas_px, 1)
  end
  ui.border("line", cx - 1, cy - 1, canvas_px + 2, canvas_px + 2)

  -- mouse on the canvas
  local over = ui.inside(cx, cy, canvas_px, canvas_px)
  local mx = math.floor((ui.mx - cx) / zoom)
  local my = math.floor((ui.my - cy) / zoom)
  local rdown = love.mouse.isDown(2)
  if over and ui.clicked(cx, cy, canvas_px, canvas_px) then
    self.stroke = { x0 = mx, y0 = my, lx = mx, ly = my }
    if self.tool ~= "picker" then self:push_undo() end
    self:apply_point(mx, my, true)
  elseif over and rdown then
    self.color = self:index_at(mx, my) or self.color
  end
  if self.stroke then
    if ui.down then
      if self.tool == "pencil" or self.tool == "eraser" then
        line_points(self.stroke.lx, self.stroke.ly, mx, my, function(px, py) self:apply_point(px, py) end)
      end
      self.stroke.lx, self.stroke.ly = mx, my
      if self.tool == "picker" and over then self.color = self:index_at(mx, my) or self.color end
    else
      self:finish_stroke(mx, my)
      self.stroke = nil
    end
  end
  -- shape preview
  if self.stroke and (self.tool == "line" or self.tool == "rect" or self.tool == "circle") then
    theme.set(palette.color(self.color))
    local f = function(px, py)
      if px >= 0 and py >= 0 and px < self.size and py < self.size then
        love.graphics.rectangle("fill", cx + px * zoom, cy + py * zoom, zoom, zoom)
      end
    end
    local s = self.stroke
    if self.tool == "line" then line_points(s.x0, s.y0, mx, my, f)
    elseif self.tool == "rect" then rect_points(s.x0, s.y0, mx, my, f)
    else ellipse_points(s.x0, s.y0, mx, my, f) end
  end
  if over then
    ui.border(theme.a("text", 0.6), cx + mx * zoom, cy + my * zoom, zoom, zoom)
    ui.text(("x %d  y %d"):format(mx, my), cx, cy + canvas_px + 6, "faint", font)
  end
  ui.text(("sprite %d"):format(self.current), cx, cy + canvas_px + 6, "dim", font, "right", canvas_px)

  -- palette
  local pal_y = cy + canvas_px + 30
  local sw = math.max(14, math.floor(math.min(canvas_px, area_w) / 16))
  local pal_x = area_x + math.floor((area_w - sw * 16) / 2)
  for i = 0, palette.size - 1 do
    local px = pal_x + (i % 16) * sw
    local py = pal_y + math.floor(i / 16) * sw
    theme.set(palette.color(i))
    love.graphics.rectangle("fill", px, py, sw, sw)
    if i == self.color then
      ui.border("text", px - 1, py - 1, sw + 2, sw + 2)
      ui.border("bg", px, py, sw, sw)
    end
    if ui.clicked(px, py, sw, sw) then self.color = i; if self.tool == "eraser" then self.tool = "pencil" end end
  end
  ui.text("colour " .. self.color, pal_x, pal_y + sw * 2 + 6, "dim", font)

  -- flags (on the same line as "colour" when there's room, otherwise just under it)
  local fx = pal_x + sw * 16 - 8 * 20
  local fy = pal_y + sw * 2 + 6
  if sw * 16 < 290 then fx, fy = pal_x + 44, fy + 22 end
  ui.text("flags", fx - 44, fy, "dim", font)
  local bits = self.flags[self.current] or 0
  for f = 0, 7 do
    local on = math.floor(bits / 2 ^ f) % 2 == 1
    local bx = fx + f * 20
    if on then theme.set(palette.color(FLAG_COLORS[f + 1])) else theme.set("panel2") end
    love.graphics.circle("fill", bx + 8, fy + 8, 7)
    if ui.clicked(bx, fy, 16, 16) then
      self:push_undo()
      self.flags[self.current] = on and bits - 2 ^ f or bits + 2 ^ f
      self.dirty = true
    end
  end

  self:draw_anims(area_x, fy + 28, area_w, y + h - (fy + 28))

  -- the sprite sheet
  local sy = y + 20
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, self.data:getWidth(), self.data:getHeight(), 2, 2),
                     sheet_x, sy, 0, sheet_scale, sheet_scale)
  love.graphics.draw(self.image, sheet_x, sy, 0, sheet_scale, sheet_scale)
  theme.set(theme.a("text", 0.05))
  local cell = self.size * sheet_scale
  for i = 1, self:cols() - 1 do
    love.graphics.rectangle("fill", sheet_x + i * cell, sy, 1, self.data:getHeight() * sheet_scale)
    love.graphics.rectangle("fill", sheet_x, sy + i * cell, self.data:getWidth() * sheet_scale, 1)
  end
  local sx0, sy0 = self:origin()
  ui.border("accent", sheet_x + sx0 * sheet_scale - 1, sy + sy0 * sheet_scale - 1, cell + 2, cell + 2)
  if ui.clicked(sheet_x, sy, sheet_w, self.data:getHeight() * sheet_scale) then
    local col = math.floor((ui.mx - sheet_x) / cell)
    local row = math.floor((ui.my - sy) / cell)
    self.current = row * self:cols() + col
  end
  ui.text("sprite sheet: click to pick. Sprite 0 is the empty map tile. Drop .aseprite or .png files on the window to import them.",
          sheet_x, sy + self.data:getHeight() * sheet_scale + 8, "faint", theme.font("sans", 12), "left", sheet_w)
end

-- animations: a run of sprites in a row, played at a speed (game frames per picture)
function Sprite:draw_anims(x, y, w, h)
  local font = theme.font("sans", 13)
  ui.rect("panel", x, y, w, h - 8, 8)
  -- things are placed left to right and wrap onto a new row when they run out of room
  local right = x + w - 10
  local fx, fy, row_h = x + 10, y + 4, 28
  local function place(bw)
    if fx + bw > right and fx > x + 10 then fx, fy = x + 10, fy + row_h + 4 end
    local px, py = fx, fy
    fx = fx + bw + 6
    return px, py
  end
  ui.text("Animations", x + 10, y + 8, "text", theme.font("bold", 13))
  fx = x + 100
  local pv_room = 40  -- room for the little preview on the right
  right = x + w - 140 - pv_room
  local names = {}
  for name in pairs(self.anims) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local bw = math.min(font:getWidth(name) + 20, 140)
    local px, py = place(bw)
    if ui.button(theme.fit(name, font, bw - 12), px, py, bw, 24, { style = self.anim_sel == name and "accent" or "normal", font = font }) then
      self.anim_sel = name
      self.anim_name = { text = name }
      self.current = self.anims[name].start
    end
  end
  local px, py = place(64)
  if ui.button("+ New", px, py, 64, 24, { font = font }) then
    local n = 1
    while self.anims["anim" .. n] do n = n + 1 end
    local name = "anim" .. n
    self.anims[name] = { start = self.current, frames = 2, speed = 8 }
    self.anim_sel, self.anim_name = name, { text = name }
    self.dirty = true
  end
  if ui.button(self.onion and "Onion skin: on" or "Onion skin: off", x + w - 130, y + 4, 120, 24,
      { style = self.onion and "accent" or "normal", font = font }) then
    self.onion = not self.onion
  end

  local a = self.anim_sel and self.anims[self.anim_sel]
  right = x + w - 10
  fx, fy = x + 10, fy + row_h + 8
  local ry = fy
  if not a then
    ui.text("Pick a sprite, then + New. Draw the next frames in the sprites to its right.", x + 10, ry + 6, "faint",
            font, "left", w - 20)
    return
  end
  -- rename
  px, py = place(110)
  ui.textbox(self.anim_name, px, py, 110, 28, "name")
  if self.anim_name.committed then
    self.anim_name.committed = false
    local new = self.anim_name.text:gsub("[^%w_]", "_")
    if new ~= "" and new ~= self.anim_sel and not self.anims[new] then
      self.anims[new], self.anims[self.anim_sel] = a, nil
      self.anim_sel = new
      self.dirty = true
    end
    self.anim_name.text = self.anim_sel
  end
  px, py = place(144)
  if ui.button("Start here", px, py, 84, 28, { font = font }) then a.start = self.current; self.dirty = true end
  ui.text("from " .. a.start, px + 90, py + 6, "dim", font)
  local function stepper(label, value, lo, hi, set)
    local bw = font:getWidth(label) + 6 + 84
    local sx, sy = place(bw)
    ui.text(label, sx, sy + 6, "dim", font)
    sx = sx + font:getWidth(label) + 6
    if ui.button("-", sx, sy, 24, 28, { font = font }) then set(math.max(lo, value - 1)); self.dirty = true end
    ui.text(tostring(value), sx + 24, sy + 6, "text", font, "center", 30)
    if ui.button("+", sx + 54, sy, 24, 28, { font = font }) then set(math.min(hi, value + 1)); self.dirty = true end
  end
  stepper("frames", a.frames, 1, 16, function(v) a.frames = v end)
  stepper("speed", a.speed, 1, 60, function(v) a.speed = v end)
  px, py = place(60)
  if ui.button("Delete", px, py, 60, 28, { font = font }) then
    self.anims[self.anim_sel] = nil
    self.anim_sel = next(self.anims)
    self.anim_name = { text = self.anim_sel or "" }
    self.dirty = true
    return
  end
  ry = fy
  -- live preview
  local frame = a.start + (math.floor(love.timer.getTime() * 60 / a.speed) % a.frames) * (a.step or 1)
  local cw, chh = a.w or 1, a.h or 1
  local pv = 2 / math.max(cw, chh)
  local px0, py0 = self:origin(frame)
  local pw, ph = self.size * cw, self.size * chh
  local pxs = x + w - 130 - self.size * 2 - 12
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, pw, ph, 2, 2), pxs, y - 2, 0, pv, pv)
  love.graphics.draw(self.image, love.graphics.newQuad(px0, py0, pw, ph, self.data:getWidth(),
    self.data:getHeight()), pxs, y - 2, 0, pv, pv)
  local call = (cw > 1 or chh > 1) and ('spr(anim("%s"), x, y, %d, %d)'):format(self.anim_sel, cw, chh)
    or ('spr(anim("%s"), x, y)'):format(self.anim_sel)
  ui.text(call, x + 10, ry + 34, "faint", theme.font("mono", 12))
end

function Sprite:apply_point(px, py, first)
  local t = self.tool
  if t == "pencil" then self:set(px, py, self.color); self:refresh(); self.dirty = true
  elseif t == "eraser" then self:set(px, py, nil); self:refresh(); self.dirty = true
  elseif t == "fill" and first then
    if px >= 0 and py >= 0 and px < self.size and py < self.size then
      self:flood(px, py, self.color); self:refresh(); self.dirty = true
    end
  elseif t == "picker" and first then
    self.color = self:index_at(px, py) or self.color
  end
end

function Sprite:finish_stroke(mx, my)
  local s = self.stroke
  local f = function(px, py) self:set(px, py, self.color) end
  if self.tool == "line" then line_points(s.x0, s.y0, mx, my, f)
  elseif self.tool == "rect" then rect_points(s.x0, s.y0, mx, my, f)
  elseif self.tool == "circle" then ellipse_points(s.x0, s.y0, mx, my, f)
  else return end
  self:refresh()
  self.dirty = true
end

return Sprite
