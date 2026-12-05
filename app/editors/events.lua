-- The Events tab: make a game without writing code.
--
-- Left: the player (how it looks and moves) and how each kind of map object looks.
-- Right: rules. Each rule is WHEN something happens -> DO some actions.
-- Click a coloured block to change it; use - / + for numbers; type in the boxes for text.
-- Everything is turned into real Lua in main.lua. "Show me the code" lets you read it.

local ui = require("ui.ui")
local theme = require("ui.theme")
local events = require("app.events")
local assets = require("runtime.assets")

local Events = {}
Events.__index = Events

function Events.new(project, on_saved)
  local self = setmetatable({ project = project, on_saved = on_saved }, Events)
  self.e = events.load(project.dir)
  self.dirty = false
  self.boxes = {}
  self:refresh_assets()
  return self
end

function Events:refresh_assets()
  local _, anims = assets.load_sprite_info(self.project.dir)
  self.anim_names = {}
  for name in pairs(anims) do self.anim_names[#self.anim_names + 1] = name end
  table.sort(self.anim_names)
  local m = assets.load_map(self.project.dir)
  local seen = {}
  self.types = {}
  local function note(t)
    if t and t ~= "" and t ~= "player" and not seen[t] then seen[t] = true; self.types[#self.types + 1] = t end
  end
  for _, o in ipairs(m.objects) do note(o.type) end
  -- things your rules talk about count too (e.g. aliens that only ever appear with "make a")
  for _, r in ipairs(self.e.rules) do
    if r.when == "touch" or r.when == "hit" or r.when == "cleared" then note(tostring(r.arg)) end
    for _, a in ipairs(r.actions) do if a["do"] == "spawn" or a["do"] == "teleport" then note(tostring(a.arg)) end end
  end
  for t in pairs(self.e.looks) do note(t) end
  table.sort(self.types)
end

function Events:enabled() return self.project.data.mode == "events" end

function Events:save()
  if not self.dirty or not self:enabled() then return false end
  events.save(self.project.dir, self.e)
  self.dirty = false
  if self.on_saved then self.on_saved() end
  return true
end

function Events:changed() self.dirty = true end

-- looks: cycle through animations, then sprite numbers
function Events:next_look(look, dir)
  local options = {}
  for _, n in ipairs(self.anim_names) do options[#options + 1] = n end
  for n = 1, 63 do options[#options + 1] = n end
  local idx = 1
  for i, o in ipairs(options) do if o == look then idx = i end end
  return options[(idx - 1 + dir) % #options + 1]
end

local function look_label(look)
  if type(look) == "number" then return "sprite " .. look end
  return "anim \"" .. tostring(look) .. "\""
end

-- a text box bound to a table field
function Events:text_field(key, tbl, field, x, y, w)
  local box = self.boxes[key]
  if not box then box = { text = tostring(tbl[field] or "") }; self.boxes[key] = box end
  if ui.focus ~= box then box.text = tostring(tbl[field] or "") end
  ui.textbox(box, x, y, w, 26, "")
  if box.text ~= tostring(tbl[field] or "") then tbl[field] = box.text; self:changed() end
end

function Events:stepper(x, y, value, lo, hi, set)
  local f = theme.font("sans", 13)
  if ui.button("-", x, y, 22, 26, { font = f }) then set(math.max(lo, value - 1)); self:changed() end
  ui.text(tostring(value), x + 22, y + 5, "text", f, "center", 36)
  if ui.button("+", x + 58, y, 22, 26, { font = f }) then set(math.min(hi, value + 1)); self:changed() end
  return x + 86
end

-- a little pick-list that opens under a WHEN / DO block
function Events:draw_menu(x, y, w, h)
  local m = self.menu
  local f = theme.font("sans", 13)
  local rowh, mw = 26, 170
  local mh = #m.list * rowh + 8
  local mx, my = m.x, m.y
  if my + mh > y + h then my = math.max(y, y + h - mh) end
  ui.rect(theme.hex("000000", 0.3), mx + 3, my + 3, mw, mh, 8)
  ui.rect("panel2", mx, my, mw, mh, 8)
  ui.border("accent", mx, my, mw, mh, 8)
  for i, c in ipairs(m.list) do
    local iy = my + 4 + (i - 1) * rowh
    local hover = ui.inside(mx + 4, iy, mw - 8, rowh)
    if hover then ui.rect("hover", mx + 4, iy, mw - 8, rowh, 5); ui.hand = true end
    ui.text(c.label, mx + 14, iy + 5, c.id == m.current and "accent" or "text", f)
    if ui.clicked(mx + 4, iy, mw - 8, rowh) then
      self.menu = nil
      m.pick(c)
      return
    end
  end
  -- clicking anywhere else closes it
  if ui.pressed and not ui.consumed then ui.consumed = true; self.menu = nil end
end

function Events:keypressed(key)
  if key == "escape" then self.menu = nil end
end

function Events:draw(x, y, w, h, workspace)
  -- the open pick-list takes the click before anything under it
  local menu_open = self.menu ~= nil
  if menu_open then ui.disabled = true end
  self:draw_body(x, y, w, h, workspace)
  if menu_open then
    ui.disabled = false
    if self.menu then self:draw_menu(x, y, w, h) end
  end
end

function Events:draw_body(x, y, w, h, workspace)
  ui.rect("bg", x, y, w, h)
  local f, fb = theme.font("sans", 13), theme.font("bold", 14)

  if not self:enabled() then
    local cw, ch = 600, 240
    local cx, cy = x + (w - cw) / 2, y + (h - ch) / 2 - 20
    ui.rect("panel", cx, cy, cw, ch, 14)
    ui.text("Code-free mode", cx, cy + 30, "text", theme.font("bold", 24), "center", cw)
    ui.text("Build your game from WHEN -> DO blocks instead of typing code.\nKotatsu writes the Lua for you, and you can read it any time.\n\nTurning it on replaces main.lua (a copy is kept as main.lua.bak).",
            cx + 30, cy + 76, "dim", theme.font("sans", 15), "center", cw - 60)
    if ui.button("Use code-free mode", cx + cw / 2 - 110, cy + ch - 56, 220, 38, { style = "accent" }) then
      local cur = love.filesystem.read(self.project.dir .. "/main.lua")
      if cur then love.filesystem.write(self.project.dir .. "/main.lua.bak", cur) end
      self.project.data.mode = "events"
      require("app.projects").save_data(self.project)
      self.dirty = true
      self:save()
    end
    return
  end

  -- left: player + looks
  local lx, lw = x + 20, 380
  ui.rect("panel", lx, y + 16, lw, h - 32, 12)
  local py = y + 30
  ui.text("Player", lx + 16, py, "accent2", fb)
  py = py + 30
  local p = self.e.player
  ui.text("looks like", lx + 16, py + 5, "dim", f)
  if ui.button("<", lx + 110, py, 24, 26, { font = f }) then p.look = self:next_look(p.look, -1); self:changed() end
  ui.text(look_label(p.look), lx + 134, py + 5, "fn", f, "center", 160)
  if ui.button(">", lx + 294, py, 24, 26, { font = f }) then p.look = self:next_look(p.look, 1); self:changed() end
  py = py + 36
  ui.text("moves like", lx + 16, py + 5, "dim", f)
  if ui.button("Platformer", lx + 110, py, 100, 26, { style = p.move == "platformer" and "accent" or "normal", font = f,
      tip = "Arrows walk, Z jumps, gravity pulls you down" }) then
    p.move = "platformer"; self:changed()
  end
  if ui.button("Top-down", lx + 216, py, 76, 26, { style = p.move == "topdown" and "accent" or "normal", font = f,
      tip = "Arrows move in four directions; walls stop you" }) then
    p.move = "topdown"; self:changed()
  end
  if ui.button("Shooter", lx + 296, py, 70, 26, { style = p.move == "shooter" and "accent" or "normal", font = f,
      tip = "Arrows move anywhere on the screen, like a space shooter" }) then
    p.move = "shooter"; p.shoot = true; p.camera = false; self:changed()
  end
  py = py + 36
  ui.text("speed", lx + 16, py + 5, "dim", f)
  self:stepper(lx + 110, py, p.speed, 1, 8, function(v) p.speed = v end)
  if p.move == "platformer" then
    ui.text("jump", lx + 210, py + 5, "dim", f)
    self:stepper(lx + 250, py, p.jump, 2, 12, function(v) p.jump = v end)
  end
  py = py + 36
  if ui.button(p.camera and "Camera follows: on" or "Camera follows: off", lx + 16, py, 160, 26,
      { style = p.camera and "accent" or "normal", font = f }) then p.camera = not p.camera; self:changed() end
  ui.text("background", lx + 190, py + 5, "dim", f)
  self:stepper(lx + 270, py, self.e.background, 0, 31, function(v) self.e.background = v end)
  py = py + 36
  ui.text("lives", lx + 16, py + 5, "dim", f)
  self:stepper(lx + 110, py, p.lives or 3, 1, 9, function(v) p.lives = v end)
  if ui.button(p.shoot and "Shooting: on (X)" or "Shooting: off", lx + 210, py, 154, 26,
      { style = p.shoot and "accent" or "normal", font = f,
        tip = "X shoots bullets. Use the \"bullet hits\" rule to say what happens when they hit something." }) then
    p.shoot = not p.shoot; self:changed()
  end

  py = py + 54
  ui.text("Things in your map", lx + 16, py, "accent2", fb)
  ui.text("place them with the Object tool (J) in the Map tab", lx + 16, py + 20, "faint", theme.font("sans", 11))
  py = py + 44
  if #self.types == 0 then ui.text("no objects yet besides the player", lx + 16, py, "faint", f) end
  for _, t in ipairs(self.types) do
    ui.text(t, lx + 16, py + 5, "text", f)
    local look = self.e.looks[t]
    if ui.button("<", lx + 110, py, 24, 26, { font = f }) then self.e.looks[t] = self:next_look(look or 1, -1); self:changed() end
    ui.text(look and look_label(look) or "(invisible)", lx + 134, py + 5, look and "fn" or "faint", f, "center", 160)
    if ui.button(">", lx + 294, py, 24, 26, { font = f }) then self.e.looks[t] = self:next_look(look or 1, 1); self:changed() end
    -- how it moves
    local mv = self.e.moves[t] or { move = "still", speed = 1 }
    local mdef = events.find(events.MOVES, mv.move)
    if ui.button(mdef.label .. "  v", lx + 110, py + 30, 180, 24, { font = theme.font("sans", 12), tip = "How this kind of thing moves" }) then
      self.menu = { x = lx + 110, y = py + 56, list = events.MOVES, current = mv.move, pick = function(c)
        self.e.moves[t] = { move = c.id, speed = mv.speed or 1 }
        if c.id == "still" then self.e.moves[t] = nil end
        self:changed()
      end }
    end
    if mv.move ~= "still" then
      self:stepper(lx + 294, py + 29, mv.speed or 1, 1, 6, function(v) mv.speed = v; self.e.moves[t] = mv end)
    end
    py = py + 64
    if py > y + h - 100 then break end
  end
  if ui.button("Show me the code", lx + 16, y + h - 64, lw - 32, 34) then
    self:save()
    workspace:set_tab("code")
  end

  -- right: rules
  local rx = lx + lw + 20
  local rw = x + w - rx - 20
  ui.text("Rules", rx, y + 22, "text", theme.font("bold", 18))
  ui.text("WHEN something happens, DO these things, top to bottom.", rx + 70, y + 26, "faint", f)
  -- the rules scroll with the mouse wheel when there are lots of them
  local top = y + 50
  self.scroll = self.scroll or 0
  if ui.inside(rx, top, rw, y + h - top) and ui.wheel ~= 0 and not self.menu then
    self.scroll = self.scroll - ui.wheel * 40
  end
  self.scroll = math.max(0, math.min(self.scroll, math.max(0, (self.content_h or 0) - (y + h - top) + 20)))
  ui.scissor(rx - 4, top, rw + 8, y + h - top)
  ui.clip(rx - 4, top, rw + 8, y + h - top)
  local ry = top + 6 - self.scroll
  local remove_rule, move_rule, copy_rule
  for ri, r in ipairs(self.e.rules) do
    local card_h = 44 + #r.actions * 32 + 36
    ui.rect("panel", rx, ry, rw, card_h, 10)
    ui.text("WHEN", rx + 14, ry + 14, "accent", theme.font("bold", 13))
    local when = events.find(events.WHEN, r.when)
    if ui.button(when.label .. "  v", rx + 64, ry + 9, 140, 26, { style = "accent", font = f }) then
      self.menu = { x = rx + 64, y = ry + 37, list = events.WHEN, current = r.when, pick = function(c)
        if c.id ~= r.when then r.when, r.arg, r.arg2 = c.id, c.default, c.default2; self:changed() end
      end }
    end
    if when.arg == "text" then
      self:text_field("w" .. ri, r, "arg", rx + 212, ry + 9, 140)
    elseif when.arg == "number" then
      self:stepper(rx + 212, ry + 9, r.arg or when.default, when.min, when.max, function(v) r.arg = v end)
    end
    if when.arg2 == "number" then
      self:stepper(rx + 360, ry + 9, r.arg2 or when.default2, when.min2, when.max2, function(v) r.arg2 = v end)
    end
    -- move / copy this rule
    local fs = theme.font("sans", 12)
    if ri > 1 and ui.button("▲", rx + rw - 120, ry + 9, 26, 26, { font = fs, tip = "Move this rule up" }) then move_rule = { ri, -1 } end
    if ri < #self.e.rules and ui.button("▼", rx + rw - 92, ry + 9, 26, 26, { font = fs, tip = "Move this rule down" }) then move_rule = { ri, 1 } end
    if ui.button("❐", rx + rw - 64, ry + 9, 26, 26, { font = fs, tip = "Make a copy of this rule" }) then copy_rule = ri end
    if ui.button("x", rx + rw - 36, ry + 9, 26, 26, { font = f }) then remove_rule = ri end
    local ay = ry + 44
    local remove_action
    for ai, a in ipairs(r.actions) do
      ui.text("DO", rx + 40, ay + 6, "good", theme.font("bold", 12))
      local act = events.find(events.DO, a["do"])
      if ui.button(act.label .. "  v", rx + 64, ay, 140, 26, { font = f }) then
        self.menu = { x = rx + 64, y = ay + 28, list = events.DO, current = a["do"], pick = function(c)
          if c.id ~= a["do"] then a["do"], a.arg, a.arg2 = c.id, c.default, c.default2; self:changed() end
        end }
      end
      if act.arg == "text" then
        self:text_field("a" .. ri .. "_" .. ai, a, "arg", rx + 212, ay, act.arg2 and 140 or 220)
      elseif act.arg == "number" then
        self:stepper(rx + 212, ay, a.arg or act.default, act.min, act.max, function(v) a.arg = v end)
      end
      if act.arg2 == "number" then
        self:stepper(rx + 360, ay, a.arg2 or act.default2, act.min2, act.max2, function(v) a.arg2 = v end)
      end
      if ui.button("x", rx + rw - 36, ay, 26, 26, { font = f }) then remove_action = ai end
      ay = ay + 32
    end
    if remove_action then table.remove(r.actions, remove_action); self:changed() end
    if ui.button("+ do", rx + 64, ay, 70, 26, { font = f }) then
      table.insert(r.actions, { ["do"] = "score", arg = 1 }); self:changed()
    end
    ry = ry + card_h + 10
  end
  if remove_rule then table.remove(self.e.rules, remove_rule); self:changed() end
  if move_rule then
    local i, j = move_rule[1], move_rule[1] + move_rule[2]
    self.e.rules[i], self.e.rules[j] = self.e.rules[j], self.e.rules[i]
    self:changed()
  end
  if copy_rule then
    local src = self.e.rules[copy_rule]
    local c = { when = src.when, arg = src.arg, arg2 = src.arg2, actions = {} }
    for k, a in ipairs(src.actions) do c.actions[k] = { ["do"] = a["do"], arg = a.arg, arg2 = a.arg2 } end
    table.insert(self.e.rules, copy_rule + 1, c)
    self:changed()
  end
  if ui.button("+ Rule", rx, ry, 100, 32, { style = "accent" }) then
    table.insert(self.e.rules, { when = "touch", arg = "coin", actions = { { ["do"] = "remove" } } })
    self:changed()
  end
  self.content_h = ry + 32 - (top + 6 - self.scroll)
  ui.scissor()
  ui.clip()
  -- a little scroll bar when it doesn't all fit
  local view = y + h - top
  if self.content_h > view then
    local bh = math.max(30, view * view / self.content_h)
    local by = top + (view - bh) * (self.scroll / math.max(1, self.content_h - view + 20))
    ui.rect("line", rx + rw + 6, by, 5, bh, 2)
  end
end

return Events
