-- A tiny immediate-mode UI kit: call widgets every frame inside love.draw.
-- ui.button(...) returns true on the frame it was clicked.

local theme = require("ui.theme")
local ui = {
  mx = 0, my = 0, down = false, pressed = false, released = false,
  wheel = 0, hand = false, focus = nil,
}

-- clicks come from LÖVE's mouse events, so even very quick clicks are never missed
local pending_press, pending_release = false, false
function ui.on_mousepressed(x, y, button)
  if button == 1 then pending_press = true end
end
function ui.on_mousereleased(x, y, button)
  if button == 1 then pending_release = true end
end

function ui.begin_frame()
  ui.mx, ui.my = love.mouse.getPosition()
  ui.pressed, ui.released = pending_press, pending_release
  pending_press, pending_release = false, false
  ui.down = love.mouse.isDown(1)
  ui.hand = false
end

function ui.end_frame()
  local ok, cur = pcall(love.mouse.getSystemCursor, ui.hand and "hand" or "arrow")
  if ok and cur then love.mouse.setCursor(cur) end
  ui.wheel = 0
  ui.consumed = false
end

-- call from love.wheelmoved
function ui.on_wheel(dy) ui.wheel = ui.wheel + dy end

-- modifier keys, tracked from key events (in order), so quick shortcuts are never missed
local MODS = { lctrl = 1, rctrl = 1, lgui = 1, rgui = 1, lshift = 1, rshift = 1, lalt = 1, ralt = 1 }
ui.mods = {}
function ui.key_event(key, down)
  if MODS[key] then ui.mods[key] = down or nil end
end
function ui.clear_mods() ui.mods = {} end
function ui.ctrl() local m = ui.mods; return (m.lctrl or m.rctrl or m.lgui or m.rgui) and true or false end
function ui.shift() local m = ui.mods; return (m.lshift or m.rshift) and true or false end

function ui.inside(x, y, w, h)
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
  theme.set(color or "text")
  if align then
    love.graphics.printf(str, math.floor(x), math.floor(y), width, align)
  else
    love.graphics.print(str, math.floor(x), math.floor(y))
  end
end

-- opts: { style = "accent" | "ghost" | "tab", active = bool, font = Font, icon = string }
function ui.button(label, x, y, w, h, opts)
  opts = opts or {}
  local hover = ui.inside(x, y, w, h)
  if hover then ui.hand = true end
  local style = opts.style or "normal"
  local bg
  if style == "accent" then
    bg = hover and theme.c.accent2 or theme.c.accent
  elseif style == "tab" then
    bg = opts.active and theme.c.bg or (hover and theme.c.hover or theme.c.panel)
  elseif style == "ghost" then
    bg = hover and theme.c.hover or nil
  else
    bg = (hover and ui.down) and theme.c.press or (hover and theme.c.hover or theme.c.panel2)
  end
  if bg then ui.rect(bg, x, y, w, h, style == "tab" and 0 or 6) end
  if style == "tab" and opts.active then ui.rect("accent", x, y + h - 3, w, 3) end
  local font = opts.font or theme.font(style == "accent" and "bold" or "sans", 14)
  local color = style == "accent" and theme.c.on_accent or
                ((style == "tab" and not opts.active) and theme.c.dim or theme.c.text)
  -- never let a label spill out of its button
  ui.text(theme.fit(label, font, w - 8), x, y + (h - font:getHeight()) / 2, color, font, "center", w)
  return ui.clicked(x, y, w, h)
end

-- single-line text box; state = { text = "", focused = bool }
function ui.textbox(state, x, y, w, h, placeholder)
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
  love.graphics.intersectScissor(x + 4, y, w - 8, h)
  ui.text(shown, x + 10 - shift, y + (h - font:getHeight()) / 2, state.text ~= "" and "text" or "faint", font)
  if focused and (love.timer.getTime() * 2) % 2 < 1 then
    local cx = x + 10 + font:getWidth(state.text) + 1 - shift
    ui.rect("accent", cx, y + math.max(4, (h - font:getHeight()) / 2), 2, math.min(h - 8, font:getHeight()))
  end
  love.graphics.setScissor(sx, sy, sw, sh)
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
