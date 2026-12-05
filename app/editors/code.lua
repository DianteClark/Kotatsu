-- The code editor: a small, comfy text editor for main.lua.
--
-- Keys: arrows / Home / End / PgUp / PgDn move (hold Shift to select), Ctrl+A select all,
-- Ctrl+C / X / V copy cut paste, Ctrl+Z / Y undo redo, Ctrl+D duplicate line,
-- Ctrl+/ comment or uncomment, Tab / Shift+Tab indent, Ctrl+S save.

local ui = require("ui.ui")
local theme = require("ui.theme")
local lexer = require("runtime.lexer")

local Code = {}
Code.__index = Code

local INDENT = "  "
local LINE_H = 21
local GUTTER = 58

local API = {}
for w in ([[cls pset line rect rectfill circ circfill print spr sspr map mget mset fget fset btn btnp key
  mouse camera clip color font text_width time t flr ceil abs sqrt min max mid sgn sin cos atan2 rnd
  srand add del deli count all foreach sub chr ord split tostr tonum store fetch sfx music printh]]):gmatch("%S+") do
  API[w] = true
end

function Code.new(path)
  local self = setmetatable({ path = path }, Code)
  self:load()
  return self
end

-- file -------------------------------------------------------------------------
function Code:load()
  local text = love.filesystem.read(self.path) or ""
  self:set_text(text)
  local info = love.filesystem.getInfo(self.path)
  self.modtime = info and info.modtime or 0
  self.dirty = false
  self.undo, self.redo = {}, {}
  self.cx, self.cy = 0, 1
  self.ax, self.ay = nil, nil
  self.scroll_y, self.scroll_x = 0, 0
end

function Code:set_text(text)
  self.lines = {}
  for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do
    self.lines[#self.lines + 1] = (line:gsub("\t", INDENT))
  end
  if #self.lines == 0 then self.lines = { "" } end
  self:rehighlight()
end

function Code:text() return table.concat(self.lines, "\n") end

function Code:save()
  if not self.dirty then return false end
  love.filesystem.write(self.path, self:text())
  local info = love.filesystem.getInfo(self.path)
  self.modtime = info and info.modtime or 0
  self.dirty = false
  return true
end

-- if the file was changed outside Kotatsu and we have no unsaved edits, reload it
function Code:check_external()
  local info = love.filesystem.getInfo(self.path)
  if info and info.modtime ~= self.modtime then
    if self.dirty then
      self.modtime = info.modtime
      return "conflict"
    end
    local cx, cy, sy = self.cx, self.cy, self.scroll_y
    self:load()
    self.cy = math.min(cy, #self.lines)
    self.cx = math.min(cx, #self.lines[self.cy])
    self.scroll_y = sy
    return "reloaded"
  end
end

-- syntax colours -------------------------------------------------------------------
function Code:rehighlight()
  local lines = { {} }
  local tokens = lexer.tokenize(table.concat(self.lines, "\n"))
  for i, t in ipairs(tokens) do
    local color = "text"
    if t.type == "keyword" then color = "kw"
    elseif t.type == "string" then color = "str"
    elseif t.type == "number" then color = "num"
    elseif t.type == "comment" then color = "com"
    elseif t.type == "op" then color = "op"
    elseif t.type == "name" then
      local nxt = tokens[i + 1]
      if API[t.text] or (nxt and nxt.text == "(") or t.text:match("^_") then color = "fn" end
    end
    local first = true
    for piece in (t.text .. "\n"):gmatch("(.-)\n") do
      if not first then lines[#lines + 1] = {} end
      first = false
      if piece ~= "" then local l = lines[#lines]; l[#l + 1] = { piece, color } end
    end
  end
  self.colored = lines
end

-- editing helpers ------------------------------------------------------------------
function Code:snapshot()
  local lines = {}
  for i = 1, #self.lines do lines[i] = self.lines[i] end
  return { lines = lines, cx = self.cx, cy = self.cy }
end

-- remember the state before an edit; typing in a burst counts as one undo step
function Code:push_undo(kind)
  local now = love.timer.getTime()
  if kind == "type" and self.last_kind == "type" and now - (self.last_time or 0) < 1 then
    self.last_time = now
    return
  end
  self.undo[#self.undo + 1] = self:snapshot()
  if #self.undo > 300 then table.remove(self.undo, 1) end
  self.redo = {}
  self.last_kind, self.last_time = kind, now
end

function Code:changed()
  self.dirty = true
  self:rehighlight()
  self.keep_visible = true
end

function Code:has_selection()
  return self.ay and (self.ay ~= self.cy or self.ax ~= self.cx)
end

-- selection as (y1, x1, y2, x2) in document order
function Code:sel_range()
  local y1, x1, y2, x2 = self.ay, self.ax, self.cy, self.cx
  if y1 > y2 or (y1 == y2 and x1 > x2) then y1, x1, y2, x2 = y2, x2, y1, x1 end
  return y1, x1, y2, x2
end

function Code:selected_text()
  if not self:has_selection() then return "" end
  local y1, x1, y2, x2 = self:sel_range()
  if y1 == y2 then return self.lines[y1]:sub(x1 + 1, x2) end
  local out = { self.lines[y1]:sub(x1 + 1) }
  for y = y1 + 1, y2 - 1 do out[#out + 1] = self.lines[y] end
  out[#out + 1] = self.lines[y2]:sub(1, x2)
  return table.concat(out, "\n")
end

function Code:delete_selection()
  if not self:has_selection() then self.ax, self.ay = nil, nil; return false end
  local y1, x1, y2, x2 = self:sel_range()
  local merged = self.lines[y1]:sub(1, x1) .. self.lines[y2]:sub(x2 + 1)
  for _ = y1 + 1, y2 do table.remove(self.lines, y1 + 1) end
  self.lines[y1] = merged
  self.cx, self.cy = x1, y1
  self.ax, self.ay = nil, nil
  return true
end

function Code:insert(text)
  self:delete_selection()
  text = text:gsub("\r\n", "\n"):gsub("\t", INDENT)
  local line = self.lines[self.cy]
  local before, after = line:sub(1, self.cx), line:sub(self.cx + 1)
  local parts = {}
  for p in (text .. "\n"):gmatch("(.-)\n") do parts[#parts + 1] = p end
  if #parts == 1 then
    self.lines[self.cy] = before .. text .. after
    self.cx = self.cx + #text
  else
    self.lines[self.cy] = before .. parts[1]
    for i = 2, #parts do table.insert(self.lines, self.cy + i - 1, parts[i]) end
    self.cy = self.cy + #parts - 1
    self.cx = #parts[#parts]
    self.lines[self.cy] = self.lines[self.cy] .. after
  end
end

local function is_cont(b) return b and b >= 128 and b < 192 end   -- UTF-8 continuation byte

function Code:move_left()
  if self.cx > 0 then
    repeat self.cx = self.cx - 1 until self.cx == 0 or not is_cont(self.lines[self.cy]:byte(self.cx + 1))
  elseif self.cy > 1 then
    self.cy = self.cy - 1; self.cx = #self.lines[self.cy]
  end
end

function Code:move_right()
  local line = self.lines[self.cy]
  if self.cx < #line then
    repeat self.cx = self.cx + 1 until self.cx >= #line or not is_cont(line:byte(self.cx + 1))
  elseif self.cy < #self.lines then
    self.cy = self.cy + 1; self.cx = 0
  end
end

-- keyboard ------------------------------------------------------------------------
function Code:textinput(t)
  self:push_undo("type")
  self:insert(t)
  self:changed()
end

local OPENERS = { "then%s*$", "do%s*$", "else%s*$", "function[^%)]*%)%s*$", "{%s*$", "repeat%s*$" }

function Code:keypressed(key)
  local ctrl = ui.ctrl()
  local shift = ui.shift()
  local moving = { left = 1, right = 1, up = 1, down = 1, home = 1, ["end"] = 1, pageup = 1, pagedown = 1 }

  if moving[key] then
    if shift and not self.ay then self.ax, self.ay = self.cx, self.cy end
    if not shift then
      if self:has_selection() and (key == "left" or key == "right") then
        local y1, x1, y2, x2 = self:sel_range()
        if key == "left" then self.cx, self.cy = x1, y1 else self.cx, self.cy = x2, y2 end
        self.ax, self.ay = nil, nil
        self.keep_visible = true
        return
      end
      self.ax, self.ay = nil, nil
    end
    local page = math.max(1, math.floor((self.view_h or 400) / LINE_H) - 2)
    local vertical = key == "up" or key == "down" or key == "pageup" or key == "pagedown"
    if vertical and not self.want_x then self.want_x = self.cx end
    if key == "left" then self:move_left()
    elseif key == "right" then self:move_right()
    elseif key == "up" then self.cy = math.max(1, self.cy - 1)
    elseif key == "down" then self.cy = math.min(#self.lines, self.cy + 1)
    elseif key == "pageup" then self.cy = math.max(1, self.cy - page)
    elseif key == "pagedown" then self.cy = math.min(#self.lines, self.cy + page)
    elseif key == "home" then
      if ctrl then self.cy = 1; self.cx = 0
      else
        local indent = #(self.lines[self.cy]:match("^%s*"))
        self.cx = (self.cx == indent) and 0 or indent
      end
    elseif key == "end" then
      if ctrl then self.cy = #self.lines end
      self.cx = #self.lines[self.cy]
    end
    if vertical then self.cx = math.min(self.want_x, #self.lines[self.cy]) else self.want_x = nil end
    self.keep_visible = true
    return
  end
  self.want_x = nil

  if ctrl then
    if key == "a" then
      self.ay, self.ax = 1, 0
      self.cy = #self.lines; self.cx = #self.lines[self.cy]
    elseif key == "c" or key == "x" then
      local text = self:selected_text()
      if text == "" then text = self.lines[self.cy] .. "\n" end      -- no selection: whole line
      love.system.setClipboardText(text)
      if key == "x" then
        self:push_undo("cut")
        if self:has_selection() then self:delete_selection()
        else
          table.remove(self.lines, self.cy)
          if #self.lines == 0 then self.lines = { "" } end
          self.cy = math.min(self.cy, #self.lines); self.cx = 0
        end
        self:changed()
      end
    elseif key == "v" then
      local text = love.system.getClipboardText() or ""
      if text ~= "" then self:push_undo("paste"); self:insert(text); self:changed() end
    elseif key == "z" and not shift then self:undo_step()
    elseif key == "y" or (key == "z" and shift) then self:redo_step()
    elseif key == "d" then
      self:push_undo("dup")
      table.insert(self.lines, self.cy + 1, self.lines[self.cy])
      self.cy = self.cy + 1
      self:changed()
    elseif key == "/" or key == "kp/" then
      self:toggle_comment()
    end
    return
  end

  if key == "backspace" then
    self:push_undo("delete")
    if not self:delete_selection() then
      local line = self.lines[self.cy]
      local before = line:sub(1, self.cx)
      if self.cx > 0 and before:match("^ +$") and #before % #INDENT == 0 then
        self.lines[self.cy] = line:sub(1, self.cx - #INDENT) .. line:sub(self.cx + 1)   -- un-indent
        self.cx = self.cx - #INDENT
      elseif self.cx > 0 then
        local old = self.cx
        self:move_left()
        self.lines[self.cy] = line:sub(1, self.cx) .. line:sub(old + 1)
      elseif self.cy > 1 then
        local prev = self.lines[self.cy - 1]
        self.lines[self.cy - 1] = prev .. line
        table.remove(self.lines, self.cy)
        self.cy = self.cy - 1; self.cx = #prev
      end
    end
    self:changed()
  elseif key == "delete" then
    self:push_undo("delete")
    if not self:delete_selection() then
      local line = self.lines[self.cy]
      if self.cx < #line then
        local x = self.cx
        self:move_right()
        self.lines[self.cy] = line:sub(1, x) .. line:sub(self.cx + 1)
        self.cx = x
      elseif self.cy < #self.lines then
        self.lines[self.cy] = line .. self.lines[self.cy + 1]
        table.remove(self.lines, self.cy + 1)
      end
    end
    self:changed()
  elseif key == "return" or key == "kpenter" then
    self:push_undo("newline")
    self:fix_closing_indent()
    local line = self.lines[self.cy]
    local indent = line:match("^%s*")
    local before = line:sub(1, self.cx)
    for _, pat in ipairs(OPENERS) do
      if before:match(pat) then indent = indent .. INDENT; break end
    end
    self:insert("\n" .. indent)
    self:changed()
  elseif key == "tab" then
    self:push_undo("indent")
    if self:has_selection() or shift then
      local y1, y2 = self.cy, self.cy
      if self:has_selection() then
        local a, _, b = self:sel_range()
        y1, y2 = a, b
      end
      for y = y1, y2 do
        if shift then self.lines[y] = self.lines[y]:gsub("^" .. INDENT, "")
        else self.lines[y] = INDENT .. self.lines[y] end
      end
      self.cx = math.min(self.cx, #self.lines[self.cy])
    else
      self:insert(INDENT)
    end
    self:changed()
  end
end

-- "end", "else", "elseif ... then", "until" and "}" belong one level left of the block they close
local CLOSERS = { "^end[%s%),;]*$", "^else%s*$", "^elseif%s.*then%s*$", "^until%s", "^until$", "^}[%s%),;]*$" }
function Code:fix_closing_indent()
  local line = self.lines[self.cy]
  local indent, rest = line:match("^(%s*)(.-)$")
  if #indent < #INDENT then return end
  local closes = false
  for _, pat in ipairs(CLOSERS) do if rest:match(pat) then closes = true end end
  if not closes then return end
  local prev = ""
  for y = self.cy - 1, 1, -1 do
    if self.lines[y]:match("%S") then prev = self.lines[y]:match("^%s*"); break end
  end
  if #indent >= #prev then
    self.lines[self.cy] = indent:sub(#INDENT + 1) .. rest
    self.cx = math.max(0, self.cx - #INDENT)
  end
end

function Code:toggle_comment()
  self:push_undo("comment")
  local y1, y2 = self.cy, self.cy
  if self:has_selection() then
    local a, _, b = self:sel_range()
    y1, y2 = a, b
  end
  local all_commented = true
  for y = y1, y2 do
    if self.lines[y]:match("%S") and not self.lines[y]:match("^%s*%-%-") then all_commented = false end
  end
  for y = y1, y2 do
    if all_commented then
      self.lines[y] = self.lines[y]:gsub("^(%s*)%-%- ?", "%1")
    elseif self.lines[y]:match("%S") then
      self.lines[y] = self.lines[y]:gsub("^(%s*)", "%1-- ")
    end
  end
  self.cx = math.min(self.cx, #self.lines[self.cy])
  self:changed()
end

function Code:undo_step()
  local s = table.remove(self.undo)
  if not s then return end
  self.redo[#self.redo + 1] = self:snapshot()
  self.lines, self.cx, self.cy = s.lines, s.cx, s.cy
  self.ax, self.ay = nil, nil
  self.last_kind = nil
  self:changed()
end

function Code:redo_step()
  local s = table.remove(self.redo)
  if not s then return end
  self.undo[#self.undo + 1] = self:snapshot()
  self.lines, self.cx, self.cy = s.lines, s.cx, s.cy
  self.ax, self.ay = nil, nil
  self:changed()
end

function Code:goto_line(n)
  self.cy = math.max(1, math.min(n or 1, #self.lines))
  self.cx = #(self.lines[self.cy]:match("^%s*"))
  self.ax, self.ay = nil, nil
  self.center_on_cursor = true
end

-- drawing and mouse ---------------------------------------------------------------
function Code:pos_from_mouse(x0, y0, font)
  local cw = font:getWidth("M")
  local row = math.floor((ui.my - y0 + self.scroll_y) / LINE_H) + 1
  row = math.max(1, math.min(#self.lines, row))
  local col = math.floor((ui.mx - x0 + self.scroll_x) / cw + 0.5)
  col = math.max(0, math.min(#self.lines[row], col))
  return col, row
end

function Code:draw(x, y, w, h, err_line)
  local font = theme.font("mono", 15)
  local cw = font:getWidth("M")
  self.view_h = h
  ui.rect("bg", x, y, w, h)
  local tx = x + GUTTER

  -- mouse: click to place the cursor, drag to select, wheel to scroll
  if ui.inside(x, y, w, h) then
    ui.hand = false
    if ui.wheel ~= 0 then
      self.scroll_y = self.scroll_y - ui.wheel * LINE_H * 3
    end
    if ui.clicked(x, y, w, h) then
      local col, row = self:pos_from_mouse(tx, y + 8, font)
      local now = love.timer.getTime()
      if self.last_click and now - self.last_click < 0.35 and row == self.cy then
        -- double click: select the word under the mouse
        local line = self.lines[row]
        local s = col
        while s > 0 and line:sub(s, s):match("[%w_]") do s = s - 1 end
        local e = col
        while e < #line and line:sub(e + 1, e + 1):match("[%w_]") do e = e + 1 end
        self.ax, self.ay, self.cx, self.cy = s, row, e, row
        self.last_click = nil
      else
        if ui.shift() then
          if not self.ay then self.ax, self.ay = self.cx, self.cy end
        else
          self.ax, self.ay = col, row
        end
        self.cx, self.cy = col, row
        self.dragging = true
        self.last_click = now
      end
      self.want_x = nil
    end
  end
  if self.dragging then
    if ui.down then
      self.cx, self.cy = self:pos_from_mouse(tx, y + 8, font)
      if ui.my < y + 10 then self.scroll_y = self.scroll_y - LINE_H end
      if ui.my > y + h - 10 then self.scroll_y = self.scroll_y + LINE_H end
    else
      self.dragging = false
    end
  end

  -- keep the cursor on screen after edits / key moves
  if self.center_on_cursor then
    self.scroll_y = (self.cy - 1) * LINE_H - h / 2
    self.center_on_cursor = false
  elseif self.keep_visible then
    local cy_px = (self.cy - 1) * LINE_H
    if cy_px < self.scroll_y then self.scroll_y = cy_px end
    if cy_px + LINE_H * 2 > self.scroll_y + h then self.scroll_y = cy_px + LINE_H * 2 - h end
    local cx_px = font:getWidth(self.lines[self.cy]:sub(1, self.cx))
    local text_w = w - GUTTER - 20
    if cx_px < self.scroll_x then self.scroll_x = math.max(0, cx_px - 40) end
    if cx_px > self.scroll_x + text_w then self.scroll_x = cx_px - text_w + 40 end
    self.keep_visible = false
  end
  local max_scroll = math.max(0, #self.lines * LINE_H - h + LINE_H * 4)
  self.scroll_y = math.max(0, math.min(max_scroll, self.scroll_y))

  love.graphics.setScissor(x, y, w, h)
  love.graphics.setFont(font)
  local top = y + 8
  local first = math.max(1, math.floor(self.scroll_y / LINE_H) + 1)
  local last = math.min(#self.lines, first + math.ceil(h / LINE_H) + 1)
  local sel = self:has_selection() and { self:sel_range() }

  for i = first, last do
    local ly = top + (i - 1) * LINE_H - self.scroll_y
    if i == self.cy and not sel then ui.rect(theme.hex("2a2431"), x, ly - 2, w, LINE_H) end
    if i == err_line then ui.rect(theme.hex("ff6b6b", 0.18), x, ly - 2, w, LINE_H) end
    -- selection
    if sel and i >= sel[1] and i <= sel[3] then
      local s = (i == sel[1]) and sel[2] or 0
      local e = (i == sel[3]) and sel[4] or #self.lines[i] + 1
      local sx = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, s))
      local ex = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, e))
      if e > #self.lines[i] then ex = ex + cw / 2 end
      ui.rect(theme.hex("ff9e5e", 0.28), sx, ly - 2, math.max(2, ex - sx), LINE_H)
    end
    love.graphics.setScissor(tx, y, w - GUTTER, h)
    local cx = tx - self.scroll_x
    for _, seg in ipairs(self.colored[i] or {}) do
      theme.set(seg[2])
      love.graphics.print(seg[1], cx, ly)
      cx = cx + font:getWidth(seg[1])
    end
    love.graphics.setScissor(x, y, w, h)
  end
  -- gutter
  ui.rect("bg", x, y, GUTTER - 8, h)
  for i = first, last do
    local ly = top + (i - 1) * LINE_H - self.scroll_y
    ui.text(tostring(i), x, ly, (i == err_line and "bad") or (i == self.cy and "dim") or "faint",
            font, "right", GUTTER - 18)
  end
  -- cursor
  if (love.timer.getTime() * 2) % 2 < 1.3 then
    local cy_px = top + (self.cy - 1) * LINE_H - self.scroll_y
    local cx_px = tx - self.scroll_x + font:getWidth(self.lines[self.cy]:sub(1, self.cx))
    if cx_px >= tx - 1 then ui.rect("accent", cx_px, cy_px - 1, 2, LINE_H - 2) end
  end
  love.graphics.setScissor()
end

return Code
