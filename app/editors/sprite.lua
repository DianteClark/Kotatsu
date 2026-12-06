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
  { id = "select", key = "s", label = "Select", tip = "Drag a box, then drag it to move those pixels (S). H/V flip, T turns, Del clears, Enter drops it." },
}
local FLAG_COLORS = { 8, 9, 10, 11, 12, 13, 14, 15 }

function Sprite.new(project)
  local self = setmetatable({ project = project }, Sprite)
  self.size = project.data.sprite_size or 16
  self.data = assets.load_sheet_data(project.dir, assets.sheet_size_for(self.size))
  self:load_layers()
  self.image = love.graphics.newImage(self.data)
  self.image:setFilter("nearest", "nearest")
  self.flags, self.anims = assets.load_sprite_info(project.dir)
  self.onion = false
  self.anim_sel = next(self.anims)
  self.anim_name = { text = self.anim_sel or "" }
  self.current = 1                -- sprite 0 is the "empty" tile in maps, so start at 1
  self.color = 7
  self.tool = "pencil"
  self.brush = 1           -- pencil / eraser size: 1, 2 or 3 pixels
  self.mirror = false      -- draw on the left, the right copies it
  self.dither = false      -- only every other pixel (a checkerboard), for shading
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

-- layers ------------------------------------------------------------------------------
-- Like Aseprite, a sprite sheet can have layers (outline on one, colours on another). The game only ever
-- sees one flattened picture (sprites.png); the layers are kept in sprite-layers/ for the editor.
-- With one layer, that layer IS the sheet. Drawing goes to the picked layer (self.layer).
local json = require("lib.json")

function Sprite:load_layers()
  local raw = love.filesystem.read(self.project.dir .. "/sprites.json")
  local meta = raw and json.decode(raw) or {}
  self.layers = {}
  for i, l in ipairs(meta.layers or {}) do
    local path = self.project.dir .. "/sprite-layers/" .. i .. ".png"
    local ok, data = pcall(love.image.newImageData, path)
    if ok and data:getWidth() == self.data:getWidth() and data:getHeight() == self.data:getHeight() then
      self.layers[#self.layers + 1] = { name = l.name or ("Layer " .. i), visible = l.visible ~= false, data = data }
    end
  end
  if #self.layers < 2 then
    self.layers = { { name = "Layer 1", visible = true, data = self.data } }
  else
    self.data = love.image.newImageData(self.data:getWidth(), self.data:getHeight())
    self:compose()
  end
  self.layer = 1
end

-- the picture the drawing tools change
function Sprite:ldata() return self.layers[self.layer].data end

-- flatten the visible layers into self.data (all of it, or just one sprite's square)
function Sprite:compose(cell)
  if #self.layers == 1 then
    self.data = self.layers[1].data
    return
  end
  local x0, y0, w, h = 0, 0, self.data:getWidth(), self.data:getHeight()
  if cell then x0, y0 = self:origin(cell); w, h = self.size, self.size end
  for y = y0, y0 + h - 1 do
    for x = x0, x0 + w - 1 do
      local r, g, b, a = 0, 0, 0, 0
      for i = #self.layers, 1, -1 do       -- the top layer wins
        local l = self.layers[i]
        if l.visible then
          local lr, lg, lb, la = l.data:getPixel(x, y)
          if la > 0.5 then r, g, b, a = lr, lg, lb, 1; break end
        end
      end
      self.data:setPixel(x, y, r, g, b, a)
    end
  end
end

function Sprite:add_layer()
  if #self.layers >= 8 then return end
  local W, H = self.data:getWidth(), self.data:getHeight()
  if #self.layers == 1 then
    -- from now on the sheet is made by flattening, so it needs its own picture
    self.data = love.image.newImageData(W, H)
  end
  table.insert(self.layers, self.layer + 1, { name = "Layer " .. (#self.layers + 1), visible = true,
                                              data = love.image.newImageData(W, H) })
  self.layer = self.layer + 1
  self.undo, self.redo = {}, {}     -- (undo steps belong to layers; start fresh)
  self:compose()
  self:refresh_image()
  self.dirty = true
end

function Sprite:delete_layer()
  if #self.layers < 2 then return end
  table.remove(self.layers, self.layer)
  self.layer = math.max(1, self.layer - 1)
  self.undo, self.redo = {}, {}
  if #self.layers == 1 then
    self.layers[1].visible = true
    self.data = self.layers[1].data
  else
    self:compose()
  end
  self:refresh_image()
  self.dirty = true
end

function Sprite:move_layer(dir)
  local j = self.layer + dir
  if j < 1 or j > #self.layers then return end
  self.layers[self.layer], self.layers[j] = self.layers[j], self.layers[self.layer]
  self.layer = j
  self:compose()
  self:refresh_image()
  self.dirty = true
end

-- put all the layers into one (the sheet stays the same)
function Sprite:merge_layers()
  if #self.layers < 2 then return end
  self:compose()
  self.layers = { { name = "Layer 1", visible = true, data = self.data:clone() } }
  self.data = self.layers[1].data
  self.layer = 1
  self.undo, self.redo = {}, {}
  self:refresh_image()
  self.dirty = true
end

function Sprite:cols() return math.floor(self.data:getWidth() / self.size) end
function Sprite:count() return self:cols() * math.floor(self.data:getHeight() / self.size) end
function Sprite:origin(n)
  n = n or self.current
  return (n % self:cols()) * self.size, math.floor(n / self:cols()) * self.size
end

function Sprite:save()
  if not self.dirty then return false end
  self:compose()
  assets.save_sheet_data(self.project.dir, self.data)
  local layers_meta
  if #self.layers > 1 then
    layers_meta = {}
    love.filesystem.createDirectory(self.project.dir .. "/sprite-layers")
    for i, l in ipairs(self.layers) do
      layers_meta[i] = { name = l.name, visible = l.visible }
      love.filesystem.write(self.project.dir .. "/sprite-layers/" .. i .. ".png", l.data:encode("png"):getString())
    end
  end
  -- tidy away layer files that aren't used any more
  for i = (#self.layers > 1 and #self.layers or 0) + 1, 16 do
    love.filesystem.remove(self.project.dir .. "/sprite-layers/" .. i .. ".png")
  end
  assets.save_sprite_info(self.project.dir, self.flags, self.anims, { layers = layers_meta })
  self.dirty = false
  return true
end

-- undo ------------------------------------------------------------------------------
function Sprite:push_undo()
  self.undo[#self.undo + 1] = { layer = self.layer, data = self:ldata():clone(), flags = self:copy_flags() }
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
  local li = math.min(s.layer or 1, #self.layers)
  to[#to + 1] = { layer = li, data = self.layers[li].data:clone(), flags = self:copy_flags() }
  self.layers[li].data, self.flags = s.data, s.flags
  self.layer = li
  self:compose()
  self:refresh_image()
  self:refresh()
  self.dirty = true
end

-- after drawing: re-flatten the sprite being edited (or everything) and show it
function Sprite:refresh(all)
  if #self.layers > 1 then self:compose(not all and self.current or nil) end
  self:refresh_image()
end
function Sprite:refresh_image() self.image:replacePixels(self.data) end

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
          self:ldata():setPixel(ox + x, oy + y, 0, 0, 0, 0)
        else
          local c = palette.rgb[nearest_colour(r, g, b)]
          self:ldata():setPixel(ox + x, oy + y, c[1], c[2], c[3], 1)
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

  self:refresh(true)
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
  return self:ldata():getPixel(ox + x, oy + y)
end

function Sprite:set(x, y, c)
  if x < 0 or y < 0 or x >= self.size or y >= self.size then return end
  local ox, oy = self:origin()
  if c == nil then
    self:ldata():setPixel(ox + x, oy + y, 0, 0, 0, 0)
  else
    local rgb = palette.color(c)
    self:ldata():setPixel(ox + x, oy + y, rgb[1], rgb[2], rgb[3], 1)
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
      if not self.dither or (px + py) % 2 == 0 then
        -- (with dither on, the skipped pixels still count as filled, so the fill doesn't leak into them)
        self:set(px, py, c)
      end
      stack[#stack + 1] = { px + 1, py }; stack[#stack + 1] = { px - 1, py }
      stack[#stack + 1] = { px, py + 1 }; stack[#stack + 1] = { px, py - 1 }
    end
  end
end

-- keyboard ------------------------------------------------------------------------
function Sprite:keypressed(key)
  local ctrl = ui.ctrl()
  if ctrl then
    if key == "z" then self.float, self.sel = nil, nil; self:restore(self.undo, self.redo)
    elseif key == "y" then self.float, self.sel = nil, nil; self:restore(self.redo, self.undo)
    elseif key == "c" or key == "x" then
      -- copy the selection (or the whole sprite)
      if self.float then
        self.clip = { w = self.float.w, h = self.float.h, px = self.float.px, x = self.float.x, y = self.float.y }
      else
        local bx, by, bw, bh = self:sel_box()
        if not bx then bx, by, bw, bh = 0, 0, self.size, self.size end
        self.clip = self:grab(bx, by, bw, bh)
        self.clip.x, self.clip.y = bx, by
        if key == "x" then
          self:push_undo()
          for j = 0, bh - 1 do for i = 0, bw - 1 do self:set(bx + i, by + j, nil) end end
          self:refresh(); self.dirty = true
        end
      end
    elseif key == "v" and self.clip then
      -- paste as hovering pixels you can move into place
      self:drop()
      self:push_undo()
      local c = self.clip
      self.float = { w = c.w, h = c.h, px = c.px, x = c.x or 0, y = c.y or 0 }
      self.float_sprite = self.current
      self.sel = { x0 = self.float.x, y0 = self.float.y, x1 = self.float.x + c.w - 1, y1 = self.float.y + c.h - 1 }
      self.tool = "select"
      self.dirty = true
    end
    return
  end
  -- with a selection: flip / turn / clear just that part
  if self.sel and self.tool == "select" then
    if key == "return" or key == "kpenter" or key == "escape" then self:drop(); self.sel = nil; return end
    if key == "h" or key == "v" or key == "t" then
      self:lift()
      self.float_sprite = self.current
      if key == "t" then self:turn_float() else self:flip_float(key == "h") end
      local f = self.float
      self.sel = { x0 = f.x, y0 = f.y, x1 = f.x + f.w - 1, y1 = f.y + f.h - 1 }
      return
    end
    if key == "delete" or key == "backspace" then
      if self.float then self.float = nil
      else
        local bx, by, bw, bh = self:sel_box()
        self:push_undo()
        for j = 0, bh - 1 do for i = 0, bw - 1 do self:set(bx + i, by + j, nil) end end
        self:refresh()
      end
      self.sel = nil
      self.dirty = true
      return
    end
  end
  if key == "1" or key == "2" or key == "3" then self.brush = tonumber(key); return end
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
        self:ldata():setPixel(ox + x, oy + y, unpack(copy[sy][sx]))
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
    local by = y + 16 + (i - 1) * 34
    local active = self.tool == t.id
    if ui.button(t.label .. "  " .. t.key:upper(), tools_x, by, tools_w, 30,
        { style = active and "accent" or "normal", font = theme.font(active and "bold" or "sans", 13), tip = t.tip }) then
      self.tool = t.id
    end
  end
  -- brush options
  local opt_y = y + 16 + #TOOLS * 34 + 8
  local f12 = theme.font("sans", 12)
  ui.text("size", tools_x, opt_y + 6, "faint", f12)
  for n = 1, 3 do
    if ui.button(tostring(n), tools_x + 26 + (n - 1) * 24, opt_y, 22, 24,
        { font = f12, style = self.brush == n and "accent" or "normal", tip = ("Brush %d pixel%s wide (%d)"):format(n, n > 1 and "s" or "", n) }) then
      self.brush = n
    end
  end
  if ui.button("Mirror", tools_x, opt_y + 30, tools_w, 24, { font = f12, style = self.mirror and "accent" or "normal",
      tip = "Draw on one side and the other side copies it (great for faces and characters)" }) then
    self.mirror = not self.mirror
  end
  if self.mirror then
    -- a faint line down the middle of the canvas shows the mirror
    theme.set(theme.a("accent", 0.5))
    love.graphics.rectangle("fill", cx + canvas_px / 2 - 1, cy, 2, canvas_px)
  end
  if ui.button("Dither", tools_x, opt_y + 58, tools_w, 24, { font = f12, style = self.dither and "accent" or "normal",
      tip = "Only paint every other pixel, in a checkerboard: good for shading and see-through looks" }) then
    self.dither = not self.dither
  end
  ui.text("ℹ keys", tools_x, opt_y + 92, "faint", f12)
  ui.tip("H / V: flip  ·  T: turn (with a selection)\nDel: clear\n[ ]: previous / next sprite\n1 2 3: brush size\n" ..
         "Ctrl+C / X / V: copy, cut, paste\nCtrl+Z / Y: undo, redo\nRight-click: pick a colour", tools_x, opt_y + 88, 80, 22)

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
  -- hovering pixels (being moved) and the selection box (marching dashes)
  if self.float then
    local f = self.float
    for j = 0, f.h - 1 do
      for i = 0, f.w - 1 do
        local c = f.px[j * f.w + i + 1]
        local fx2, fy2 = f.x + i, f.y + j
        if c and fx2 >= 0 and fy2 >= 0 and fx2 < self.size and fy2 < self.size then
          love.graphics.setColor(c[1], c[2], c[3], 1)
          love.graphics.rectangle("fill", cx + fx2 * zoom, cy + fy2 * zoom, zoom, zoom)
        end
      end
    end
  end
  local bx, by, bw, bh = self:sel_box()
  if bx then
    local x0, y0, x1, y1 = cx + bx * zoom, cy + by * zoom, cx + (bx + bw) * zoom, cy + (by + bh) * zoom
    local t = math.floor(love.timer.getTime() * 12) % 8
    for _, seg in ipairs({ { x0, y0, x1, y0 }, { x1, y0, x1, y1 }, { x1, y1, x0, y1 }, { x0, y1, x0, y0 } }) do
      local len = math.max(math.abs(seg[3] - seg[1]), math.abs(seg[4] - seg[2]))
      for d = -t, len, 8 do
        local a, b = math.max(0, d), math.min(len, d + 4)
        if b > a then
          local k1, k2 = a / math.max(1, len), b / math.max(1, len)
          theme.set("text")
          love.graphics.line(seg[1] + (seg[3] - seg[1]) * k1, seg[2] + (seg[4] - seg[2]) * k1,
                             seg[1] + (seg[3] - seg[1]) * k2, seg[2] + (seg[4] - seg[2]) * k2)
        end
      end
    end
  end

  -- mouse on the canvas (unless the colour popup is in the way)
  local pr = self.colour_edit and self.colour_edit.rect
  local over = ui.inside(cx, cy, canvas_px, canvas_px) and not (pr and ui.inside(pr[1], pr[2], pr[3], pr[4]))
  local mx = math.floor((ui.mx - cx) / zoom)
  local my = math.floor((ui.my - cy) / zoom)
  local rdown = love.mouse.isDown(2)
  -- hovering pixels are put down when you change tool or sprite
  if self.float and (self.tool ~= "select" or self.float_sprite ~= self.current) then self:drop() end
  if self.sel and self.tool ~= "select" then self.sel = nil end
  if self.tool == "select" then
    self:select_mouse(over, mx, my, cx, cy, canvas_px)
  elseif over and ui.clicked(cx, cy, canvas_px, canvas_px) then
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
    ui.tip(("Colour %d (#%s). Double-click to change it."):format(i, palette.hex(i)), px, py, sw, sw)
    if ui.clicked(px, py, sw, sw) then
      local now = love.timer.getTime()
      if self.last_swatch == i and now - (self.last_swatch_t or 0) < 0.4 then self:edit_colour(i) end
      self.last_swatch, self.last_swatch_t = i, now
      self.color = i
      if self.tool == "eraser" then self.tool = "pencil" end
    end
  end
  ui.text("colour " .. self.color, pal_x, pal_y + sw * 2 + 6, "dim", font)
  if self.colour_edit then self:draw_colour_editor(pal_x, pal_y + sw * 2 + 4) end

  -- flags (on the same line as "colour" when there's room, otherwise just under it)
  local fx = pal_x + sw * 16 - 8 * 20
  local fy = pal_y + sw * 2 + 6
  if sw * 16 < 290 then fx, fy = pal_x + 44, fy + 22 end
  ui.text("flags", fx - 44, fy, "dim", font)
  local bits = self.flags[self.current] or 0
  for f = 0, 7 do
    local on = math.floor(bits / 2 ^ f) % 2 == 1
    local fbx = fx + f * 20
    if on then theme.set(palette.color(FLAG_COLORS[f + 1])) else theme.set("panel2") end
    love.graphics.circle("fill", fbx + 8, fy + 8, 7)
    ui.tip("Flag " .. f .. (f == 0 and ": often means 'solid' (walls)" or "") .. ". Your code reads it with fget(n, " .. f .. ").", fbx, fy, 16, 16)
    if ui.clicked(fbx, fy, 16, 16) then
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
  f12 = theme.font("sans", 12)
  local cap_y = sy + self.data:getHeight() * sheet_scale + 6
  ui.text(("sprite %d of %d  ·  ℹ"):format(self.current, self:count() - 1), sheet_x, cap_y, "faint", f12)
  ui.tip("The sprite sheet: click a sprite to edit it. Sprite 0 is the empty map tile.\n" ..
         "Drop .aseprite or .png files on the window to import them.", sheet_x, cap_y - 2, 160, 18)
  self:draw_layers(sheet_x, cap_y + 24, sheet_w, y + h - cap_y - 30)
end

-- changing a palette colour --------------------------------------------------------
-- Every pixel already painted in that colour changes too. The project keeps its own colours in
-- project.json ("colors"), so the game uses them as well.
function Sprite:edit_colour(i)
  local c = palette.rgb[i]
  self.colour_edit = { i = i, r = math.floor(c[1] * 255 + 0.5), g = math.floor(c[2] * 255 + 0.5),
                       b = math.floor(c[3] * 255 + 0.5) }
end

function Sprite:set_colour(i, r, g, b)
  local old = palette.rgb[i]
  local or_, og, ob = old[1], old[2], old[3]
  local nr, ng, nb = r / 255, g / 255, b / 255
  local tol = 0.6 / 255
  local function remap(x, y, pr, pg, pb, pa)
    if pa > 0.5 and math.abs(pr - or_) < tol and math.abs(pg - og) < tol and math.abs(pb - ob) < tol then
      return nr, ng, nb, pa
    end
    return pr, pg, pb, pa
  end
  for _, l in ipairs(self.layers) do l.data:mapPixel(remap) end
  local d = self.project.data
  local colors = {}
  for k = 0, palette.size - 1 do colors[k + 1] = palette.hex(k) end
  colors[i + 1] = ("%02x%02x%02x"):format(r, g, b)
  d.colors = colors
  palette.apply(colors)
  require("app.projects").save_data(self.project)
  self:compose()
  self:refresh_image()
  self.dirty = true
end

function Sprite:draw_colour_editor(x, y)
  local e = self.colour_edit
  local f = theme.font("sans", 12)
  local w, h = 300, 140
  y = y - h - 30
  e.rect = { x, y, w, h }
  ui.rect(theme.hex("000000", 0.25), x + 3, y + 4, w, h, 10)
  ui.rect("panel2", x, y, w, h, 10)
  ui.border("accent", x, y, w, h, 10)
  ui.text(("Colour %d"):format(e.i), x + 12, y + 10, "accent2", theme.font("bold", 13))
  theme.set({ e.r / 255, e.g / 255, e.b / 255, 1 })
  love.graphics.rectangle("fill", x + w - 52, y + 8, 40, 22, 4, 4)
  local changed = false
  for k, ch in ipairs({ "r", "g", "b" }) do
    local sy = y + 38 + (k - 1) * 26
    local sx, sw2 = x + 34, w - 90
    ui.text(ch:upper(), x + 14, sy + 2, "dim", f)
    ui.rect("bg", sx, sy + 6, sw2, 6, 3)
    local kx = sx + e[ch] / 255 * sw2
    theme.set(({ { 1, 0.3, 0.3, 1 }, { 0.3, 0.9, 0.3, 1 }, { 0.4, 0.6, 1, 1 } })[k])
    love.graphics.circle("fill", kx, sy + 9, 7)
    ui.text(tostring(e[ch]), sx + sw2 + 8, sy + 2, "text", f)
    if ui.inside(sx - 6, sy - 2, sw2 + 12, 22) and ui.pressed and not ui.consumed then ui.consumed = true; e.drag = ch end
    if e.drag == ch then
      if ui.down then
        local v = math.floor(math.max(0, math.min(1, (ui.mx - sx) / sw2)) * 255 + 0.5)
        if v ~= e[ch] then e[ch] = v; changed = true end
      else e.drag = nil end
    end
  end
  -- (the sprites follow along while you drag, a few times a second)
  local now = love.timer.getTime()
  if changed then e.pending = true end
  if e.pending and (not e.drag or now - (e.last or 0) > 0.15) then
    e.pending, e.last = false, now
    self:set_colour(e.i, e.r, e.g, e.b)
  end
  if ui.button("Default", x + 12, y + h - 30, 70, 22, { font = f, tip = "Put back Kotatsu's usual colour" }) then
    local hx = palette.DEFAULT[e.i + 1]
    e.r, e.g, e.b = tonumber(hx:sub(1, 2), 16), tonumber(hx:sub(3, 4), 16), tonumber(hx:sub(5, 6), 16)
    self:set_colour(e.i, e.r, e.g, e.b)
  end
  if ui.button("Done", x + w - 70, y + h - 30, 58, 22, { font = f, style = "accent" }) then self.colour_edit = nil end
end

-- the layers list, under the sheet: eye = show/hide, click a name to draw on it
function Sprite:draw_layers(x, y, w, h)
  if h < 60 then return end
  local f, fb = theme.font("sans", 12), theme.font("bold", 12)
  ui.text("Layers", x, y, "accent2", fb)
  local bx = x + w
  local function small(label, tip, enabled)
    bx = bx - 26
    local hit = ui.button(label, bx, y - 4, 24, 22, { font = f, tip = tip })
    return hit and enabled ~= false
  end
  if small("⇊", "Merge all layers into one", #self.layers > 1) then self:merge_layers() end
  if small("▼", "Move this layer down", self.layer > 1) then self:move_layer(-1) end
  if small("▲", "Move this layer up", self.layer < #self.layers) then self:move_layer(1) end
  if small("-", "Delete this layer", #self.layers > 1) then self:delete_layer() end
  if small("+", "Add a layer above this one") then self:add_layer() end
  local ry = y + 22
  local rows = math.max(1, math.floor((h - 26) / 24))
  -- top layer first, like Aseprite
  local shown = 0
  for i = #self.layers, 1, -1 do
    if shown >= rows then break end
    shown = shown + 1
    local l = self.layers[i]
    local active = i == self.layer
    if active then ui.rect("hover", x, ry, w, 22, 4) end
    if ui.button(l.visible and "◉" or "○", x + 2, ry + 1, 22, 20, { style = "ghost", font = f,
        tip = l.visible and "Hide this layer" or "Show this layer" }) then
      l.visible = not l.visible
      self:compose(); self:refresh_image(); self.dirty = true
    end
    ui.text(l.name, x + 30, ry + 4, active and "text" or "dim", f)
    if ui.clicked(x + 26, ry, w - 26, 22) then self.layer = i end
    ry = ry + 24
  end
  if #self.layers == 1 then
    ui.text("+ adds a layer (outline on one, colours on another)", x, ry + 2, "faint", f, "left", w)
  end
end

-- animations: a run of sprites in a row, played at a speed (game frames per picture)
-- (everything stays inside the panel, even when it's squeezed by the game playing beside it)
function Sprite:draw_anims(x, y, w, h)
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x, y - 4, w, h + 4)
  local old_clip = ui.clip_rect
  ui.clip(x, y - 4, w, h + 4)
  self:draw_anims_inner(x, y, w, h)
  ui.clip_rect = old_clip
  love.graphics.setScissor(sx, sy, sw, sh)
end

function Sprite:draw_anims_inner(x, y, w, h)
  local font = theme.font("sans", 13)
  -- a narrow panel puts its buttons in rows instead of along the right edge
  local narrow = w < 560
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
  right = narrow and (x + w - 10) or (x + w - 246 - pv_room)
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
  local cur = self.anim_sel and self.anims[self.anim_sel]
  local mx, my = x + w - 236, y + 4
  local ox, oy = x + w - 130, y + 4
  if narrow then
    if cur then mx, my = place(100) end
    ox, oy = place(120)
  end
  if cur and ui.button(cur.map and "On map: yes" or "On map: no", mx, my, 100, 24,
      { font = font, style = cur.map and "accent" or "normal",
        tip = "Plays by itself wherever its first frame is used as a map tile (water, lava, flowers...)" }) then
    cur.map = not cur.map or nil
    self.dirty = true
  end
  if ui.button(self.onion and "Onion skin: on" or "Onion skin: off", ox, oy, 120, 24,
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
  local pxs, pys = x + w - 240 - self.size * 2 - 12, y - 2
  if narrow then
    pxs, pys = place(self.size * 2)
    ry = math.max(ry, pys + self.size * 2 - 28)
  end
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, pw, ph, 2, 2), pxs, pys, 0, pv, pv)
  love.graphics.draw(self.image, love.graphics.newQuad(px0, py0, pw, ph, self.data:getWidth(),
    self.data:getHeight()), pxs, pys, 0, pv, pv)
  local call = (cw > 1 or chh > 1) and ('spr(anim("%s"), x, y, %d, %d)'):format(self.anim_sel, cw, chh)
    or ('spr(anim("%s"), x, y)'):format(self.anim_sel)

  -- the timeline: every frame in a row. Click one to edit it; + Frame adds the next one
  local ty = ry + 36
  local step = a.step or 1
  local th = math.min(40, math.max(24, h - (ty - y) - 40))
  local tx = x + 10
  for k = 0, a.frames - 1 do
    local n = a.start + k * step
    if tx + th > x + w - 90 then ui.text("…", tx, ty + th / 2 - 8, "faint", font); break end
    local fx0, fy0 = self:origin(n)
    local s = th / (self.size * math.max(cw, chh))
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, pw, ph, 2, 2), tx, ty, 0, s, s)
    love.graphics.draw(self.image, love.graphics.newQuad(fx0, fy0, pw, ph, self.data:getWidth(), self.data:getHeight()),
                       tx, ty, 0, s, s)
    local on_it = n == self.current
    ui.border(on_it and "accent" or "line", tx - 1, ty - 1, pw * s + 2, ph * s + 2)
    if frame == n then ui.rect("accent", tx, ty + ph * s + 3, pw * s, 2) end   -- the one playing now
    ui.tip(("Frame %d (sprite %d)"):format(k + 1, n), tx, ty, pw * s, ph * s)
    if ui.clicked(tx, ty, pw * s, ph * s) then self.current = n end
    tx = tx + pw * s + 6
  end
  if a.frames < 16 and ui.button("+ Frame", tx + 4, ty + th / 2 - 13, 70, 26, { font = font,
      tip = "Add a frame after the last one (it starts as a copy, so you only draw what changes)" }) then
    self:add_frame(a)
  end
  if ty + th + 26 < y + h then ui.text(call, x + 10, ty + th + 10, "faint", theme.font("mono", 12))
  else ui.tip("In your game: " .. call, x + 10, ty, w - 100, th) end
end

-- one more frame at the end of an animation, starting as a copy of the last frame (if that spot is empty)
function Sprite:add_frame(a)
  local step = a.step or 1
  local last, nxt = a.start + (a.frames - 1) * step, a.start + a.frames * step
  local cw, chh = a.w or 1, a.h or 1
  if nxt + (chh - 1) * self:cols() + (cw - 1) >= self:count() then return end
  self:push_undo()
  local empty = self:empty_cells()
  for dy = 0, chh - 1 do
    for dx = 0, cw - 1 do
      local from, to = last + dy * self:cols() + dx, nxt + dy * self:cols() + dx
      if empty[to] then
        local fx, fy = self:origin(from)
        local tx, ty = self:origin(to)
        self:ldata():paste(self:ldata(), tx, ty, fx, fy, self.size, self.size)
      end
    end
  end
  a.frames = a.frames + 1
  self.current = nxt
  self:refresh(true)
  self.dirty = true
end

-- selection ----------------------------------------------------------------------------
-- self.sel = { x0, y0, x1, y1 } (a box in the sprite). Moving it lifts those pixels into self.float
-- (they hover above the sprite) until you drop them with Enter, another tool or a click outside.
function Sprite:sel_box()
  local s = self.sel
  if not s then return nil end
  return math.min(s.x0, s.x1), math.min(s.y0, s.y1), math.abs(s.x1 - s.x0) + 1, math.abs(s.y1 - s.y0) + 1
end

-- copy pixels out of the active layer: { w, h, px = { [i] = {r,g,b,a} or false } }
function Sprite:grab(x, y, w, h)
  local px = {}
  for j = 0, h - 1 do
    for i = 0, w - 1 do
      local inside = x + i >= 0 and y + j >= 0 and x + i < self.size and y + j < self.size
      local r, g, b, a = 0, 0, 0, 0
      if inside then r, g, b, a = self:get(x + i, y + j) end
      px[j * w + i + 1] = a > 0.5 and { r, g, b, 1 } or false
    end
  end
  return { w = w, h = h, px = px }
end

function Sprite:lift()
  if self.float or not self.sel then return end
  local x, y, w, h = self:sel_box()
  self:push_undo()
  self.float = self:grab(x, y, w, h)
  self.float.x, self.float.y = x, y
  for j = 0, h - 1 do for i = 0, w - 1 do self:set(x + i, y + j, nil) end end
  self:refresh()
  self.dirty = true
end

-- put the hovering pixels down
function Sprite:drop()
  local f = self.float
  if not f then return end
  local ox, oy = self:origin()
  for j = 0, f.h - 1 do
    for i = 0, f.w - 1 do
      local c = f.px[j * f.w + i + 1]
      local x, y = f.x + i, f.y + j
      if c and x >= 0 and y >= 0 and x < self.size and y < self.size then
        self:ldata():setPixel(ox + x, oy + y, c[1], c[2], c[3], 1)
      end
    end
  end
  self.float = nil
  self.sel = nil
  self:refresh()
  self.dirty = true
end

function Sprite:flip_float(horizontal)
  local f = self.float
  local px = {}
  for j = 0, f.h - 1 do
    for i = 0, f.w - 1 do
      local si, sj = i, j
      if horizontal then si = f.w - 1 - i else sj = f.h - 1 - j end
      px[j * f.w + i + 1] = f.px[sj * f.w + si + 1]
    end
  end
  f.px = px
end

-- a quarter turn clockwise
function Sprite:turn_float()
  local f = self.float
  local px = {}
  for j = 0, f.w - 1 do           -- new height = old width
    for i = 0, f.h - 1 do         -- new width = old height
      px[j * f.h + i + 1] = f.px[(f.h - 1 - i) * f.w + j + 1]
    end
  end
  f.px, f.w, f.h = px, f.h, f.w
end

-- the select tool's mouse: drag a box; drag inside it to move the pixels
function Sprite:select_mouse(over, mx, my, cx, cy, canvas_px)
  local inside = function(x, y, w, h) return mx >= x and my >= y and mx < x + w and my < y + h end
  if over and ui.clicked(cx, cy, canvas_px, canvas_px) then
    local f = self.float
    local bx, by, bw, bh = self:sel_box()
    if f and inside(f.x, f.y, f.w, f.h) then
      self.moving = { dx = mx - f.x, dy = my - f.y }
    elseif self.sel and inside(bx, by, bw, bh) then
      self:lift()
      self.float_sprite = self.current
      self.moving = { dx = mx - self.float.x, dy = my - self.float.y }
    else
      self:drop()
      self.sel = { x0 = mx, y0 = my, x1 = mx, y1 = my }
      self.selecting = true
    end
  end
  if self.selecting then
    if ui.down then
      self.sel.x1 = math.max(0, math.min(self.size - 1, mx))
      self.sel.y1 = math.max(0, math.min(self.size - 1, my))
    else
      self.selecting = false
    end
  elseif self.moving then
    if ui.down and self.float then
      self.float.x, self.float.y = mx - self.moving.dx, my - self.moving.dy
      self.sel = { x0 = self.float.x, y0 = self.float.y, x1 = self.float.x + self.float.w - 1, y1 = self.float.y + self.float.h - 1 }
    else
      self.moving = nil
    end
  end
end

-- one dot of paint, with the brush size, mirror and dither settings
function Sprite:dab(px, py, c)
  local half = math.floor((self.brush - 1) / 2)
  for dy = 0, self.brush - 1 do
    for dx = 0, self.brush - 1 do
      local x, y = px - half + dx, py - half + dy
      if not self.dither or (x + y) % 2 == 0 then
        self:set(x, y, c)
        if self.mirror then self:set(self.size - 1 - x, y, c) end
      end
    end
  end
end

function Sprite:apply_point(px, py, first)
  local t = self.tool
  if t == "pencil" then self:dab(px, py, self.color); self:refresh(); self.dirty = true
  elseif t == "eraser" then self:dab(px, py, nil); self:refresh(); self.dirty = true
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
  local f = function(px, py)
    if not self.dither or (px + py) % 2 == 0 then
      self:set(px, py, self.color)
      if self.mirror then self:set(self.size - 1 - px, py, self.color) end
    end
  end
  if self.tool == "line" then line_points(s.x0, s.y0, mx, my, f)
  elseif self.tool == "rect" then rect_points(s.x0, s.y0, mx, my, f)
  elseif self.tool == "circle" then ellipse_points(s.x0, s.y0, mx, my, f)
  else return end
  self:refresh()
  self.dirty = true
end

return Sprite
