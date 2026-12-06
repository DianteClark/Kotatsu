-- A tiny immediate-mode UI kit: call widgets every frame inside love.draw.
-- ui.button(...) returns true on the frame it was clicked.

local theme = require("ui.theme")
local ui = {
  mx = 0, my = 0, down = false, pressed = false, released = false,
  wheel = 0, hand = false, focus = nil,
}

-- clicks come from LÖVE's mouse events, so even very quick clicks are never missed
local pending_press, pending_release, pending_rpress = false, false, false
function ui.on_mousepressed(x, y, button)
  if button == 1 then pending_press = true end
  if button == 2 then pending_rpress = true end
end
function ui.on_mousereleased(x, y, button)
  if button == 1 then pending_release = true end
end

-- UI size: everything is drawn bigger or smaller by this much (Kotatsu's "UI size" setting).
-- Widgets work in "UI units"; ui.width()/ui.height() are the window size in those units.
ui.scale = 1
function ui.width() return love.graphics.getWidth() / ui.scale end
function ui.height() return love.graphics.getHeight() / ui.scale end

-- clip drawing to a box given in UI units (nil = stop clipping)
function ui.scissor(x, y, w, h)
  if not x then return love.graphics.setScissor() end
  local s = ui.scale
  love.graphics.setScissor(math.floor(x * s), math.floor(y * s), math.max(0, math.ceil(w * s)), math.max(0, math.ceil(h * s)))
end
function ui.intersect_scissor(x, y, w, h)
  local s = ui.scale
  love.graphics.intersectScissor(math.floor(x * s), math.floor(y * s), math.max(0, math.ceil(w * s)), math.max(0, math.ceil(h * s)))
end

-- the clutter checker (love . --audit): while ui.audit is a list, widgets note where they were drawn,
-- so tests can find buttons on top of each other, text that runs into things, and labels cut short
ui.audit = nil
local function note(kind, x, y, w, h, label, extra)
  if not ui.audit or ui.disabled or ui.audit_skip or w <= 0 or h <= 0 then return end
  for _, c in ipairs(ui.covers) do      -- (under something floating on top: not on screen)
    if x < c[1] + c[3] and x + w > c[1] and y < c[2] + c[4] and y + h > c[2] then return end
  end
  local s = ui.scale
  local x0, y0, x1, y1 = x, y, x + w, y + h
  local sx, sy, sw, sh = love.graphics.getScissor()
  local clipped = false
  if sx then
    clipped = true
    x0, y0 = math.max(x0, sx / s), math.max(y0, sy / s)
    x1, y1 = math.min(x1, (sx + sw) / s), math.min(y1, (sy + sh) / s)
  end
  if x1 - x0 < 1 or y1 - y0 < 1 then return end   -- hidden (scrolled away)
  local e = { kind = kind, x0 = x0, y0 = y0, x1 = x1, y1 = y1, label = tostring(label or ""), clipped = clipped,
              full = { x, y, w, h } }
  if extra then for k, v in pairs(extra) do e[k] = v end end
  ui.audit[#ui.audit + 1] = e
end
ui.note = note

-- keyboard navigation (turned on in the comfort settings): Tab / Shift+Tab move between buttons, Enter or
-- Space presses the one with the ring. Where Tab means something else (the code editor, text boxes),
-- Ctrl+Tab moves instead.
ui.nav = { on = false, index = 0, count = 0, last_count = 0, press = false, age = 0 }

-- (called by every button) is this the button the keyboard is on, and was it pressed?
local function nav_slot(x, y, w, h)
  local nav = ui.nav
  if not nav.on or ui.disabled then return false end
  nav.count = nav.count + 1
  if nav.count ~= nav.index then return false end
  ui.border("accent2", x - 3, y - 3, w + 6, h + 6, 8)
  ui.border("accent2", x - 2, y - 2, w + 4, h + 4, 7)
  if nav.press then
    nav.press = false
    return true
  end
  return false
end

-- returns true if the key was used for moving around
function ui.nav_key(key)
  local nav = ui.nav
  if not nav.on then return false end
  if key == "tab" and (ui.ctrl() or (not ui.focus and not ui.wants_tab)) then
    local n = math.max(1, nav.count)      -- (buttons drawn in the frame just finished)
    local back = love.keyboard.isDown("lshift", "rshift")
    nav.index = back and ((nav.index - 2) % n + 1) or (nav.index % n + 1)
    return true
  end
  if (key == "return" or key == "kpenter" or key == "space") and nav.index > 0 and not ui.focus and not ui.wants_tab then
    nav.press, nav.age = true, 0
    nav.swallow = key == "space"
    return true
  end
  if key == "escape" and nav.index > 0 then nav.index = 0 end
  return false
end

function ui.begin_frame()
  local nav = ui.nav
  nav.last_count, nav.count = nav.count, 0
  if nav.index > nav.last_count then nav.index = 0 end
  if nav.press then nav.age = nav.age + 1; if nav.age > 2 then nav.press = false end end
  ui.wants_tab = false
  ui.mx, ui.my = love.mouse.getPosition()
  ui.mx, ui.my = ui.mx / ui.scale, ui.my / ui.scale
  ui.pressed, ui.released, ui.rpressed = pending_press, pending_release, pending_rpress
  pending_press, pending_release, pending_rpress = false, false, false
  ui.down = love.mouse.isDown(1)
  ui.hand = false
  ui.covers = {}
end

function ui.end_frame()
  local ok, cur = pcall(love.mouse.getSystemCursor, ui.cursor or (ui.hand and "hand" or "arrow"))
  if ok and cur then love.mouse.setCursor(cur) end
  ui.cursor = nil
  ui.wheel = 0
  ui.wheel_x = 0
  ui.consumed = false
end

-- call from love.wheelmoved (dx: sideways, from a trackpad's two-finger swipe or a tilting wheel)
function ui.on_wheel(dy, dx) ui.wheel = ui.wheel + dy; ui.wheel_x = (ui.wheel_x or 0) + (dx or 0) end

-- modifier keys, tracked from key events (in order), so quick shortcuts are never missed
local MODS = { lctrl = 1, rctrl = 1, lgui = 1, rgui = 1, lshift = 1, rshift = 1, lalt = 1, ralt = 1 }
ui.mods = {}
function ui.key_event(key, down)
  if MODS[key] then ui.mods[key] = down or nil end
end
function ui.clear_mods() ui.mods = {} end
function ui.ctrl() local m = ui.mods; return (m.lctrl or m.rctrl or m.lgui or m.rgui) and true or false end
function ui.shift() local m = ui.mods; return (m.lshift or m.rshift) and true or false end

-- a panel edge you can drag to resize. state = { w = current width }; returns the new width.
-- side = "right" (the panel is left of the edge) or "left" (the panel is right of the edge)
function ui.resize_edge(state, x, y, h, side, min_w, max_w)
  local hover = ui.inside(x - 4, y, 8, h) and not ui.disabled
  if hover or state.dragging then
    ui.cursor = "sizewe"
    ui.rect(theme.a("accent", state.dragging and 0.9 or 0.5), x - 1, y, 2, h)
  end
  if hover and ui.pressed and not ui.consumed then
    ui.consumed = true
    state.dragging = { mx = ui.mx, w = state.w }
  end
  if state.dragging then
    if not ui.down then state.dragging = nil
    else
      local d = ui.mx - state.dragging.mx
      if side == "left" then d = -d end
      state.w = math.max(min_w, math.min(max_w, state.dragging.w + d))
    end
  end
  return state.w
end

-- a small « / » button that folds a panel away and back
function ui.collapse_button(collapsed, x, y, pointing_left, tip)
  local label = collapsed ~= pointing_left and "«" or "»"
  return ui.button(label, x, y, 22, 22, { style = "ghost", font = theme.font("bold", 14), tip = tip })
end

-- covered areas: something floating on top (like the guide on a small window) blocks the mouse for
-- whatever is drawn underneath it. ui.cover(x, y, w, h) before drawing the things below; ui.uncover() after.
ui.covers = {}
function ui.cover(x, y, w, h) ui.covers[#ui.covers + 1] = { x, y, w, h } end
function ui.uncover() ui.covers = {} end
local function covered(px, py)
  for _, c in ipairs(ui.covers) do
    if px >= c[1] and px < c[1] + c[3] and py >= c[2] and py < c[2] + c[4] then return true end
  end
  return false
end

function ui.inside(x, y, w, h)
  if #ui.covers > 0 and covered(ui.mx, ui.my) then return false end
  return ui.mx >= x and ui.mx < x + w and ui.my >= y and ui.my < y + h
end

-- limit clicks to a box (for scrolling lists, so hidden buttons can't be clicked); nil to stop
function ui.clip(x, y, w, h)
  ui.clip_rect = x and { x, y, w, h } or nil
end

-- a click that lands on this rectangle (only one widget can take each click)
function ui.clicked(x, y, w, h)
  if ui.disabled then return false end
  local c = ui.clip_rect
  if c and not (ui.mx >= c[1] and ui.mx < c[1] + c[3] and ui.my >= c[2] and ui.my < c[2] + c[4]) then return false end
  if ui.pressed and not ui.consumed and ui.inside(x, y, w, h) then
    ui.consumed = true
    return true
  end
  return false
end

function ui.rect(color, x, y, w, h, radius)
  theme.set(color)
  love.graphics.rectangle("fill", x, y, w, h, radius or 0, radius or 0)
end

function ui.border(color, x, y, w, h, radius)
  theme.set(color)
  love.graphics.setLineWidth(1)
  love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, radius or 0, radius or 0)
end

function ui.text(str, x, y, color, font, align, width)
  love.graphics.setFont(font or theme.font("sans", 14))
  if ui.audit and str and str ~= "" then
    local f = font or theme.font("sans", 14)
    local w, n
    if align and width then
      local lw, lines = f:getWrap(tostring(str), width)
      w, n = lw, #lines
      if align == "center" then x = x + (width - lw) / 2 elseif align == "right" then x = x + width - lw end
    else
      w, n = 0, 0
      for line in (tostring(str) .. "\n"):gmatch("(.-)\n") do w = math.max(w, f:getWidth(line)); n = n + 1 end
    end
    -- (the empty space above and below letters doesn't count)
    note("text", x, y + 2, w, math.max(1, n * f:getHeight() - 4), str)
  end
  theme.set(color or "text")
  if align then
    love.graphics.printf(str, math.floor(x), math.floor(y), width, align)
  else
    love.graphics.print(str, math.floor(x), math.floor(y))
  end
end

-- tooltips: hover something with a tip for a moment and a little note explains it.
-- Widgets call ui.tip(text, x, y, w, h); the note is drawn on top of everything at the end of the frame.
local tip_now, tip_last, tip_since = nil, nil, 0
function ui.tip(text, x, y, w, h)
  if text and not ui.disabled and ui.inside(x, y, w, h) then tip_now = text end
end

function ui.draw_tooltip()
  local t = love.timer.getTime()
  if tip_now ~= tip_last then tip_last, tip_since = tip_now, t end
  local text = tip_now
  tip_now = nil
  if not text or ui.down or t - tip_since < 0.55 or ui.audit then return end
  local font = theme.font("sans", 13)
  local maxw = 320
  local w, lines = font:getWrap(text, maxw)
  local tw, th = w + 20, #lines * font:getHeight() + 14
  local x = math.min(ui.mx + 14, ui.width() - tw - 6)
  local y = ui.my + 22
  if y + th > ui.height() - 4 then y = ui.my - th - 8 end
  ui.rect(theme.hex("000000", 0.25), x + 2, y + 3, tw, th, 6)
  ui.rect("panel2", x, y, tw, th, 6)
  ui.border("line", x, y, tw, th, 6)
  ui.text(text, x + 10, y + 7, "text", font, "left", maxw)
end

-- opts: { style = "accent" | "ghost" | "tab" | "danger", active = bool, font = Font, tip = "what it does",
--         align = "left" (label on the left instead of the middle) }
function ui.button(label, x, y, w, h, opts)
  opts = opts or {}
  local hover = ui.inside(x, y, w, h)
  if hover then ui.hand = true end
  if opts.tip then ui.tip(opts.tip, x, y, w, h) end
  local style = opts.style or "normal"
  local bg
  if style == "accent" then
    bg = hover and theme.c.accent2 or theme.c.accent
  elseif style == "tab" then
    bg = opts.active and theme.c.bg or (hover and theme.c.hover or theme.c.panel)
  elseif style == "ghost" then
    bg = hover and theme.c.hover or nil
  elseif style == "danger" then
    bg = theme.c.bad
  else
    bg = (hover and ui.down) and theme.c.press or (hover and theme.c.hover or theme.c.panel2)
  end
  if bg then ui.rect(bg, x, y, w, h, style == "tab" and 0 or 6) end
  if style == "tab" and opts.active then ui.rect("accent", x, y + h - 3, w, 3) end
  local font = opts.font or theme.font(style == "accent" and "bold" or "sans", 14)
  local color = (style == "accent" or style == "danger") and theme.c.on_accent or
                ((style == "tab" and not opts.active) and theme.c.dim or theme.c.text)
  -- never let a label spill out of its button
  local shown = theme.fit(label, font, w - 8)
  note("button", x, y, w, h, label, { cut = shown ~= tostring(label) and #tostring(label) > 1 })
  ui.audit_skip = true
  if opts.align == "left" then
    ui.text(shown, x + 8, y + (h - font:getHeight()) / 2, color, font, "left", w - 8)
  else
    ui.text(shown, x, y + (h - font:getHeight()) / 2, color, font, "center", w)
  end
  ui.audit_skip = false
  if nav_slot(x, y, w, h) then return true end
  return ui.clicked(x, y, w, h)
end

-- flow layout: things go left to right and wrap onto a new row when they don't fit, so nothing ever
-- runs off the edge or on top of something else.
--   local f = ui.flow(x, y, w)            -- (row height 28, gap 6)
--   local bx, by = f:place(80)            -- where an 80-wide thing goes
--   f:text("speed", font, "dim")          -- a label, placed the same way
--   f:newline()                           -- start a new row;  f:bottom() is the y below everything
local Flow = {}
Flow.__index = Flow
function ui.flow(x, y, w, row_h, gap)
  return setmetatable({ x0 = x, x = x, y = y, w = w, row_h = row_h or 28, gap = gap or 6, used = false }, Flow)
end
function Flow:place(bw, bh)
  bh = bh or self.row_h
  if self.used and self.x + bw > self.x0 + self.w then self:newline() end
  local px, py = self.x, self.y
  self.x = self.x + bw + self.gap
  self.used = true
  self.tall = math.max(self.tall or 0, bh)
  return px, py
end
function Flow:newline()
  if not self.used then return end
  self.y = self.y + math.max(self.row_h, self.tall or 0) + self.gap
  self.x, self.used, self.tall = self.x0, false, 0
end
function Flow:skip(px) self.x = self.x + px end
function Flow:text(str, font, color)
  font = font or theme.font("sans", 13)
  local tx, ty = self:place(font:getWidth(str))
  ui.text(str, tx, ty + (self.row_h - font:getHeight()) / 2, color or "dim", font)
  return tx, ty
end
function Flow:bottom() return self.y + (self.used and (math.max(self.row_h, self.tall or 0)) or 0) end

-- a foldable section header: "▾ Title" (click to fold). Returns open, and the y below the header.
-- state is any table; sections remember being open/closed in state[key]
function ui.section(state, key, title, x, y, w, opts)
  opts = opts or {}
  if state[key] == nil then state[key] = opts.open ~= false end
  local f = theme.font("bold", 13)
  local open = state[key]
  local h = 26
  local hover = ui.inside(x, y, w, h)
  if hover then ui.hand = true; ui.rect("hover", x, y, w, h, 6) end
  ui.text((open and "▾ " or "▸ ") .. title, x + 6, y + (h - f:getHeight()) / 2, "text", f)
  if opts.right then ui.text(opts.right, x, y + (h - 14) / 2, "faint", theme.font("sans", 12), "right", w - 8) end
  if ui.clicked(x, y, w, h) then state[key] = not open end
  return state[key], y + h + 4
end

-- a button with a little drawn icon (see ui/icons.lua), and maybe a word after it.
-- opts as for ui.button, plus label = "text after the icon". Always give a tip: it says what the icon means.
function ui.icon_button(icon, x, y, w, h, opts)
  opts = opts or {}
  local hover = ui.inside(x, y, w, h)
  if hover then ui.hand = true end
  if opts.tip then ui.tip(opts.tip, x, y, w, h) end
  local style = opts.style or "ghost"
  local bg
  if style == "accent" then bg = hover and theme.c.accent2 or theme.c.accent
  elseif style == "ghost" then bg = hover and theme.c.hover or nil
  else bg = (hover and ui.down) and theme.c.press or (hover and theme.c.hover or theme.c.panel2) end
  if bg then ui.rect(bg, x, y, w, h, 6) end
  local colour = style == "accent" and theme.c.on_accent or (opts.dim and theme.c.dim or theme.c.text)
  local s = math.floor(math.min(h, 24) * 0.8)
  local label = opts.label
  local font = opts.font or theme.font(style == "accent" and "bold" or "sans", 13)
  local total = s + (label and (6 + font:getWidth(label)) or 0)
  local ix = label and (x + math.max(6, (w - total) / 2)) or (x + (w - s) / 2)
  theme.set(colour)
  require("ui.icons").draw(icon, math.floor(ix), math.floor(y + (h - s) / 2), s)
  local shown = label and theme.fit(label, font, w - (ix - x) - s - 10)
  note("button", x, y, w, h, label or icon, { cut = label ~= nil and shown ~= label })
  if label then
    ui.audit_skip = true
    ui.text(shown, ix + s + 6, y + (h - font:getHeight()) / 2, colour, font)
    ui.audit_skip = false
  end
  if nav_slot(x, y, w, h) then return true end
  return ui.clicked(x, y, w, h)
end

-- single-line text box; state = { text = "", focused = bool }
function ui.textbox(state, x, y, w, h, placeholder)
  note("box", x, y, w, h, placeholder or state.text)
  ui.audit_skip = true
  if ui.clicked(x, y, w, h) then ui.focus = state end
  local focused = ui.focus == state
  ui.rect("bg", x, y, w, h, 6)
  ui.border(focused and "accent" or "line", x, y, w, h, 6)
  local font = theme.font("sans", h < 32 and 14 or 16)
  local shown = state.text ~= "" and state.text or placeholder or ""
  -- long text slides left so the end (where you type) stays in view; nothing is drawn outside the box
  local inner = w - 20
  local shift = focused and math.max(0, font:getWidth(state.text) + 4 - inner) or 0
  if state.text == "" or not focused then shown = theme.fit(shown, font, inner) end
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 4, y, w - 8, h)
  ui.text(shown, x + 10 - shift, y + (h - font:getHeight()) / 2, state.text ~= "" and "text" or "faint", font)
  if focused and (love.timer.getTime() * 2) % 2 < 1 then
    local cx = x + 10 + font:getWidth(state.text) + 1 - shift
    ui.rect("accent", cx, y + math.max(4, (h - font:getHeight()) / 2), 2, math.min(h - 8, font:getHeight()))
  end
  love.graphics.setScissor(sx, sy, sw, sh)
  ui.audit_skip = false
end

function ui.textinput(t)
  if ui.focus then ui.focus.text = ui.focus.text .. t end
end

function ui.keypressed(key)
  if not ui.focus then return false end
  if key == "return" or key == "kpenter" or key == "escape" then
    ui.focus.committed = (key ~= "escape")
    ui.focus = nil
    return true
  end
  if key == "backspace" then
    local utf8 = require("utf8")
    local off = utf8.offset(ui.focus.text, -1)
    if off then ui.focus.text = ui.focus.text:sub(1, off - 1) end
    return true
  end
  return false
end

return ui
