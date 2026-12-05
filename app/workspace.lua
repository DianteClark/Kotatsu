-- The workspace: tabs for each area of a project, and the Play / Stop button.
-- Milestone 0: code is shown read-only (edit it in any editor, Kotatsu reloads it live).

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local lexer = require("runtime.lexer")
local pre = require("runtime.preprocess")
local Player = require("runtime.player")

local Workspace = {}
Workspace.__index = Workspace

local TABS = {
  { id = "code",   label = "Code" },
  { id = "sprites", label = "Sprites" },
  { id = "map",    label = "Map" },
  { id = "sfx",    label = "SFX" },
  { id = "music",  label = "Music" },
}

local COMING = {
  sprites = { "Sprite editor", "Milestone 1", "Pencil, fill, shapes, palette, layers and animation frames.\nYour sprite sheet will show up here." },
  map = { "Map editor", "Milestone 1", "Paint tiles from your sprite sheet, with layers,\nauto-tiling and object layers later on." },
  sfx = { "Sound effects", "Milestone 3", "Pitch bars plus one-click presets like jump, coin and explosion." },
  music = { "Music", "Milestone 4", "A piano roll: arrange short patterns into songs." },
}

local TOP, STATUS = 48, 28

function Workspace.new(app, project)
  local self = setmetatable({ app = app, project = project, tab = "code" }, Workspace)
  self.scroll = 0
  self.toast, self.toast_t = nil, 0
  self.check_t = 0
  self:load_code()
  return self
end

-- syntax colouring ---------------------------------------------------------------
local API = {}
for w in ([[cls pset line rect rectfill circ circfill print spr sspr btn btnp key mouse camera
  clip color time t flr ceil abs sqrt min max mid sgn sin cos atan2 rnd srand add del deli
  count all foreach sub chr ord split tostr tonum store fetch sfx music printh]]):gmatch("%S+") do
  API[w] = true
end

local function highlight(src)
  local lines = { {} }
  local tokens = lexer.tokenize(src)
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
      if piece ~= "" then
        local line = lines[#lines]
        line[#line + 1] = { piece, color }
      end
    end
  end
  return lines
end

function Workspace:load_code()
  local path = self.project.dir .. "/main.lua"
  self.code = love.filesystem.read(path) or ""
  local info = love.filesystem.getInfo(path)
  self.modtime = info and info.modtime or 0
  self.lines = highlight(self.code)
  self.tokens = pre.count_tokens(self.code)
end

-- play / stop ----------------------------------------------------------------------
function Workspace:play()
  self:load_code()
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
  -- live reload when main.lua changes on disk
  self.check_t = self.check_t + dt
  if self.check_t > 0.4 then
    self.check_t = 0
    local info = love.filesystem.getInfo(self.project.dir .. "/main.lua")
    if info and info.modtime ~= self.modtime then
      self:load_code()
      if self.player then self:play(); self:say("main.lua changed: restarted") else self:say("main.lua reloaded") end
    end
  end
  if self.player then self.player:update(dt) end
  if self.toast_t > 0 then self.toast_t = self.toast_t - dt end
end

-- drawing ----------------------------------------------------------------------
function Workspace:draw_topbar(W)
  ui.rect("panel", 0, 0, W, TOP)
  ui.rect("line", 0, TOP - 1, W, 1)
  if ui.button("Home", 10, 8, 70, 32, { style = "ghost" }) then
    self.app:go_home()
    return true
  end
  ui.text(self.project.data.name or self.project.id, 92, 14, "text", theme.font("bold", 16))

  local tw = 96
  local tx = math.floor((W - tw * #TABS) / 2)
  for i, t in ipairs(TABS) do
    if ui.button(t.label, tx + (i - 1) * tw, 0, tw, TOP, { style = "tab", active = self.tab == t.id and not self.player }) then
      self.tab = t.id
      self:stop()
    end
  end

  if self.player then
    if ui.button("Stop", W - 110, 8, 100, 32, { style = "normal" }) then self:stop() end
  else
    if ui.button("Play", W - 110, 8, 100, 32, { style = "accent" }) then self:play() end
  end
end

function Workspace:draw_code(x, y, w, h)
  ui.rect("bg", x, y, w, h)
  -- header strip
  ui.rect("panel", x, y, w, 36)
  ui.text("main.lua", x + 16, y + 9, "text", theme.font("bold", 14))
  ui.text("read-only for now. Edit in your favourite editor and Kotatsu reloads it live.",
          x + 100, y + 10, "dim", theme.font("sans", 13))
  if ui.button("Open in editor", x + w - 300, y + 4, 140, 28) then
    projects.open_in_os(projects.real_path(self.project, "main.lua"))
  end
  if ui.button("Open folder", x + w - 150, y + 4, 140, 28) then
    projects.open_in_os(projects.real_path(self.project))
  end

  local font = theme.font("mono", 15)
  local lh = 21
  local top = y + 44
  local view_h = h - 44
  local gutter = 56
  local max_scroll = math.max(0, #self.lines * lh - view_h + 20)
  if ui.inside(x, top, w, view_h) then
    self.scroll = math.max(0, math.min(max_scroll, self.scroll - ui.wheel * lh * 3))
  end
  love.graphics.setScissor(x, top, w, view_h)
  love.graphics.setFont(font)
  local first = math.max(1, math.floor(self.scroll / lh))
  local err_line = self.player and self.player.error and self.player.error.line or self.last_error_line
  for i = first, math.min(#self.lines, first + math.ceil(view_h / lh) + 1) do
    local ly = top + (i - 1) * lh - self.scroll
    if i == err_line then ui.rect(theme.hex("ff6b6b", 0.18), x, ly - 2, w, lh) end
    ui.text(tostring(i), x, ly, i == err_line and "bad" or "faint", font, "right", gutter - 14)
    local cx = x + gutter
    for _, seg in ipairs(self.lines[i]) do
      theme.set(seg[2])
      love.graphics.print(seg[1], cx, ly)
      cx = cx + font:getWidth(seg[1])
    end
  end
  love.graphics.setScissor()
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
  if id == "sprites" and self.sheet_preview == nil then
    local p = self.project.dir .. "/sprites.png"
    self.sheet_preview = love.filesystem.getInfo(p) and love.graphics.newImage(p) or false
    if self.sheet_preview then self.sheet_preview:setFilter("nearest", "nearest") end
  end
  if id == "sprites" and self.sheet_preview then
    local img = self.sheet_preview
    local s = math.floor(math.min(3, (h - ch - 120) / img:getHeight()))
    if s >= 1 then
      love.graphics.setColor(1, 1, 1)
      love.graphics.draw(img, x + (w - img:getWidth() * s) / 2, cy + ch + 20, 0, s, s)
    end
  end
end

function Workspace:draw_game(x, y, w, h)
  ui.rect(theme.hex("120f16"), x, y, w, h)
  local p = self.player
  p:render()
  local gx, gy, gw, gh = p:present(x + 16, y + 16, w - 32, h - 32)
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
      self.scroll = math.max(0, (self.last_error_line - 6) * 21)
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
  ui.text(("main.lua  ·  %d lines  ·  %s  ·  %d chars"):format(#self.lines, tok, #self.code),
          14, y + 6, "dim", theme.font("sans", 13))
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
    self:draw_code(x, y, w, h)
  else
    self:draw_coming(self.tab, x, y, w, h)
  end
  self:draw_status(W, H)
  self:draw_topbar(W)
end

function Workspace:keypressed(key)
  local ctrl = love.keyboard.isDown("lctrl", "rctrl", "lgui", "rgui")
  if key == "f5" or (ctrl and key == "r") then
    self:play()
  elseif key == "escape" and self.player then
    self:stop()
  elseif ctrl and tonumber(key) and TABS[tonumber(key)] then
    self.tab = TABS[tonumber(key)].id
    self:stop()
  end
end

return Workspace
