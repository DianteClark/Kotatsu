-- The home screen: start a new project, reopen one, or try an example.

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local palette = require("runtime.palette")
local updater = require("app.updater")

local Home = {}
Home.__index = Home

function Home.new(app)
  local self = setmetatable({ app = app, t = 0 }, Home)
  self.list = projects.list()
  self.examples = projects.examples()
  self.newbox = nil          -- { text = "" } while the "new project" box is open
  self.scroll = 0
  self.art = love.graphics.newCanvas(128, 80)
  self.art:setFilter("nearest", "nearest")
  -- we reached the home screen, so this version of Kotatsu starts fine
  updater.started_ok()
  if love.filesystem.getInfo("updates/rolled-back.txt") then
    love.filesystem.remove("updates/rolled-back.txt")
    self.notice = "The last update didn't start properly, so Kotatsu went back to version " .. projects.VERSION .. "."
  end
  if updater.can_update() then updater.check() end
  return self
end

function Home:update(dt)
  self.t = self.t + dt
  updater.update()
end

-- the strip at the top right that says an update is ready (or downloading, or that something went wrong)
function Home:draw_update_banner(x, y, w)
  local st = updater.state
  local msg, button, colour
  if self.notice then msg, colour = self.notice, "dim"
  elseif st.status == "available" then
    msg, button = ("Kotatsu %s is ready to download (you have %s)"):format(st.version, projects.VERSION), "Update now"
  elseif st.status == "downloading" then
    msg = ("Downloading Kotatsu %s" .. ("."):rep(math.floor(self.t * 3) % 4)):format(st.version)
  elseif st.status == "ready" then
    msg, button = ("Kotatsu %s is downloaded. Restart to start using it."):format(st.version), "Restart now"
  elseif st.status == "error" and st.forced then
    msg, button, colour = st.error, "Try again", "dim"
  else
    return 0
  end
  local h = 52
  ui.rect("panel2", x, y, w, h, 10)
  ui.rect(colour and "line" or "accent", x, y, 5, h, 3)
  local bw = button and 130 or 0
  local f = theme.font(colour and "sans" or "bold", 14)
  ui.text(theme.fit(msg, f, w - bw - 50), x + 20, y + 17, colour or "text", f)
  if button and ui.button(button, x + w - bw - 12, y + 10, bw, 32, { style = "accent" }) then
    if st.status == "available" then updater.download()
    elseif st.status == "ready" then updater.restart()
    else st.status = "idle"; st.forced = true; updater.check(true) end
  end
  if self.notice and ui.button("OK", x + w - 72, y + 10, 60, 32) then self.notice = nil end
  return h + 16
end

-- a little pixel-art kotatsu: low table, warm blanket, mikan, tea and a sleepy cat
local function P(i) return palette.color(i) end
local function box(x, y, w, h, c) love.graphics.setColor(P(c)); love.graphics.rectangle("fill", x, y, w, h) end

function Home:draw_art()
  local t = self.t
  love.graphics.push("all")
  love.graphics.setCanvas(self.art)
  love.graphics.clear(0, 0, 0, 0)
  -- glow under the table
  for r = 30, 10, -4 do
    love.graphics.setColor(1, 0.55, 0.25, 0.05 + (30 - r) * 0.004)
    love.graphics.ellipse("fill", 64, 60, r * 1.8, r * 0.5)
  end
  -- blanket
  box(22, 40, 84, 26, 24)
  box(18, 50, 92, 18, 8)
  for x = 22, 104, 8 do box(x, 56, 4, 4, 30) end
  for x = 26, 104, 8 do box(x, 62, 4, 3, 24) end
  -- table top
  box(14, 34, 100, 8, 20)
  box(14, 34, 100, 2, 4)
  box(16, 42, 96, 2, 16)
  -- bowl of mikan
  box(30, 28, 22, 6, 6)
  box(32, 33, 18, 2, 13)
  local m = { { 33, 24 }, { 40, 22 }, { 46, 25 }, { 37, 27 } }
  for _, o in ipairs(m) do
    love.graphics.setColor(P(9)); love.graphics.circle("fill", o[1] + 2.5, o[2] + 2.5, 3.5)
    box(o[1] + 2, o[2] - 1, 1, 1, 11)
  end
  -- tea cup and steam
  box(78, 26, 10, 8, 7)
  box(79, 27, 8, 2, 3)
  box(88, 28, 2, 4, 7)
  for i = 0, 4 do
    local y = 24 - ((t * 8 + i * 4) % 18)
    local x = 82 + math.sin(t * 2 + i) * 2
    love.graphics.setColor(1, 1, 1, 0.5 * (y - 6) / 18)
    love.graphics.rectangle("fill", math.floor(x), math.floor(y), 1, 2)
  end
  -- sleepy cat on the blanket
  local breathe = math.sin(t * 2) > 0 and 1 or 0
  box(88, 48 - breathe, 16, 9 + breathe, 13)
  box(86, 46 - breathe, 7, 7, 13)
  box(86, 44 - breathe, 2, 2, 13); box(91, 44 - breathe, 2, 2, 13)
  box(87, 49 - breathe, 2, 1, 1); box(90, 49 - breathe, 2, 1, 1)
  box(102, 53, 6, 2, 13)
  -- zzz
  local z = (t * 0.7) % 1
  love.graphics.setColor(P(7)[1], P(7)[2], P(7)[3], 1 - z)
  love.graphics.rectangle("fill", 96, 40 - z * 10, 3, 1)
  love.graphics.rectangle("fill", 98, 41 - z * 10, 1, 1)
  love.graphics.rectangle("fill", 97, 42 - z * 10, 1, 1)
  love.graphics.rectangle("fill", 96, 43 - z * 10, 3, 1)
  love.graphics.pop()
end

function Home:open(p)
  projects.touch(p.id)
  self.app:open_project(p)
end

function Home:draw()
  local W, H = love.graphics.getDimensions()
  ui.rect("bg", 0, 0, W, H)

  -- left column: art, title, main buttons
  local lx, lw = 40, 400
  self:draw_art()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.art, lx + (lw - 384) / 2, 40, 0, 3, 3)
  ui.text("Kotatsu", lx, 290, "text", theme.font("bold", 44), "center", lw)
  ui.text("a cozy all-in-one game workshop", lx, 345, "dim", theme.font("sans", 16), "center", lw)

  local by = 400
  if self.newbox then
    ui.text("Name your game", lx, by, "dim", theme.font("sans", 14))
    ui.textbox(self.newbox, lx, by + 22, lw, 42, "My Game")
    if ui.button("Create", lx, by + 76, lw / 2 - 6, 40, { style = "accent" }) then self:create() end
    if ui.button("Cancel", lx + lw / 2 + 6, by + 76, lw / 2 - 6, 40) then self.newbox = nil; ui.focus = nil end
  else
    if ui.button("+  New Project", lx, by, lw, 46, { style = "accent", font = theme.font("bold", 16) }) then
      self.newbox = { text = "" }
      ui.focus = self.newbox
    end
    if ui.button("Open Projects Folder", lx, by + 58, lw, 40) then
      love.filesystem.createDirectory("projects")
      projects.open_in_os(love.filesystem.getSaveDirectory() .. "/projects")
    end
  end
  -- little settings at the bottom of the left column
  local sy = H - 76
  local fs = theme.font("sans", 12)
  if updater.can_update() then
    local on = updater.enabled()
    if ui.button(on and "Check for updates: on" or "Check for updates: off", lx, sy, 190, 28, { font = fs }) then
      updater.set_enabled(not on)
      if not on then updater.check(true) end
    end
    if ui.button("Check now", lx + 198, sy, 96, 28, { font = fs }) then
      updater.state.forced = true
      if updater.state.status ~= "downloading" and updater.state.status ~= "ready" then updater.state.status = "idle" end
      updater.check(true)
    end
    if updater.state.status == "checking" then ui.text("checking...", lx + 304, sy + 6, "faint", fs)
    elseif updater.state.status == "none" and updater.state.forced then ui.text("you're up to date", lx + 304, sy + 6, "good", fs) end
  end
  ui.text("v" .. projects.VERSION .. " · free & open source", lx, H - 34, "faint", fs, "center", lw)

  -- right side: your projects + examples
  local rx = lx + lw + 50
  local rw = W - rx - 40
  local top = 40 + self:draw_update_banner(rx, 24, rw)
  if top > 40 then top = top - 8 end
  ui.text("Your projects", rx, top, "text", theme.font("bold", 20))
  local y = top + 40
  local card_h = 58
  local list_h = math.max(card_h, H - y - 230)
  if #self.list == 0 then
    ui.rect("panel", rx, y, rw, 80, 10)
    ui.text("No projects yet. Make a new one, or start from an example below!", rx + 20, y + 30, "dim",
            theme.font("sans", 15))
    y = y + 100
  else
    love.graphics.setScissor(rx, y, rw, list_h)
    if ui.inside(rx, y, rw, list_h) then
      self.scroll = math.max(0, math.min(self.scroll - ui.wheel * 40, math.max(0, #self.list * (card_h + 10) - list_h)))
    end
    for i, p in ipairs(self.list) do
      local cy = y + (i - 1) * (card_h + 10) - self.scroll
      if cy + card_h > y and cy < y + list_h then
        local hover = ui.inside(rx, cy, rw, card_h) and ui.inside(rx, y, rw, list_h)
        if hover then ui.hand = true end
        ui.rect(hover and "hover" or "panel", rx, cy, rw, card_h, 10)
        ui.rect(i == 1 and "accent" or "line", rx, cy, 5, card_h, 3)
        ui.clip(rx, y, rw, list_h)
        if self.renaming and self.renaming.id == p.id then
          -- typing a new name
          ui.textbox(self.renaming.box, rx + 18, cy + 10, rw - 160, card_h - 20)
          if ui.button("Save", rx + rw - 132, cy + 13, 56, 32, { style = "accent" }) or self.renaming.box.committed then
            projects.rename(p, self.renaming.box.text)
            self.renaming = nil; ui.focus = nil
          elseif ui.button("Cancel", rx + rw - 70, cy + 13, 58, 32) or (ui.focus ~= self.renaming.box) then
            self.renaming = nil; ui.focus = nil
          end
        elseif self.deleting == p.id then
          ui.text(theme.fit(("Delete \"%s\" and all its files for good?"):format(p.data.name or p.id),
                  theme.font("bold", 14), rw - 230), rx + 22, cy + 20, "bad", theme.font("bold", 14))
          if ui.button("Delete", rx + rw - 192, cy + 13, 84, 32) then
            projects.delete(p.id)
            self.deleting = nil
            self.list = projects.list()
            ui.clip()
            love.graphics.setScissor()
            return
          end
          if ui.button("Keep it", rx + rw - 100, cy + 13, 88, 32, { style = "accent" }) then self.deleting = nil end
        else
          local f = theme.font("bold", 16)
          local text_w = rw - 44 - (hover and 170 or 0)
          ui.text(theme.fit(p.data.name or p.id, f, text_w), rx + 22, cy + 10, "text", f)
          local when = p.modtime > 0 and os.date("%b %d, %H:%M", p.modtime) or ""
          ui.text(theme.fit(("%dx%d · edited %s"):format(p.data.width, p.data.height, when), theme.font("sans", 12), text_w),
                  rx + 22, cy + 33, "dim", theme.font("sans", 12))
          if hover then
            local fs = theme.font("sans", 12)
            if ui.button("Rename", rx + rw - 166, cy + 15, 74, 28, { font = fs }) then
              self.renaming = { id = p.id, box = { text = p.data.name or p.id } }
              ui.focus = self.renaming.box
            end
            if ui.button("Delete", rx + rw - 86, cy + 15, 70, 28, { font = fs }) then self.deleting = p.id end
          end
          if hover and ui.clicked(rx, cy, rw, card_h) then ui.clip(); love.graphics.setScissor(); self:open(p); return end
        end
        ui.clip()
      end
    end
    love.graphics.setScissor()
    y = y + list_h + 20
  end

  ui.text("Examples", rx, y, "text", theme.font("bold", 20))
  y = y + 40
  local ew = math.floor((rw - 20) / 2)
  for i, ex in ipairs(self.examples) do
    local ex_x = rx + ((i - 1) % 2) * (ew + 20)
    local ex_y = y + math.floor((i - 1) / 2) * 90
    local hover = ui.inside(ex_x, ex_y, ew, 78)
    if hover then ui.hand = true end
    ui.rect(hover and "hover" or "panel", ex_x, ex_y, ew, 78, 10)
    ui.text(ex.name, ex_x + 18, ex_y + 12, "accent2", theme.font("bold", 16))
    ui.text(ex.about, ex_x + 18, ex_y + 36, "dim", theme.font("sans", 12), "left", ew - 36)
    if ui.clicked(ex_x, ex_y, ew, 78) then
      local p = projects.from_example(ex.id)
      self:open(p)
      return
    end
  end
end

function Home:create()
  local p = projects.create(self.newbox.text ~= "" and self.newbox.text or "My Game")
  self.newbox = nil
  ui.focus = nil
  self:open(p)
end

function Home:keypressed(key)
  if key == "escape" then self.deleting = nil end
  if self.newbox then
    if key == "return" or key == "kpenter" then self:create()
    elseif key == "escape" then self.newbox = nil; ui.focus = nil end
  end
end

return Home
