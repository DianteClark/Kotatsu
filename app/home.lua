-- The home screen: start a new project, reopen one, or try an example.

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local palette = require("runtime.palette")
local updater = require("app.updater")
local history = require("app.history")
local lessons = require("app.lessons")
local shortcuts = require("app.shortcuts_dialog")
local library = require("app.library")

local Home = {}
Home.__index = Home

-- shown once on the home screen after updating to this version (keep it short and friendly)
local WHATS_NEW = {
  ["0.13.0"] = {
    "Learn: 30 lessons from your first line to Master Game Dev, and Run ▸ for guide examples.",
    "The Library (Ctrl+L): name sprites and sounds, see where they're used, packs and templates.",
    "Paint collision in the Map, scenes with doors, big sprites, and screen and colour presets.",
    "The game kit: say(), menu(), machine(), path(), save slots, t() translations and light().",
    "Watch a crash again, a speed report, the Sound lab, notes, a tour, and tidier panels.",
  },
  ["0.12.1"] = {
    "Games use a cleaner, easier-to-read font (Monogram).",
  },
  ["0.12.0"] = {
    "Press F1 in a project: the whole guide, right beside your work.",
    "Lessons that check your work, and jam ideas when you're stuck.",
    "Time machine, project .zip files and Export for the web (in Settings).",
    "Pictures of your games here, readable text, and your own keyboard shortcuts.",
  },
}

function Home.new(app)
  local self = setmetatable({ app = app, t = 0, kind = "home" }, Home)
  palette.apply(nil)     -- Kotatsu's usual colours (a project may have had its own)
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
  -- first time on this version? (only people coming from an older one get the "what's new" note)
  local s = projects.settings()
  if s.seen_version ~= projects.VERSION then
    if s.seen_version or #self.list > 0 then self.whats_new = Home.news_since(s.seen_version) end
    s.seen_version = projects.VERSION
    projects.save_settings(s)
  end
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
  elseif self.whats_new then
    return self:draw_whats_new(x, y, w)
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

-- the notes for every version newer than the one you last saw, newest first (at most 6 lines)
function Home.news_since(seen)
  local versions = {}
  for v in pairs(WHATS_NEW) do
    if (not seen or updater.newer(v, seen)) and not updater.newer(v, projects.VERSION) then versions[#versions + 1] = v end
  end
  table.sort(versions, function(a, b) return updater.newer(a, b) end)
  local lines = {}
  for _, v in ipairs(versions) do
    for _, l in ipairs(WHATS_NEW[v]) do
      if #lines < 6 then lines[#lines + 1] = l end
    end
  end
  return #lines > 0 and lines or nil
end

function Home:draw_whats_new(x, y, w)
  local f, fb = theme.font("sans", 13), theme.font("bold", 15)
  local lh = 21
  local h = 46 + #self.whats_new * lh + 8
  ui.rect("panel2", x, y, w, h, 10)
  ui.rect("accent", x, y, 5, h, 3)
  ui.text("New in Kotatsu " .. projects.VERSION, x + 20, y + 14, "text", fb)
  for i, line in ipairs(self.whats_new) do
    ui.text("•", x + 22, y + 40 + (i - 1) * lh, "accent", f)
    ui.text(theme.fit(line, f, w - 200), x + 38, y + 40 + (i - 1) * lh, "dim", f)
  end
  if ui.button("Try a lesson", x + w - 142, y + 12, 130, 30, { style = "accent", font = theme.font("bold", 13) }) then
    self.whats_new = nil
    self:open(lessons.continue(self.list))
    return 0
  end
  if ui.button("Got it", x + w - 142, y + 48, 130, 30, { font = f }) then self.whats_new = nil end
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

-- a project's picture (thumb.png, saved when you stop playing). Kept until the file changes.
function Home:thumb(path)
  self.thumbs = self.thumbs or {}
  local info = love.filesystem.getInfo(path)
  if not info then return nil end
  local t = self.thumbs[path]
  if not t or t.modtime ~= info.modtime then
    local ok, img = pcall(love.graphics.newImage, path)
    if not ok then return nil end
    img:setFilter("nearest", "nearest")
    t = { img = img, modtime = info.modtime }
    self.thumbs[path] = t
  end
  return t.img
end

-- the picture, fitted into a box (or the first letter of the name when there's no picture yet)
function Home:draw_thumb(path, name, x, y, w, h)
  local img = self:thumb(path)
  ui.rect("bg", x, y, w, h, 6)
  if img then
    local s = math.min(w / img:getWidth(), h / img:getHeight())
    local iw, ih = img:getWidth() * s, img:getHeight() * s
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(img, x + (w - iw) / 2, y + (h - ih) / 2, 0, s, s)
  else
    local letter = (name or "?"):match("[%w]") or "?"
    ui.text(letter:upper(), x, y + h / 2 - 13, "faint", theme.font("bold", 22), "center", w)
  end
end

function Home:open(p)
  projects.touch(p.id)
  self.app:open_project(p)
end

function Home:draw()
  local W, H = ui.width(), ui.height()
  ui.disabled = shortcuts.open
  self:draw_home(W, H)
  ui.disabled = false
  shortcuts.draw(W, H)
end

function Home:draw_home(W, H)
  ui.rect("bg", 0, 0, W, H)

  -- left column: art, title, main buttons (smaller art on small windows, so nothing overlaps)
  local small = H < 680 or W < 1100
  local lx, lw = 40, small and 340 or 400
  local scale = small and 2 or 3
  self:draw_art()
  love.graphics.setColor(1, 1, 1, 1)
  local art_y = small and 24 or 40
  love.graphics.draw(self.art, lx + (lw - 128 * scale) / 2, art_y, 0, scale, scale)
  local ty = art_y + 80 * scale + (small and 2 or 10)
  ui.text("Kotatsu", lx, ty, "text", theme.font("bold", small and 36 or 44), "center", lw)
  ui.text("a cozy all-in-one game workshop", lx, ty + (small and 46 or 55), "dim", theme.font("sans", small and 14 or 16), "center", lw)

  local by = ty + (small and 82 or 110)
  if self.newbox then
    self:draw_newbox(lx, by, lw)
  else
    if ui.button("+  New Project", lx, by, lw, 46, { style = "accent", font = theme.font("bold", 16) }) then
      self.newbox = { text = "" }
      self.new_template, self.templates = nil, library.templates()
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
  if not self.newbox then           -- (the new-project box needs the room)
    self:draw_theme_picker(lx, sy - 44)
    self:draw_size_picker(lx, sy - 80)
    self:draw_comfort(lx, sy - 116, lw)
  end
  if updater.can_update() and not self.newbox then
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
  if not self.newbox then
    ui.text("v" .. projects.VERSION .. " · free & open source", lx, H - 34, "faint", fs, "center", lw)
  end

  -- right side: your projects + examples
  local rx = lx + lw + (small and 36 or 50)
  local rw = W - rx - 40
  local top = 40 + self:draw_update_banner(rx, 24, rw)
  if top > 40 then top = top - 8 end
  ui.text("Your projects", rx, top, "text", theme.font("bold", 20))
  if ui.button("Learn ▸", rx + rw - 150, top - 4, 150, 30, { style = "ghost", font = theme.font("sans", 13),
      tip = "Hands-on lessons from your first line of code to Master Game Dev (carries on where you left off)" }) then
    self:open(lessons.continue(self.list))
    return
  end
  -- lots of projects? a search box to find one, and a choice of order (most recent first, or A to Z)
  local shown = self.list
  if #self.list > 6 then
    self.search = self.search or { text = "" }
    if self.sort == nil then self.sort = projects.settings().home_sort or "recent" end
    local by_name = self.sort == "name"
    local sw = math.min(240, rw - 360 - 96)
    if sw > 100 then
      ui.textbox(self.search, rx + rw - 160 - sw, top - 4, sw, 30, "find a project…")
      if ui.button(by_name and "A–Z" or "Recent", rx + rw - 160 - sw - 92, top - 4, 84, 30,
          { style = "ghost", font = theme.font("sans", 13), tip = by_name and "Sorted by name: click for most recent first"
            or "Most recent first: click to sort by name" }) then
        self.sort = by_name and "recent" or "name"
        local settings = projects.settings()
        settings.home_sort = self.sort
        projects.save_settings(settings)
        by_name = not by_name
      end
    end
    local q = self.search.text:lower()
    shown = {}
    for _, p in ipairs(self.list) do
      if q == "" or (p.data.name or p.id):lower():find(q, 1, true) then shown[#shown + 1] = p end
    end
    if by_name then
      table.sort(shown, function(a, b) return (a.data.name or a.id):lower() < (b.data.name or b.id):lower() end)
    end
  end
  local y = top + 40
  local card_h = 58
  -- the project list gets whatever room the examples leave (it scrolls)
  -- (with a few projects of your own, the examples fold away to one line: click to see them)
  if self.show_examples == nil then self.show_examples = #self.list < 3 end
  local ex_rows = math.ceil(#self.examples / 2)
  local examples_h = self.show_examples and (40 + ex_rows * 90 + 20) or 60
  local list_h = math.max(card_h, H - y - 20 - examples_h)
  if #shown > 0 then list_h = math.min(list_h, #shown * (card_h + 10) - 10) end
  if #shown == 0 and #self.list > 0 then
    ui.text("No project has \"" .. self.search.text .. "\" in its name.", rx + 4, y + 10, "dim", theme.font("sans", 14))
    y = y + 50
  elseif #self.list == 0 then
    ui.rect("panel", rx, y, rw, 80, 10)
    ui.text("No projects yet. Make a new one, start from an example below, or learn with the lessons!", rx + 20, y + 14,
            "dim", theme.font("sans", 15), "left", rw - 220)
    if ui.button("Start lesson 1", rx + rw - 180, y + 22, 160, 36, { style = "accent" }) then
      self:open(lessons.start("hello"))
      return
    end
    y = y + 100
  else
    ui.scissor(rx, y, rw, list_h)
    if ui.inside(rx, y, rw, list_h) then
      self.scroll = math.max(0, math.min(self.scroll - ui.wheel * 40, math.max(0, #shown * (card_h + 10) - list_h)))
    end
    for i, p in ipairs(shown) do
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
            ui.scissor()
            return
          end
          if ui.button("Keep it", rx + rw - 100, cy + 13, 88, 32, { style = "accent" }) then self.deleting = nil end
        else
          local f = theme.font("bold", 16)
          self:draw_thumb(p.dir .. "/thumb.png", p.data.name or p.id, rx + 16, cy + 6, 82, card_h - 12)
          local tx = rx + 112
          local text_w = rw - 124 - (hover and 234 or 0)
          ui.text(theme.fit(p.data.name or p.id, f, text_w), tx, cy + 10, "text", f)
          local when = p.modtime > 0 and os.date("%b %d, %H:%M", p.modtime) or ""
          local what = p.data.lesson and "lesson" or (p.data.mode == "events" and "code-free" or nil)
          ui.text(theme.fit(("%s%dx%d · edited %s"):format(what and (what .. " · ") or "", p.data.width, p.data.height, when),
                  theme.font("sans", 12), text_w), tx, cy + 33, "dim", theme.font("sans", 12))
          if hover then
            local fs12 = theme.font("sans", 12)
            if ui.button("Copy", rx + rw - 230, cy + 15, 58, 28, { font = fs12, tip = "Make a copy of this project" }) then
              local q = history.duplicate(p)
              self.list = projects.list()
              self.notice = "Made \"" .. (q.data.name or q.id) .. "\""
            end
            if ui.button("Rename", rx + rw - 166, cy + 15, 74, 28, { font = fs12 }) then
              self.renaming = { id = p.id, box = { text = p.data.name or p.id } }
              ui.focus = self.renaming.box
            end
            if ui.button("Delete", rx + rw - 86, cy + 15, 70, 28, { font = fs12 }) then self.deleting = p.id end
          end
          if hover and ui.clicked(rx, cy, rw, card_h) then ui.clip(); ui.scissor(); self:open(p); return end
        end
        ui.clip()
      end
    end
    ui.scissor()
    y = y + list_h + 20
  end

  local ef = theme.font("bold", 20)
  local label = (self.show_examples and "▾ " or "▸ ") .. "Examples"
  ui.text(label, rx, y, "text", ef)
  if not self.show_examples then
    ui.text(#self.examples .. " games to open, play and change", rx + ef:getWidth(label) + 14, y + 6, "faint", theme.font("sans", 13))
  end
  local ehover = ui.inside(rx, y - 4, rw, 32)
  if ehover then ui.hand = true end
  ui.tip(self.show_examples and "Fold the examples away" or "Show the examples", rx, y - 4, ef:getWidth(label) + 10, 32)
  if ui.clicked(rx, y - 4, rw, 32) then self.show_examples = not self.show_examples end
  if not self.show_examples then return end
  y = y + 40
  local ew = math.floor((rw - 20) / 2)
  -- cards get a little shorter when the window is small, so they all fit
  local rows = math.ceil(#self.examples / 2)
  local pitch = math.max(62, math.min(90, math.floor((H - y - 16) / math.max(1, rows))))
  local ch = pitch - 12
  local two_lines = ch >= 70
  for i, ex in ipairs(self.examples) do
    local ex_x = rx + ((i - 1) % 2) * (ew + 20)
    local ex_y = y + math.floor((i - 1) / 2) * pitch
    local hover = ui.inside(ex_x, ex_y, ew, ch)
    if hover then ui.hand = true end
    ui.rect(hover and "hover" or "panel", ex_x, ex_y, ew, ch, 10)
    local pic = ew > 330 and math.floor((ch - 16) * 16 / 9) or 0          -- (no picture when the cards are narrow)
    if pic > 0 then self:draw_thumb("examples/" .. ex.id .. "/thumb.png", ex.name, ex_x + 10, ex_y + 8, math.floor((ch - 16) * 16 / 9), ch - 16) end
    local tx, tw = ex_x + 18 + pic, ew - 36 - pic
    ui.text(theme.fit(ex.name, theme.font("bold", 16), tw), tx, ex_y + (two_lines and 12 or 9), "accent2", theme.font("bold", 16))
    local fs12 = theme.font("sans", 12)
    local _, wrapped = fs12:getWrap(ex.about, tw)
    local keep = two_lines and 2 or 1
    if #wrapped > keep then
      wrapped[keep] = theme.fit(wrapped[keep] .. "…", fs12, tw)
      for j = #wrapped, keep + 1, -1 do wrapped[j] = nil end
    end
    ui.text(table.concat(wrapped, "\n"), tx, ex_y + (two_lines and 36 or 34), "dim", fs12)
    if ui.clicked(ex_x, ex_y, ew, ch) then
      local p = projects.from_example(ex.id)
      self:open(p)
      return
    end
  end
end

-- the New Project box: a name, then what to start from (blank, or one of your templates), then for a blank
-- project the sprite size, screen and colours
function Home:draw_newbox(lx, by, lw)
  local fs = theme.font("sans", 12)
  ui.text("Name your game", lx, by, "dim", theme.font("sans", 14))
  ui.textbox(self.newbox, lx, by + 22, lw, 42, "My Game")
  local y = by + 70
  self.templates = self.templates or library.templates()
  if #self.templates > 0 then
    ui.text("start", lx, y + 6, "dim", fs)
    local fl = ui.flow(lx + 56, y, lw - 56, 26, 4)
    local choices = { { name = "Blank" } }
    for _, t in ipairs(self.templates) do choices[#choices + 1] = t end
    for _, t in ipairs(choices) do
      local label = theme.fit(t.name, fs, lw - 80)
      local bwid = fs:getWidth(label) + 16
      local bx, byy = fl:place(bwid)
      if ui.button(label, bx, byy, bwid, 26, { font = fs, style = self.new_template == t.id and "accent" or "normal",
          tip = t.id and ("Start from your template \"" .. t.name .. "\"") or "A fresh project with a little starter" }) then
        self.new_template = t.id
      end
    end
    y = fl:bottom() + 8
  end
  if self.new_template then
    ui.text("The template brings its own sprites, screen and colours.", lx, y + 4, "faint", fs, "left", lw)
    y = y + 30
  else
    -- how big are the sprites? (can't be changed later, so it's asked now)
    ui.text("sprites", lx, y + 6, "dim", fs)
    local sizes = { { 8, "8x8 tiny" }, { 16, "16x16" }, { 32, "32x32 big" } }
    local bw = math.floor((lw - 60) / 3)
    for i, sz in ipairs(sizes) do
      if ui.button(sz[2], lx + 56 + (i - 1) * (bw + 2), y, bw, 28,
          { font = fs, style = (self.new_size or 16) == sz[1] and "accent" or "normal",
            tip = ({ "Tiny sprites, like PICO-8: quick to draw", "The usual size: room for detail, still quick",
                     "Big, detailed sprites" })[i] }) then
        self.new_size = sz[1]
      end
    end
    -- the screen size and the colours (both can be changed later in Settings)
    local fl = ui.flow(lx + 56, y + 34, lw - 56, 26, 4)
    ui.text("screen", lx, y + 40, "dim", fs)
    for i, sc in ipairs(projects.SCREENS) do
      local bwid = fs:getWidth(sc[3]) + 16
      local bx, byy = fl:place(bwid)
      if ui.button(sc[3], bx, byy, bwid, 26, { font = fs, style = (self.new_screen or 1) == i and "accent" or "normal", tip = sc[4] }) then
        self.new_screen = i
      end
    end
    local cy2 = fl:bottom() + 8
    ui.text("colours", lx, cy2 + 6, "dim", fs)
    fl = ui.flow(lx + 56, cy2, lw - 56, 26, 4)
    for _, pr in ipairs(palette.PRESETS) do
      local bwid = fs:getWidth(pr.name) + 16
      local bx, byy = fl:place(bwid)
      if ui.button(pr.name, bx, byy, bwid, 26, { font = fs, style = (self.new_colors or "kotatsu") == pr.id and "accent" or "normal",
          tip = pr.about }) then
        self.new_colors = pr.id
      end
    end
    y = fl:bottom() + 12
  end
  if ui.button("Create", lx, y, lw / 2 - 6, 40, { style = "accent" }) then self:create() end
  if ui.button("Cancel", lx + lw / 2 + 6, y, lw / 2 - 6, 40) then self.newbox = nil; ui.focus = nil end
end

-- one little swatch per theme: its background with a dot of its accent colour
function Home:draw_theme_picker(x, y)
  local fs = theme.font("sans", 12)
  ui.text("Theme", x, y + 8, "dim", fs)
  local sx = x + 52
  local hovered
  for i, t in ipairs(theme.THEMES) do
    local cx = sx + (i - 1) * 34
    local bg, acc = theme.hex(t.c.bg), theme.hex(t.c.accent)
    local on = theme.current == t.id
    local hover = ui.inside(cx, y, 28, 28)
    if hover then ui.hand = true; hovered = t.name end
    theme.set(on and "accent" or (hover and "dim" or "line"))
    love.graphics.circle("fill", cx + 14, y + 14, 14)
    love.graphics.setColor(bg)
    love.graphics.circle("fill", cx + 14, y + 14, 11.5)
    love.graphics.setColor(acc)
    love.graphics.circle("fill", cx + 14, y + 14, 5)
    if ui.clicked(cx, y, 28, 28) then theme.choose(t.id) end
  end
  ui.text(hovered or (theme.THEMES_BY_ID[theme.current] or {}).name or "", sx + #theme.THEMES * 34 + 6, y + 8, "faint", fs)
end

-- "UI size  -  100%  +": makes all of Kotatsu bigger or smaller (Ctrl+= / Ctrl+- do the same anywhere)
function Home:draw_size_picker(x, y)
  local fs = theme.font("sans", 12)
  ui.text("UI size", x, y + 7, "dim", fs)
  if ui.button("-", x + 52, y, 28, 26, { font = fs, tip = "Smaller (Ctrl+-)" }) then
    theme.set_ui_size(math.floor((theme.ui_size - 0.1) * 10 + 0.5) / 10)
  end
  local pct = math.floor(theme.ui_size * 100 + 0.5) .. "%"
  if math.abs(ui.scale - theme.ui_size) > 0.01 then pct = pct .. " (window too small)" end
  if ui.button("+", x + 84, y, 28, 26, { font = fs, tip = "Bigger (Ctrl+=)" }) then
    theme.set_ui_size(math.floor((theme.ui_size + 0.1) * 10 + 0.5) / 10)
  end
  ui.text(pct, x + 120, y + 7, "faint", fs)
end

-- readable text and keyboard shortcuts
function Home:draw_comfort(x, y, w)
  local fs = theme.font("sans", 12)
  if ui.button(theme.readable and "Readable text: on" or "Readable text: off", x, y, 150, 26, { font = fs,
      style = theme.readable and "accent" or "normal",
      tip = "Atkinson Hyperlegible: letters made to be hard to mix up (l, I, 1, O, 0). Easier on tired eyes too." }) then
    theme.set_readable(not theme.readable)
  end
  local kw = math.floor((w - 158 - 8) / 2)
  if ui.button(ui.nav.on and "Tab keys: on" or "Tab keys: off", x + 158, y, kw, 26, { font = fs,
      style = ui.nav.on and "accent" or "normal",
      tip = "Move between buttons with Tab (Shift+Tab goes back) and press them with Enter or Space. " ..
            "In the code editor, Ctrl+Tab." }) then
    ui.nav.on = not ui.nav.on
    local st = projects.settings()
    st.keyboard_nav = ui.nav.on
    projects.save_settings(st)
  end
  if ui.button("Shortcuts", x + 166 + kw, y, kw, 26, { font = fs,
      tip = "See and change the keys for Play, Save, the guide…" }) then
    shortcuts.show()
  end
end

function Home:create()
  local name = self.newbox.text ~= "" and self.newbox.text or "My Game"
  local p
  if self.new_template then
    p = library.from_template(self.new_template, name)
  else
    local sc = projects.SCREENS[self.new_screen or 1]
    p = projects.create(name, self.new_size or 16,
      { width = sc[1], height = sc[2], colors = palette.preset(self.new_colors or "kotatsu") })
  end
  self.newbox = nil
  ui.focus = nil
  self:open(p)
end

-- a project .zip dropped on the home screen becomes a new project
function Home:filedropped(file)
  local path = file:getFilename()
  if not path:lower():match("%.zip$") then
    self.notice = "Drop a project .zip here to add it (pictures and sounds go into an open project)"
    return
  end
  file:open("r")
  local bytes = file:read()
  file:close()
  local p, why = history.import_zip(bytes, path:match("[^/\\]+$"))
  self.list = projects.list()
  self.notice = p and ("Added \"" .. (p.data.name or p.id) .. "\"") or ("Couldn't open it: " .. why)
end

function Home:keypressed(key)
  if key == "escape" then self.deleting = nil end
  if self.newbox then
    if key == "return" or key == "kpenter" then self:create()
    elseif key == "escape" then self.newbox = nil; ui.focus = nil end
  end
end

return Home
