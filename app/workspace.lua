-- The workspace: one tab per area of a project, plus Play / Stop.
--
-- Ctrl+S saves everything. Pressing Play (or F5) saves first, then runs the game.
-- Ctrl+1..5 switch tabs. Esc stops the game.

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local pre = require("runtime.preprocess")
local Player = require("runtime.player")
local CodeEditor = require("app.editors.code")
local SpriteEditor = require("app.editors.sprite")
local MapEditor = require("app.editors.map")

local Workspace = {}
Workspace.__index = Workspace

local TABS = {
  { id = "code", label = "Code" },
  { id = "sprites", label = "Sprites" },
  { id = "map", label = "Map" },
  { id = "sfx", label = "SFX" },
  { id = "music", label = "Music" },
}

local COMING = {
  sfx = { "Sound effects", "Milestone 3", "Pitch bars plus one-click presets like jump, coin and explosion." },
  music = { "Music", "Milestone 4", "A piano roll: arrange short patterns into songs." },
}

local TOP, STATUS = 48, 28

function Workspace.new(app, project)
  local self = setmetatable({ app = app, project = project, tab = "code" }, Workspace)
  self.toast, self.toast_t = nil, 0
  self.check_t = 0
  self.code = CodeEditor.new(project.dir .. "/main.lua")
  self.sprites = SpriteEditor.new(project)
  self.map = MapEditor.new(project)
  self.tokens = pre.count_tokens(self.code:text())
  return self
end

function Workspace:editor()
  if self.tab == "code" then return self.code end
  if self.tab == "sprites" then return self.sprites end
  if self.tab == "map" then return self.map end
end

function Workspace:dirty()
  return self.code.dirty or self.sprites.dirty or self.map.dirty
end

function Workspace:save_all(quiet)
  local any = self.code:save()
  any = self.sprites:save() or any
  any = self.map:save() or any
  if any and not quiet then self:say("Saved") end
end

function Workspace:set_tab(id)
  if self.tab == "sprites" and id == "map" then self.map:reload_sheet(self.sprites.data) end
  self.tab = id
  self:stop()
end

-- play / stop ----------------------------------------------------------------------
function Workspace:play()
  self:save_all(true)
  self.player = Player.new(self.project)
  self.player.focused = true
end

function Workspace:stop()
  self.player = nil
end

function Workspace:say(msg)
  self.toast, self.toast_t = msg, 2.5
end

function Workspace:update(dt)
  -- someone edited main.lua outside Kotatsu?
  self.check_t = self.check_t + dt
  if self.check_t > 0.4 then
    self.check_t = 0
    local r = self.code:check_external()
    if r == "reloaded" then
      if self.player then self:play(); self:say("main.lua changed: restarted") else self:say("main.lua reloaded") end
    elseif r == "conflict" then
      self:say("main.lua changed on disk, but you have unsaved edits here (Ctrl+S keeps yours)")
    end
  end
  self.tokens = self.code.dirty and pre.count_tokens(self.code:text()) or self.tokens
  if self.player then
    self.player:update(dt)
  elseif self.tab == "map" then
    self.map:update(dt)
  end
  if self.toast_t > 0 then self.toast_t = self.toast_t - dt end
end

-- drawing ----------------------------------------------------------------------
function Workspace:draw_topbar(W)
  ui.rect("panel", 0, 0, W, TOP)
  ui.rect("line", 0, TOP - 1, W, 1)
  if ui.button("Home", 10, 8, 70, 32, { style = "ghost" }) then
    self:save_all(true)
    self.app:go_home()
    return
  end
  local name = self.project.data.name or self.project.id
  ui.text(name, 92, 14, "text", theme.font("bold", 16))
  if self:dirty() then
    local nx = 92 + theme.font("bold", 16):getWidth(name) + 10
    theme.set("accent"); love.graphics.circle("fill", nx + 4, 24, 4)
  end

  local tw = 96
  local tx = math.floor((W - tw * #TABS) / 2)
  for i, t in ipairs(TABS) do
    if ui.button(t.label, tx + (i - 1) * tw, 0, tw, TOP, { style = "tab", active = self.tab == t.id and not self.player }) then
      self:set_tab(t.id)
    end
  end

  if self.player then
    if ui.button("Stop", W - 110, 8, 100, 32) then self:stop() end
  else
    if ui.button("Play", W - 110, 8, 100, 32, { style = "accent" }) then self:play() end
  end
end

function Workspace:draw_coming(id, x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local info = COMING[id]
  local cw, ch = 520, 200
  local cx, cy = x + (w - cw) / 2, y + (h - ch) / 2 - 20
  ui.rect("panel", cx, cy, cw, ch, 14)
  ui.text(info[1], cx, cy + 34, "text", theme.font("bold", 24), "center", cw)
  ui.text("coming in " .. info[2], cx, cy + 74, "accent", theme.font("bold", 14), "center", cw)
  ui.text(info[3], cx + 30, cy + 110, "dim", theme.font("sans", 15), "center", cw - 60)
end

function Workspace:draw_game(x, y, w, h)
  ui.rect(theme.hex("120f16"), x, y, w, h)
  local p = self.player
  p:render()
  p:present(x + 16, y + 16, w - 32, h - 32)
  ui.text("F5 restart  ·  Esc stop", x + 16, y + h - 26, "faint", theme.font("sans", 12))
  if p.error then
    self.last_error_line = p.error.line
    local cw, ch = math.min(640, w - 40), 190
    local cx, cy = x + (w - cw) / 2, y + (h - ch) / 2
    ui.rect(theme.hex("2b1d24", 0.97), cx, cy, cw, ch, 12)
    ui.border("bad", cx, cy, cw, ch, 12)
    ui.text("Oops! Your game hit an error", cx + 24, cy + 20, "bad", theme.font("bold", 18))
    local where = p.error.line and ("Line " .. p.error.line .. ": ") or ""
    ui.text(where .. p.error.message, cx + 24, cy + 56, "text", theme.font("mono", 14), "left", cw - 48)
    if #p.error.where > 1 then
      ui.text("called from " .. table.concat(p.error.where, " < ", 2), cx + 24, cy + 104, "dim",
              theme.font("sans", 12), "left", cw - 48)
    end
    if p.error.line and ui.button("Show in code", cx + 24, cy + ch - 50, 150, 34, { style = "accent" }) then
      self:stop()
      self.tab = "code"
      self.code:goto_line(self.last_error_line)
    end
    if ui.button("Restart", cx + 186, cy + ch - 50, 110, 34) then self:play() end
  end
end

function Workspace:draw_status(W, H)
  local y = H - STATUS
  ui.rect("panel", 0, y, W, STATUS)
  ui.rect("line", 0, y, W, 1)
  local lim = self.project.data.limits or {}
  local tok = ("%d tokens"):format(self.tokens)
  if lim.enabled then tok = ("%d / %d tokens"):format(self.tokens, lim.tokens or 8192) end
  local left = ("main.lua  ·  %d lines  ·  %s"):format(#self.code.lines, tok)
  if self.tab == "code" and not self.player then
    left = left .. ("  ·  line %d, col %d"):format(self.code.cy, self.code.cx + 1)
  end
  ui.text(left, 14, y + 6, "dim", theme.font("sans", 13))
  local right = ("%dx%d  ·  limits %s  ·  Kotatsu %s"):format(self.project.data.width, self.project.data.height,
          lim.enabled and "on" or "off", projects.VERSION)
  ui.text(right, 0, y + 6, "faint", theme.font("sans", 13), "right", W - 14)
  if self.toast and self.toast_t > 0 then
    local f = theme.font("bold", 13)
    local tw = f:getWidth(self.toast) + 28
    ui.rect("accent", (W - tw) / 2, y - 40, tw, 30, 8)
    ui.text(self.toast, (W - tw) / 2, y - 33, theme.hex("2a1d14"), f, "center", tw)
  end
end

function Workspace:draw()
  local W, H = love.graphics.getDimensions()
  ui.rect("bg", 0, 0, W, H)
  local x, y, w, h = 0, TOP, W, H - TOP - STATUS
  if self.player then
    self:draw_game(x, y, w, h)
  elseif self.tab == "code" then
    self.code:draw(x, y, w, h, self.last_error_line)
  elseif self.tab == "sprites" then
    self.sprites:draw(x, y, w, h)
  elseif self.tab == "map" then
    self.map:draw(x, y, w, h)
  else
    self:draw_coming(self.tab, x, y, w, h)
  end
  self:draw_status(W, H)
  self:draw_topbar(W)
end

function Workspace:keypressed(key)
  local ctrl = ui.ctrl()
  if key == "f5" or (ctrl and key == "r") then
    self:play()
  elseif key == "escape" and self.player then
    self:stop()
  elseif ctrl and key == "s" then
    self:save_all()
  elseif ctrl and tonumber(key) and TABS[tonumber(key)] then
    self:set_tab(TABS[tonumber(key)].id)
  elseif not self.player then
    if self.tab == "code" then self.last_error_line = nil end
    local ed = self:editor()
    if ed and ed.keypressed then ed:keypressed(key) end
  end
end

function Workspace:textinput(t)
  if self.player then return end
  local ed = self:editor()
  if ed and ed.textinput then ed:textinput(t) end
end

return Workspace
