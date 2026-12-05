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
  for _, o in ipairs(m.objects) do
    if o.type ~= "player" and not seen[o.type] then seen[o.type] = true; self.types[#self.types + 1] = o.type end
  end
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

function Events:draw(x, y, w, h, workspace)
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
  if ui.button("Platformer", lx + 110, py, 100, 26, { style = p.move == "platformer" and "accent" or "normal", font = f }) then
    p.move = "platformer"; self:changed()
  end
  if ui.button("Top-down", lx + 216, py, 100, 26, { style = p.move == "topdown" and "accent" or "normal", font = f }) then
    p.move = "topdown"; self:changed()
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
    py = py + 32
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
  local ry = y + 56
  local remove_rule
  for ri, r in ipairs(self.e.rules) do
    local card_h = 44 + #r.actions * 32 + 36
    ui.rect("panel", rx, ry, rw, card_h, 10)
    ui.text("WHEN", rx + 14, ry + 14, "accent", theme.font("bold", 13))
    local when = events.find(events.WHEN, r.when)
    if ui.button(when.label, rx + 64, ry + 9, 140, 26, { style = "accent", font = f }) then
      local _, i = events.find(events.WHEN, r.when)
      local nxt = events.WHEN[i % #events.WHEN + 1]
      r.when, r.arg = nxt.id, nxt.default
      self:changed()
    end
    if when.arg == "text" then
      self:text_field("w" .. ri, r, "arg", rx + 212, ry + 9, 140)
    elseif when.arg == "number" then
      self:stepper(rx + 212, ry + 9, r.arg or when.default, when.min, when.max, function(v) r.arg = v end)
    end
    if ui.button("x", rx + rw - 36, ry + 9, 26, 26, { font = f }) then remove_rule = ri end
    local ay = ry + 44
    local remove_action
    for ai, a in ipairs(r.actions) do
      ui.text("DO", rx + 40, ay + 6, "good", theme.font("bold", 12))
      local act = events.find(events.DO, a["do"])
      if ui.button(act.label, rx + 64, ay, 140, 26, { font = f }) then
        local _, i = events.find(events.DO, a["do"])
        local nxt = events.DO[i % #events.DO + 1]
        a["do"], a.arg = nxt.id, nxt.default
        self:changed()
      end
      if act.arg == "text" then
        self:text_field("a" .. ri .. "_" .. ai, a, "arg", rx + 212, ay, 220)
      elseif act.arg == "number" then
        self:stepper(rx + 212, ay, a.arg or act.default, act.min, act.max, function(v) a.arg = v end)
      end
      if ui.button("x", rx + rw - 36, ay, 26, 26, { font = f }) then remove_action = ai end
      ay = ay + 32
    end
    if remove_action then table.remove(r.actions, remove_action); self:changed() end
    if ui.button("+ do", rx + 64, ay, 70, 26, { font = f }) then
      table.insert(r.actions, { ["do"] = "score", arg = 1 }); self:changed()
    end
    ry = ry + card_h + 10
    if ry > y + h - 60 then break end
  end
  if remove_rule then table.remove(self.e.rules, remove_rule); self:changed() end
  if ry < y + h - 50 and ui.button("+ Rule", rx, ry, 100, 32, { style = "accent" }) then
    table.insert(self.e.rules, { when = "touch", arg = "coin", actions = { { ["do"] = "remove" } } })
    self:changed()
  end
end

return Events
