-- The sprite editor: draw sprites pixel by pixel, pick them from the sheet, set flags.
--
-- Tools (keys): B pencil, E eraser, G fill, L line, R rectangle, O circle, I eyedropper.
-- Left mouse draws, right mouse picks a colour. [ and ] change sprite.
-- Ctrl+C / Ctrl+V copy and paste a sprite, Ctrl+Z / Ctrl+Y undo and redo, H / V flip.

local ui = require("ui.ui")
local theme = require("ui.theme")
local Panel = require("ui.panel")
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
  self.flags, self.anims, self.sizes = assets.load_sprite_info(project.dir)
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
  if cell then
    x0, y0 = self:origin(cell)
    local bw, bh = self:block(cell)
    w, h = self.size * bw, self.size * bh
  end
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

-- big sprites: a sprite can be a block of w x h cells (1x1, 2x2, 4x4...). self.sizes[n] = { w, h } for the
-- block's top-left cell. The editor draws the whole block; spr(n, x, y) in a game draws it all too.
function Sprite:block(n)
  local b = self.sizes[n or self.current]
  if b then return b[1], b[2] end
  return 1, 1
end
function Sprite:ew() local w = self:block(); return w * self.size end
function Sprite:eh() local _, h = self:block(); return h * self.size end

-- which block a cell belongs to (its top-left cell), so clicking inside a big sprite picks all of it
function Sprite:owner(n)
  local cols = self:cols()
  for top, b in pairs(self.sizes) do
    local tx, ty = top % cols, math.floor(top / cols)
    local nx, ny = n % cols, math.floor(n / cols)
    if nx >= tx and nx < tx + b[1] and ny >= ty and ny < ty + b[2] then return top end
  end
  return n
end

-- make the current sprite w x h cells. Returns false (and why) if it would run off the sheet or onto
-- another big sprite.
-- moving to the sprite before / after this one (a big sprite counts as one)
function Sprite:step_sprite(dir)
  if dir > 0 then
    self.current = math.min(self:count() - 1, self.current + self:block())
  else
    self.current = self:owner(math.max(0, self.current - 1))
  end
end

function Sprite:set_block(w, h)
  local n = self.current
  local cols, rows = self:cols(), math.floor(self.data:getHeight() / self.size)
  local cx, cy = n % cols, math.floor(n / cols)
  if cx + w > cols or cy + h > rows then return false, "Too close to the edge of the sheet for that size" end
  for top in pairs(self.sizes) do
    if top ~= n then
      local b = self.sizes[top]
      local tx, ty = top % cols, math.floor(top / cols)
      if tx < cx + w and cx < tx + b[1] and ty < cy + h and cy < ty + b[2] then
        return false, "That would cover another big sprite (" .. top .. ")"
      end
    end
  end
  self.sizes[n] = (w > 1 or h > 1) and { w, h } or nil
  self.dirty = true
  return true
end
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
  assets.save_sprite_info(self.project.dir, self.flags, self.anims, { layers = layers_meta }, self.sizes)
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

-- a whole new set of colours (a preset, or nil for Kotatsu's own). Every pixel keeps its colour number,
-- so a red (8) pixel shows as the new colour 8.
function Sprite:apply_colors(colors)
  local old = {}
  for i = 0, palette.size - 1 do local c = palette.rgb[i]; old[i] = { c[1], c[2], c[3] } end
  palette.apply(colors)
  local new = palette.rgb
  local cache = {}
  local function remap(_, _, r, g, b, a)
    if a < 0.5 then return r, g, b, a end
    local key = math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5)
    local best = cache[key]
    if not best then
      local bd = math.huge
      best = 0
      for i = 0, palette.size - 1 do
        local c = old[i]
        local d = (c[1] - r) ^ 2 + (c[2] - g) ^ 2 + (c[3] - b) ^ 2
        if d < bd then best, bd = i, d end
      end
      cache[key] = best
    end
    local n = new[best]
    return n[1], n[2], n[3], a
  end
  for _, l in ipairs(self.layers) do l.data:mapPixel(remap) end
  self:refresh(true)
  self.project.data.colors = colors
  self.dirty = true
end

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
  if x < 0 or y < 0 or x >= self:ew() or y >= self:eh() then return end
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
    if px >= 0 and py >= 0 and px < self:ew() and py < self:eh() and not seen[key]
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
        if not bx then bx, by, bw, bh = 0, 0, self:ew(), self:eh() end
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
  if key:match("^[1-8]$") then self.brush = tonumber(key); return end
  if key == "u" then self:outline(); return end
  for _, t in ipairs(TOOLS) do if key == t.key then self.tool = t.id end end
  if key == "[" then self:step_sprite(-1) end
  if key == "]" then self:step_sprite(1) end
  if key == "h" or key == "v" then
    self:push_undo()
    local copy = {}
    local ew, eh = self:ew(), self:eh()
    for y = 0, eh - 1 do
      copy[y] = {}
      for x = 0, ew - 1 do copy[y][x] = { self:get(x, y) } end
    end
    local ox, oy = self:origin()
    for y = 0, eh - 1 do
      for x = 0, ew - 1 do
        local sx, sy = x, y
        if key == "h" then sx = ew - 1 - x else sy = eh - 1 - y end
        self:ldata():setPixel(ox + x, oy + y, unpack(copy[sy][sx]))
      end
    end
    self:refresh(); self.dirty = true
  end
  if key == "delete" then
    self:push_undo()
    for y = 0, self:eh() - 1 do for x = 0, self:ew() - 1 do self:set(x, y, nil) end end
    self:refresh(); self.dirty = true
  end
end

-- drawing --------------------------------------------------------------------------
function Sprite:draw(x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local font = theme.font("sans", 13)
  local f12 = theme.font("sans", 12)

  -- layout: tools | toolbar, canvas, frames, palette | the side panel (sheet, animations, layers)
  self.panel = self.panel or Panel.new("sprites", 300, 240)
  local pw = self.panel:width(w - 300)
  self.panel:draw(x + w - pw, y, pw, h, function(px, py, pww) return self:draw_panel(px, py, pww) end)
  local ww = w - pw

  -- tool buttons (just the names when space is tight; the keys are in the tips)
  local narrow = ww < 640
  local tools_x, tools_w = x + 12, narrow and 72 or 96
  local step = h < 460 and 31 or 34
  for i, t in ipairs(TOOLS) do
    local by = y + 12 + (i - 1) * step
    local active = self.tool == t.id
    if ui.button(narrow and t.label or (t.label .. "  " .. t.key:upper()), tools_x, by, tools_w, step - 4,
        { style = active and "accent" or "normal", font = theme.font(active and "bold" or "sans", 13), tip = t.tip }) then
      self.tool = t.id
    end
  end
  -- brush options
  local opt_y = y + 12 + #TOOLS * step + 6
  -- (the word "size" only when there's room; the tips say what the numbers are)
  local label_w = narrow and 0 or 28
  if not narrow then ui.text("size", tools_x, opt_y + 6, "faint", f12) end
  local bsz = math.floor((tools_w - label_w - 2) / 3)
  local bx0 = tools_x + label_w
  if ui.button("−", bx0, opt_y, bsz, 24, { font = f12, tip = "Smaller brush (keys 1 to 8 pick a size)" }) then
    self.brush = math.max(1, self.brush - 1)
  end
  ui.rect("bg", bx0 + bsz + 1, opt_y, bsz, 24, 4)
  ui.text(tostring(self.brush), bx0 + bsz + 1, opt_y + 5, "text", f12, "center", bsz)
  ui.tip(("The pencil and eraser are %d pixel%s wide"):format(self.brush, self.brush > 1 and "s" or ""), bx0 + bsz + 1, opt_y, bsz, 24)
  if ui.button("+", bx0 + 2 * (bsz + 1), opt_y, bsz, 24, { font = f12, tip = "Bigger brush (keys 1 to 8 pick a size)" }) then
    self.brush = math.min(8, self.brush + 1)
  end
  if ui.button("Mirror", tools_x, opt_y + 30, tools_w, 24, { font = f12, style = self.mirror and "accent" or "normal",
      tip = "Draw on one side and the other side copies it (great for faces and characters)" }) then
    self.mirror = not self.mirror
  end
  if ui.button("Dither", tools_x, opt_y + 58, tools_w, 24, { font = f12, style = self.dither and "accent" or "normal",
      tip = "Only paint every other pixel, in a checkerboard: good for shading and see-through looks" }) then
    self.dither = not self.dither
  end
  if ui.button("Outline", tools_x, opt_y + 86, tools_w, 24, { font = f12,
      tip = "Put an outline in the chosen colour round everything on this sprite (U)" }) then
    self:outline()
  end
  if opt_y + 138 < y + h then
    ui.text("ℹ keys", tools_x, opt_y + 120, "faint", f12)
    ui.tip("Shift+click: a straight line from your last dot\nShift with Line / Rect / Circle: straight, square, round\n" ..
           "H / V: flip  ·  T: turn (with a selection)\nDel: clear\n[ ]: previous / next sprite\n1 to 8: brush size  ·  U: outline\n" ..
           "Ctrl+C / X / V: copy, cut, paste\nCtrl+Z / Y: undo, redo\nRight-click: pick a colour", tools_x, opt_y + 116, 80, 22)
  end

  -- the work area: everything below is sized to fit it
  local area_x = tools_x + tools_w + 14
  local area_w = x + ww - area_x - 14
  local anim = self.anim_sel and self.anims[self.anim_sel]
  local sw = math.max(12, math.min(20, math.floor(area_w / 16)))
  local strip_h = anim and 48 or 0
  local below = (strip_h > 0 and strip_h + 10 or 0) + 10 + sw * 2 + 8 + (sw * 16 < 300 and 48 or 26)
  local top = y + 48
  -- (a big sprite shows its whole block of cells)
  local ew, eh = self:ew(), self:eh()
  local zoom = math.max(1, math.floor(math.min((area_w - 10) / ew, (y + h - 8 - below - top) / eh)))
  local canvas_px, canvas_ph = ew * zoom, eh * zoom
  local cx = area_x + math.floor((area_w - canvas_px) / 2)
  local cy = top

  -- the toolbar above the canvas
  local fl = ui.flow(area_x, y + 10, area_w, 28, 4)
  local tx0, ty0 = fl:place(font:getWidth("sprite 000 (4×4)") + 4)
  local bwl, bhl = self:block()
  ui.text(("sprite %d"):format(self.current) .. ((bwl > 1 or bhl > 1) and (" (%d×%d)"):format(bwl, bhl) or ""), tx0, ty0 + 6,
          "text", theme.font("bold", 13))
  local tbx, tby = fl:place(28)
  if ui.icon_button("left", tbx, tby, 28, 28, { tip = "Previous sprite ([)" }) then self:step_sprite(-1) end
  tbx, tby = fl:place(28)
  if ui.icon_button("right", tbx, tby, 28, 28, { tip = "Next sprite (])" }) then self:step_sprite(1) end
  fl:skip(8)
  local onion_label = (not narrow) and "Onion skin" or nil   -- (just the icon when space is tight)
  local ow = narrow and 30 or 112
  tbx, tby = fl:place(ow)
  if ui.icon_button("onion", tbx, tby, ow, 28, { label = onion_label, style = self.onion and "accent" or "ghost",
      tip = "Onion skin: see the sprite before this one, faintly, while you draw (for animating)" }) then
    self.onion = not self.onion
  end
  -- how big this sprite is, in cells (all sizes live on the same sheet)
  fl:skip(8)
  local bw0, bh0 = self:block()
  for _, sz in ipairs({ 1, 2, 4 }) do
    local label = sz .. "×" .. sz
    local sw2 = theme.font("sans", 12):getWidth(label) + 16
    tbx, tby = fl:place(sw2)
    if ui.button(label, tbx, tby, sw2, 28, { font = theme.font("sans", 12), style = (bw0 == sz and bh0 == sz) and "accent" or "ghost",
        tip = ("Make this sprite %d x %d cells (%d x %d pixels). spr(%d, x, y) draws all of it."):format(sz, sz,
          sz * self.size, sz * self.size, self.current) }) then
      local ok, why = self:set_block(sz, sz)
      self.size_note = (not ok) and why or nil
    end
  end
  if self.size_note then fl:text(self.size_note, theme.font("sans", 12), "bad") end
  if self.mirror then
    -- a faint line down the middle of the canvas shows the mirror
    theme.set(theme.a("accent", 0.5))
    love.graphics.rectangle("fill", cx + canvas_px / 2 - 1, cy, 2, canvas_ph)
  end

  -- the big canvas
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, ew, eh, 2, 2), cx, cy, 0, zoom, zoom)
  if self.onion and self.current > 0 then
    -- onion skin: the previous sprite, faint, underneath
    local px0, py0 = self:origin(self.current - 1)
    love.graphics.setColor(1, 1, 1, 0.3)
    love.graphics.draw(self.image, love.graphics.newQuad(px0, py0, ew, eh, self.data:getWidth(),
      self.data:getHeight()), cx, cy, 0, zoom, zoom)
    love.graphics.setColor(1, 1, 1, 1)
  end
  local ox, oy = self:origin()
  local q = love.graphics.newQuad(ox, oy, ew, eh, self.data:getWidth(), self.data:getHeight())
  love.graphics.draw(self.image, q, cx, cy, 0, zoom, zoom)
  -- grid
  theme.set(theme.a("text", 0.07))
  for i = 1, ew - 1 do love.graphics.rectangle("fill", cx + i * zoom, cy, 1, canvas_ph) end
  for i = 1, eh - 1 do love.graphics.rectangle("fill", cx, cy + i * zoom, canvas_px, 1) end
  -- in a big sprite, the edges between its cells are a little stronger
  if ew > self.size or eh > self.size then
    theme.set(theme.a("text", 0.18))
    for i = self.size, ew - 1, self.size do love.graphics.rectangle("fill", cx + i * zoom, cy, 1, canvas_ph) end
    for i = self.size, eh - 1, self.size do love.graphics.rectangle("fill", cx, cy + i * zoom, canvas_px, 1) end
  end
  ui.border("line", cx - 1, cy - 1, canvas_px + 2, canvas_ph + 2)
  -- hovering pixels (being moved) and the selection box (marching dashes)
  if self.float then
    local f = self.float
    for j = 0, f.h - 1 do
      for i = 0, f.w - 1 do
        local c = f.px[j * f.w + i + 1]
        local fx2, fy2 = f.x + i, f.y + j
        if c and fx2 >= 0 and fy2 >= 0 and fx2 < ew and fy2 < eh then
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
  local over = ui.inside(cx, cy, canvas_px, canvas_ph) and not (pr and ui.inside(pr[1], pr[2], pr[3], pr[4]))
  local mx = math.floor((ui.mx - cx) / zoom)
  local my = math.floor((ui.my - cy) / zoom)
  local rdown = love.mouse.isDown(2)
  -- hovering pixels are put down when you change tool or sprite
  if self.float and (self.tool ~= "select" or self.float_sprite ~= self.current) then self:drop() end
  if self.sel and self.tool ~= "select" then self.sel = nil end
  if self.tool == "select" then
    self:select_mouse(over, mx, my, cx, cy, canvas_px, canvas_ph)
  elseif over and ui.clicked(cx, cy, canvas_px, canvas_ph) then
    local lp = self.last_point
    local joined = ui.shift() and lp and lp.sprite == self.current and (self.tool == "pencil" or self.tool == "eraser")
    self.stroke = { x0 = mx, y0 = my, lx = mx, ly = my }
    if self.tool ~= "picker" then self:push_undo() end
    if joined then
      line_points(lp.x, lp.y, mx, my, function(px, py) self:apply_point(px, py) end)   -- (Shift+click: a straight line)
    else
      self:apply_point(mx, my, true)
    end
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
      if self.tool == "pencil" or self.tool == "eraser" then
        self.last_point = { x = self.stroke.lx, y = self.stroke.ly, sprite = self.current }
      end
      self:finish_stroke(self:constrain(mx, my))
      self.stroke = nil
    end
  end
  -- Shift held: show the straight line a Shift+click would draw
  local lp = self.last_point
  if over and not self.stroke and ui.shift() and lp and lp.sprite == self.current
      and (self.tool == "pencil" or self.tool == "eraser") then
    theme.set(self.tool == "eraser" and theme.a("text", 0.35) or palette.color(self.color))
    line_points(lp.x, lp.y, mx, my, function(px, py)
      if px >= 0 and py >= 0 and px < ew and py < eh then love.graphics.rectangle("fill", cx + px * zoom, cy + py * zoom, zoom, zoom) end
    end)
  end
  -- shape preview
  if self.stroke and (self.tool == "line" or self.tool == "rect" or self.tool == "circle") then
    theme.set(palette.color(self.color))
    local f = function(px, py)
      if px >= 0 and py >= 0 and px < ew and py < eh then
        love.graphics.rectangle("fill", cx + px * zoom, cy + py * zoom, zoom, zoom)
      end
    end
    local s = self.stroke
    local ex, ey = self:constrain(mx, my)
    if self.tool == "line" then line_points(s.x0, s.y0, ex, ey, f)
    elseif self.tool == "rect" then rect_points(s.x0, s.y0, ex, ey, f)
    else ellipse_points(s.x0, s.y0, ex, ey, f) end
  end
  if over then
    ui.border(theme.a("text", 0.6), cx + mx * zoom, cy + my * zoom, zoom, zoom)
    ui.text(("x %d  y %d"):format(mx, my), area_x, ty0 + 6, "faint", font, "right", area_w)
  end

  -- the frames of the chosen animation, under the canvas
  local next_y = cy + canvas_ph + 10
  if anim then
    self:draw_strip(anim, area_x, next_y, area_w, strip_h)
    next_y = next_y + strip_h + 10
  end

  -- palette
  local pal_y = next_y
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

  -- the colour's number and the sprite's flags, under the palette (they wrap when space is tight)
  local il = ui.flow(pal_x, pal_y + sw * 2 + 8, math.max(sw * 16, 200), 20, 6)
  local cxp, cyp = il:place(font:getWidth("colour 00") + 10)
  ui.text("colour " .. self.color, cxp, cyp + 2, "dim", font)
  local fx, fy = il:place(font:getWidth("flags") + 6 + 8 * 20)
  ui.text("flags", fx, fy + 2, "dim", font)
  fx = fx + font:getWidth("flags") + 6
  local bits = self.flags[self.current] or 0
  for f = 0, 7 do
    local on = math.floor(bits / 2 ^ f) % 2 == 1
    local fbx = fx + f * 20
    if on then theme.set(palette.color(FLAG_COLORS[f + 1])) else theme.set("panel2") end
    love.graphics.circle("fill", fbx + 8, fy + 10, 7)
    ui.tip("Flag " .. f .. (f == 0 and ": often means 'solid' (walls)" or "") .. ". Your code reads it with fget(n, " .. f .. ").", fbx, fy + 2, 16, 16)
    if ui.clicked(fbx, fy + 2, 16, 16) then
      self:push_undo()
      self.flags[self.current] = on and bits - 2 ^ f or bits + 2 ^ f
      self.dirty = true
    end
  end
  if self.colour_edit then self:draw_colour_editor(pal_x, pal_y + sw * 2 + 4) end
end

-- the side panel: the sheet, the animations and the layers, each a section you can fold
function Sprite:draw_panel(x, y, w)
  local panel = self.panel
  local open
  open, y = panel:section("sheet", "Sheet", x, y, panel.first_row_w,
    { right = ("%d / %d"):format(self.current, self:count() - 1) })
  if open then y = y + self:draw_sheet(x, y, w) + 12 end
  local n = 0
  for _ in pairs(self.anims) do n = n + 1 end
  open, y = panel:section("anims", "Animations", x, y, w, { right = n > 0 and tostring(n) or nil })
  if open then y = y + self:draw_anim_list(x, y, w) + 12 end
  open, y = panel:section("layers", "Layers", x, y, w, { right = #self.layers > 1 and tostring(#self.layers) or nil })
  if open then y = y + self:draw_layers(x, y, w) + 12 end
  return y
end

-- the whole sprite sheet, as big as fits. Click a sprite to edit it.
function Sprite:draw_sheet(x, y, w)
  local sheet_w, sheet_h = self.data:getWidth(), self.data:getHeight()
  local scale = math.min(w / sheet_w, 2)
  if scale >= 1 then scale = math.floor(scale) end
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, sheet_w, sheet_h, 2, 2), x, y, 0, scale, scale)
  love.graphics.draw(self.image, x, y, 0, scale, scale)
  theme.set(theme.a("text", 0.05))
  local cell = self.size * scale
  for i = 1, self:cols() - 1 do
    love.graphics.rectangle("fill", x + i * cell, y, 1, sheet_h * scale)
    love.graphics.rectangle("fill", x, y + i * cell, sheet_w * scale, 1)
  end
  -- big sprites get a frame around their whole block
  for top, b in pairs(self.sizes) do
    local bx0, by0 = self:origin(top)
    ui.border(theme.a("dim", 0.7), x + bx0 * scale, y + by0 * scale, cell * b[1], cell * b[2])
  end
  local sx0, sy0 = self:origin()
  local cbw, cbh = self:block()
  ui.border("accent", x + sx0 * scale - 1, y + sy0 * scale - 1, cell * cbw + 2, cell * cbh + 2)
  ui.tip("The sprite sheet: click a sprite to edit it. Sprite 0 is the empty map tile.\n" ..
         "Drop .aseprite or .png files on the window to import them.", x, y, sheet_w * scale, sheet_h * scale)
  if ui.clicked(x, y, sheet_w * scale, sheet_h * scale) then
    local col = math.floor((ui.mx - x) / cell)
    local row = math.floor((ui.my - y) / cell)
    self.current = self:owner(math.max(0, math.min(self:count() - 1, row * self:cols() + col)))
  end
  return sheet_h * scale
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
-- layers, top one first (like Aseprite). Returns the height used.
function Sprite:draw_layers(x, y, w)
  local f = theme.font("sans", 12)
  local y0 = y
  -- the layer buttons, in a row
  local bx = x
  local function icon(name, tip, enabled)
    local hit = ui.icon_button(name, bx, y, 30, 26, { tip = tip, style = "normal", dim = enabled == false })
    bx = bx + 34
    return hit and enabled ~= false
  end
  if icon("plus", "Add a layer above this one") then self:add_layer() end
  if icon("trash", "Delete this layer", #self.layers > 1) then self:delete_layer() end
  if icon("up", "Move this layer up", self.layer < #self.layers) then self:move_layer(1) end
  if icon("down", "Move this layer down", self.layer > 1) then self:move_layer(-1) end
  if icon("layers", "Merge all layers into one", #self.layers > 1) then self:merge_layers() end
  y = y + 34
  for i = #self.layers, 1, -1 do
    local l = self.layers[i]
    local active = i == self.layer
    if active then ui.rect("hover", x, y, w, 26, 4) end
    if ui.icon_button("eye", x + 2, y + 1, 26, 24, { dim = not l.visible,
        tip = l.visible and "Hide this layer" or "Show this layer" }) then
      l.visible = not l.visible
      self:compose(); self:refresh_image(); self.dirty = true
    end
    ui.text(theme.fit(l.name, f, w - 40), x + 34, y + 6, active and "text" or (l.visible and "dim" or "faint"), f)
    if ui.clicked(x + 30, y, w - 30, 26) then self.layer = i end
    y = y + 28
  end
  if #self.layers == 1 then
    ui.text("+ adds a layer: outline on one, colours on another", x, y + 2, "faint", f, "left", w)
    local _, lines = f:getWrap("+ adds a layer: outline on one, colours on another", w)
    y = y + #lines * f:getHeight() + 6
  end
  return y - y0
end

-- which sprite an animation shows right now
local function frame_now(a)
  return a.start + (math.floor(love.timer.getTime() * 60 / a.speed) % a.frames) * (a.step or 1)
end

-- one sprite (or a w x h block of them) drawn small, with the see-through checker behind
function Sprite:draw_cells(n, cw, chh, x, y, size)
  local px0, py0 = self:origin(n)
  local pw, ph = self.size * cw, self.size * chh
  local s = size / math.max(pw, ph)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.checker, love.graphics.newQuad(0, 0, pw, ph, 2, 2), x, y, 0, s, s)
  love.graphics.draw(self.image, love.graphics.newQuad(px0, py0, pw, ph, self.data:getWidth(), self.data:getHeight()),
                     x, y, 0, s, s)
  return pw * s, ph * s
end

-- animations: a list (with a little moving preview of each), and the chosen one's settings below it.
-- It looks the same with 2 animations or 200. Returns the height used.
function Sprite:draw_anim_list(x, y, w)
  local font, f12 = theme.font("sans", 13), theme.font("sans", 12)
  local y0 = y
  local names = {}
  for name in pairs(self.anims) do names[#names + 1] = name end
  table.sort(names)
  -- lots of them? a search box
  if #names > 6 then
    self.anim_search = self.anim_search or { text = "" }
    ui.textbox(self.anim_search, x, y, w, 28, "find an animation…")
    y = y + 34
    local q = self.anim_search.text:lower()
    if q ~= "" then
      local keep = {}
      for _, n in ipairs(names) do if n:lower():find(q, 1, true) then keep[#keep + 1] = n end end
      names = keep
    end
  end
  for _, name in ipairs(names) do
    local a = self.anims[name]
    local sel = self.anim_sel == name
    local hover = ui.inside(x, y, w, 32)
    if sel or hover then ui.rect(sel and "panel2" or "hover", x, y, w, 32, 6) end
    if sel then ui.rect("accent", x, y + 4, 3, 24, 2) end
    self:draw_cells(frame_now(a), a.w or 1, a.h or 1, x + 8, y + 4, 24)
    local info = a.frames .. (a.frames == 1 and " frame" or " frames") .. (a.map and " · map" or "")
    ui.text(info, x, y + 9, "faint", f12, "right", w - 8)
    ui.text(theme.fit(name, font, w - 52 - f12:getWidth(info) - 12), x + 40, y + 8, sel and "text" or "dim", font)
    if ui.clicked(x, y, w, 32) then
      self.anim_sel = name
      self.anim_name = { text = name }
      self.current = a.start
    end
    y = y + 34
  end
  if #names == 0 and next(self.anims) then
    ui.text("No animation has that name.", x + 4, y + 4, "faint", f12)
    y = y + 26
  end
  if ui.icon_button("plus", x, y, w, 28, { label = "New animation", style = "normal",
      tip = "Starts at the sprite you're drawing. Draw the next frames in the sprites to its right." }) then
    local n = 1
    while self.anims["anim" .. n] do n = n + 1 end
    local name = "anim" .. n
    local bw, bh = self:block()
    self.anims[name] = { start = self.current, frames = 2, speed = 8,
      -- (a big sprite: each frame is the next block along)
      w = bw > 1 and bw or nil, h = bh > 1 and bh or nil, step = bw > 1 and bw or nil }
    self.anim_sel, self.anim_name = name, { text = name }
    self.dirty = true
  end
  y = y + 34

  -- the chosen animation's settings
  local a = self.anim_sel and self.anims[self.anim_sel]
  if not a then
    if not next(self.anims) then
      ui.text("An animation is a few sprites in a row, played one after another.", x, y, "faint", f12, "left", w)
      local _, lines = f12:getWrap("An animation is a few sprites in a row, played one after another.", w)
      y = y + #lines * f12:getHeight() + 6
    end
    return y - y0
  end
  y = y + 4
  ui.rect("line", x, y, w, 1)
  y = y + 10
  ui.textbox(self.anim_name, x, y, w - 36, 28, "name")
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
  if ui.icon_button("trash", x + w - 30, y, 30, 28, { style = "normal", tip = "Delete this animation (the sprites stay)" }) then
    self.anims[self.anim_sel] = nil
    self.anim_sel = next(self.anims)
    self.anim_name = { text = self.anim_sel or "" }
    self.dirty = true
    return y + 34 - y0
  end
  y = y + 36
  local fl = ui.flow(x, y, w, 28, 6)
  local bx, by = fl:place(90)
  if ui.button("Start here", bx, by, 90, 28, { font = f12, tip = "This animation starts at the sprite you're drawing" }) then
    a.start = self.current; self.dirty = true
  end
  fl:text("from " .. a.start, f12, "faint")
  fl:newline()
  local function stepper(label, value, lo, hi, set, tip)
    local sx, sy = fl:place(f12:getWidth(label) + 6 + 82)
    ui.text(label, sx, sy + 6, "dim", f12)
    ui.tip(tip, sx, sy, f12:getWidth(label), 28)
    sx = sx + f12:getWidth(label) + 6
    if ui.button("-", sx, sy, 24, 28, { font = f12 }) then set(math.max(lo, value - 1)); self.dirty = true end
    ui.text(tostring(value), sx + 24, sy + 6, "text", f12, "center", 34)
    if ui.button("+", sx + 58, sy, 24, 28, { font = f12 }) then set(math.min(hi, value + 1)); self.dirty = true end
  end
  stepper("frames", a.frames, 1, 16, function(v) a.frames = v end, "How many sprites in a row it plays")
  stepper("speed", a.speed, 1, 60, function(v) a.speed = v end, "Game frames per picture: smaller is faster")
  fl:newline()
  bx, by = fl:place(w)
  if ui.button(a.map and "Plays on the map: yes" or "Plays on the map: no", bx, by, w, 28,
      { font = f12, style = a.map and "accent" or "normal",
        tip = "Plays by itself wherever its first frame is used as a map tile (water, lava, flowers...)" }) then
    a.map = not a.map or nil
    self.dirty = true
  end
  y = fl:bottom() + 8
  local cw, chh = a.w or 1, a.h or 1
  local call = (cw > 1 or chh > 1) and ('spr(anim("%s"), x, y, %d, %d)'):format(self.anim_sel, cw, chh)
    or ('spr(anim("%s"), x, y)'):format(self.anim_sel)
  local mono = theme.font("mono", 12)
  ui.text(theme.fit(call, mono, w), x, y, "faint", mono)
  ui.tip("In your game: " .. call, x, y, w, 16)
  return y + 20 - y0
end

-- the frames of the chosen animation in a row, under the canvas. Click one to draw it; + adds the next.
function Sprite:draw_strip(a, x, y, w, h)
  local f12 = theme.font("sans", 12)
  local cw, chh = a.w or 1, a.h or 1
  local th = h - 10
  local playing = frame_now(a)
  local label = self.anim_sel
  ui.text(theme.fit(label, f12, 80), x, y + (th - f12:getHeight()) / 2, "dim", f12)
  local tx = x + math.min(90, f12:getWidth(label) + 12)
  local step = a.step or 1
  for k = 0, a.frames - 1 do
    local n = a.start + k * step
    local fw = th * math.max(cw / chh, 1)
    if tx + fw > x + w - 40 then ui.text("…", tx, y + th / 2 - 8, "faint", f12); tx = tx + 16; break end
    local pw, ph = self:draw_cells(n, cw, chh, tx, y, th)
    ui.border(n == self.current and "accent" or "line", tx - 1, y - 1, pw + 2, ph + 2)
    if playing == n then ui.rect("accent", tx, y + ph + 3, pw, 2) end   -- the one playing now
    ui.tip(("Frame %d (sprite %d)"):format(k + 1, n), tx, y, pw, ph)
    if ui.clicked(tx, y, pw, ph) then self.current = n end
    tx = tx + pw + 6
  end
  if a.frames < 16 and ui.icon_button("plus", tx + 2, y + (th - 28) / 2, 30, 28, { style = "normal",
      tip = "Add a frame after the last one (it starts as a copy, so you only draw what changes)" }) then
    self:add_frame(a)
  end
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
      local inside = x + i >= 0 and y + j >= 0 and x + i < self:ew() and y + j < self:eh()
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
      if c and x >= 0 and y >= 0 and x < self:ew() and y < self:eh() then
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
function Sprite:select_mouse(over, mx, my, cx, cy, canvas_px, canvas_ph)
  local inside = function(x, y, w, h) return mx >= x and my >= y and mx < x + w and my < y + h end
  if over and ui.clicked(cx, cy, canvas_px, canvas_ph or canvas_px) then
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
      self.sel.x1 = math.max(0, math.min(self:ew() - 1, mx))
      self.sel.y1 = math.max(0, math.min(self:eh() - 1, my))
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
  local mid, r2 = (self.brush - 1) / 2, (self.brush / 2) ^ 2
  for dy = 0, self.brush - 1 do
    for dx = 0, self.brush - 1 do
      local x, y = px - half + dx, py - half + dy
      local round = self.brush < 4 or (dx - mid) ^ 2 + (dy - mid) ^ 2 <= r2     -- (big brushes are round)
      if round and (not self.dither or (x + y) % 2 == 0) then
        self:set(x, y, c)
        if self.mirror then self:set(self:ew() - 1 - x, y, c) end
      end
    end
  end
end

function Sprite:apply_point(px, py, first)
  local t = self.tool
  if t == "pencil" then self:dab(px, py, self.color); self:refresh(); self.dirty = true
  elseif t == "eraser" then self:dab(px, py, nil); self:refresh(); self.dirty = true
  elseif t == "fill" and first then
    if px >= 0 and py >= 0 and px < self:ew() and py < self:eh() then
      self:flood(px, py, self.color); self:refresh(); self.dirty = true
    end
  elseif t == "picker" and first then
    self.color = self:index_at(px, py) or self.color
  end
end

-- with Shift held, shapes snap: lines to flat, upright or diagonal, boxes and circles to squares
function Sprite:constrain(mx, my)
  local s = self.stroke
  if not (s and ui.shift()) then return mx, my end
  local dx, dy = mx - s.x0, my - s.y0
  local t = self.tool
  if t == "rect" or t == "circle" then
    local d = math.max(math.abs(dx), math.abs(dy))
    return s.x0 + (dx < 0 and -d or d), s.y0 + (dy < 0 and -d or d)
  elseif t == "line" then
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax > ay * 2 then return mx, s.y0
    elseif ay > ax * 2 then return s.x0, my end
    local d = math.max(ax, ay)
    return s.x0 + (dx < 0 and -d or d), s.y0 + (dy < 0 and -d or d)
  end
  return mx, my
end

-- an outline in the chosen colour round everything drawn on this sprite (every see-through pixel that
-- touches a drawn one, up, down, left or right)
function Sprite:outline()
  local ew, eh = self:ew(), self:eh()
  local edge = {}
  for y = 0, eh - 1 do
    for x = 0, ew - 1 do
      local _, _, _, a = self:get(x, y)
      if a < 0.5 then
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local nx, ny = x + d[1], y + d[2]
          if nx >= 0 and ny >= 0 and nx < ew and ny < eh then
            local _, _, _, na = self:get(nx, ny)
            if na >= 0.5 then edge[#edge + 1] = { x, y }; break end
          end
        end
      end
    end
  end
  if #edge == 0 then return 0 end
  self:push_undo()
  for _, e in ipairs(edge) do self:set(e[1], e[2], self.color) end
  self:refresh()
  self.dirty = true
  return #edge
end

function Sprite:finish_stroke(mx, my)
  local s = self.stroke
  local f = function(px, py)
    if not self.dither or (px + py) % 2 == 0 then
      self:set(px, py, self.color)
      if self.mirror then self:set(self:ew() - 1 - px, py, self.color) end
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
