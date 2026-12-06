-- The Guide panel: sits on the right of the workspace (F1 or the Guide button).
-- Four pages: Read (the whole guide, searchable), Learn (courses of hands-on lessons, with "Check my work"),
-- Jam (a random idea to make a game about, with an optional timer) and Notes (this project's notes and to-dos).

local ui = require("ui.ui")
local theme = require("ui.theme")
local guide = require("app.guide")
local lessons = require("app.lessons")
local projects = require("app.projects")
local history = require("app.history")
local guide_run = require("app.guide_run")
local code_tools = require("app.code_tools")

local Panel = {}
Panel.__index = Panel

local PAD = 16

function Panel.new(ws)
  local self = setmetatable({ ws = ws }, Panel)
  self.page = ws.project.data.lesson and "lessons" or "read"
  self.search = { text = "" }
  self.scroll = { read = 0, lessons = 0, jam = 0, notes = 0 }
  self.chapter = nil         -- the chapter being read (nil = the list of chapters)
  self.layouts = {}
  self.idea = ws.project.data.jam or guide.jam_idea()
  self.keep = {}
  self.jam_minutes = 60
  return self
end

-- text layout --------------------------------------------------------------------------------------
local function fonts(size)
  return {
    plain = theme.font("sans", size), bold = theme.font("bold", size), soft = theme.font("sans", size),
    link = theme.font("sans", size), code = theme.font("mono", size - 1),
  }
end

-- wrap styled text into lines of pieces { text, x, style, url } that fit in w
local function wrap(text, w, size)
  local f = fonts(size)
  local lines = {}
  for para in (text .. "\n"):gmatch("(.-)\n") do
    local line, x = {}, 0
    local spaced = false     -- did the last word end with a space?
    for ri, r in ipairs(guide.runs(para)) do
      local t, style, url = r[1], r[2], r[3]
      local font = f[style] or f.plain
      local space = font:getWidth(" ")
      local glued = not t:match("^%s") and x > 0 and not spaced   -- this run's first word touches the last one ("word**.")
      if t:match("^%s") and x > 0 then x = x + space end
      for word, sp in t:gmatch("(%S+)(%s*)") do
        local ww = font:getWidth(word)
        if x + ww > w and x > 0 then
          local carry = glued and #line > 1 and table.remove(line)   -- take the word it touches along
          lines[#lines + 1] = line
          line, x = {}, 0
          if carry then
            local cw = (f[carry[3]] or f.plain):getWidth(carry[1])
            carry[2] = 0
            line[1], x = carry, cw
          end
        end
        glued = false
        local prev = line[#line]
        if style == "code" and prev and prev[5] == ri then
          prev[1] = prev[1] .. " " .. word       -- code stays in one piece (one box) on a line
        else
          line[#line + 1] = { word, x, style, url, ri }
        end
        x = x + ww
        spaced = sp ~= ""
        if spaced then x = x + space end
      end
    end
    lines[#lines + 1] = line
  end
  return lines, math.floor(f.plain:getHeight() * 1.4)
end

local STYLE_COLOUR = { plain = "text", bold = "text", soft = "dim", link = "accent", code = "text" }

local function draw_lines(lines, lh, x, y, size, colour)
  local f = fonts(size)
  for i, line in ipairs(lines) do
    local ly = y + (i - 1) * lh
    for _, p in ipairs(line) do
      local font = f[p[3]] or f.plain
      if p[3] == "code" then
        ui.rect("panel2", x + p[2] - 2, ly - 1, font:getWidth(p[1]) + 4, lh - 3, 3)
      end
      ui.text(p[1], x + p[2], ly + (p[3] == "code" and 1 or 0), colour or STYLE_COLOUR[p[3]] or "text", font)
      if p[3] == "link" and p[4] then
        local pw = font:getWidth(p[1])
        ui.rect("accent", x + p[2], ly + font:getHeight(), pw, 1)
        if ui.inside(x + p[2], ly, pw, lh) then ui.hand = true end
        if ui.clicked(x + p[2], ly, pw, lh) and p[4]:match("^https?://") then love.system.openURL(p[4]) end
      end
    end
  end
end

-- a chapter laid out for a width: a list of items { kind, y, h, ... }
local function layout(chapter, w)
  local items, y = {}, 0
  local size = 14
  local function add(item) item.y = y; items[#items + 1] = item; y = y + item.h end
  local tf = theme.font("bold", 20)
  local _, tl = tf:getWrap(chapter.title, w)
  add({ kind = "title", text = chapter.title, h = #tl * tf:getHeight() + 14 })
  for _, b in ipairs(chapter.blocks) do
    if b.kind == "p" or b.kind == "quote" then
      local inset = b.kind == "quote" and 14 or 0
      local lines, lh = wrap(b.text, w - inset, size)
      add({ kind = b.kind, lines = lines, lh = lh, h = #lines * lh + 10 })
    elseif b.kind == "h" then
      local lines, lh = wrap("**" .. b.text .. "**", w, 15)
      y = y + 6
      add({ kind = "h", lines = lines, lh = lh, h = #lines * lh + 4 })
    elseif b.kind == "li" then
      local inset = b.indent and 36 or 18
      local lines, lh = wrap(b.text, w - inset, size)
      add({ kind = "li", lines = lines, lh = lh, inset = inset, n = b.n, h = #lines * lh + 4 })
    elseif b.kind == "code" then
      local n = select(2, b.text:gsub("\n", "")) + 1
      local lh = theme.font("mono", 13):getHeight() + 2
      add({ kind = "code", text = b.text, lang = b.lang, snippet = b.snippet, h = n * lh + 58, lh = lh })
    elseif b.kind == "table" then
      local cols = 0
      for _, r in ipairs(b.rows) do cols = math.max(cols, #r) end
      local cw = math.floor(w / math.max(1, cols))
      local rows = {}
      local th = 0
      for ri, r in ipairs(b.rows) do
        local cells, rh = {}, 0
        for ci = 1, cols do
          local text = r[ci] or ""
          if ri == 1 and text ~= "" then text = "**" .. text:gsub("%*%*", "") .. "**" end
          local lines, lh = wrap(text, cw - 12, 13)
          cells[ci] = { lines = lines, lh = lh }
          rh = math.max(rh, #lines * lh + 8)
        end
        rows[ri] = { cells = cells, h = rh, y = th }
        th = th + rh
      end
      add({ kind = "table", rows = rows, cw = cw, h = th + 12 })
    elseif b.kind == "hr" then
      add({ kind = "hr", h = 20 })
    end
  end
  add({ kind = "nav", h = 70 })
  return items, y
end

-- the panel ----------------------------------------------------------------------------------------
function Panel:draw(x, y, w, h)
  ui.rect("panel", x, y, w, h)
  ui.rect("line", x, y, 1, h)
  -- the three pages
  local tabs = { { "read", "Read" }, { "lessons", "Learn" }, { "jam", "Jam" }, { "notes", "Notes" } }
  local tw = math.floor((w - 56) / #tabs)
  for i, t in ipairs(tabs) do
    if ui.button(t[2], x + 8 + (i - 1) * tw, y + 6, tw - 4, 30, { style = self.page == t[1] and "accent" or "ghost",
        font = theme.font(self.page == t[1] and "bold" or "sans", 13) }) then
      self.page = t[1]
    end
  end
  if ui.button("×", x + w - 42, y + 6, 32, 30, { style = "ghost", tip = "Close the guide (F1)" }) then
    self.ws.show_guide = false
    self:stop_example()
  end
  ui.rect("line", x, y + 42, w, 1)
  if self.running and self.page ~= "read" then self:stop_example() end
  local ph = self.running and self:preview_height(w, h) or 0
  local cy, ch = y + 43, h - 43 - ph
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 1, cy, w - 1, ch)
  ui.clip(x + 1, cy, w - 1, ch)
  if self.page == "read" then self:draw_read(x, cy, w, ch)
  elseif self.page == "lessons" then self:draw_lessons(x, cy, w, ch)
  elseif self.page == "notes" then self:draw_notes(x, cy, w, ch)
  else self:draw_jam(x, cy, w, ch) end
  ui.clip()
  love.graphics.setScissor(sx, sy, sw, sh)
  if self.running then self:draw_preview(x, y + h - ph, w, ph) end
end

-- Run: a guide example playing in a little screen docked at the bottom of the guide ----------------------
function Panel:run_example(text)
  if self.running then self:stop_example() end
  self.running = { player = guide_run.start(self.ws.project, text), code = text }
end

function Panel:stop_example()
  if self.running then pcall(self.running.player.stop_audio, self.running.player) end
  self.running = nil
end

function Panel:preview_height(w, h)
  local pl = self.running.player
  local gh = math.floor((w - PAD * 2) * pl.H / pl.W)
  return math.min(gh + 48, math.floor(h * 0.5))
end

function Panel:draw_preview(x, y, w, h)
  local pl = self.running.player
  local f12, fb12 = theme.font("sans", 12), theme.font("bold", 12)
  ui.rect("panel2", x + 1, y, w - 1, h)
  ui.rect("line", x, y, w, 1)
  ui.text("Example running", x + PAD, y + 12, "text", fb12)
  local room = w - PAD * 2 - fb12:getWidth("Example running") - 100
  if room > 60 then
    ui.text(theme.fit(self.running.focus and "has the keyboard (Esc gives it back)" or "click it to use the keys", f12, room),
      x + PAD + fb12:getWidth("Example running") + 10, y + 12, self.running.focus and "accent" or "faint", f12)
  end
  if ui.button("↻", x + w - 82, y + 6, 32, 26, { style = "ghost", tip = "Start the example again" }) then
    self:run_example(self.running.code)
    return
  end
  if ui.button("×", x + w - 44, y + 6, 32, 26, { style = "ghost", tip = "Stop the example" }) then
    self:stop_example()
    return
  end
  local gx, gy, gw, gh = x + PAD, y + 38, w - PAD * 2, h - 46
  if pl.error then
    local lines, lh = wrap("**The example stopped:** " .. code_tools.friendly(pl.error.message), gw, 13)
    draw_lines(lines, lh, gx, gy + 4, 13, "bad")
    return
  end
  -- keys go to the example only after you click on it (so typing in your code doesn't move it)
  if ui.clicked(gx, gy, gw, gh) then self.running.focus = true
  elseif love.mouse.isDown(1) and not ui.inside(gx, gy, gw, gh) then self.running.focus = false end
  pl.focused = self.running.focus and true or false
  pl:update(love.timer.getDelta())
  if not pl.error then pl:render() end
  local dx, dy, dw, dh = pl:present(gx, gy, gw, gh)
  if self.running.focus then
    ui.border("accent", gx + (dx - gx), gy + (dy - gy), dw, dh, 2)
  end
end

-- scroll a page with the wheel; returns the scroll amount to draw with
function Panel:scrolling(page, x, y, w, h, content_h)
  if ui.inside(x, y, w, h) and ui.wheel ~= 0 then self.scroll[page] = self.scroll[page] - ui.wheel * 48 end
  self.scroll[page] = math.max(0, math.min(self.scroll[page], math.max(0, content_h - h)))
  -- a thin bar shows where you are
  if content_h > h then
    local bh = math.max(30, h * h / content_h)
    local by = y + (h - bh) * self.scroll[page] / (content_h - h)
    ui.rect(theme.a("dim", 0.35), x + w - 6, by, 4, bh, 2)
  end
  return self.scroll[page]
end

-- read ---------------------------------------------------------------------------------------------
function Panel:open_chapter(c)
  self.chapter = c
  self.scroll.read = 0
end

function Panel:find(word)
  self.page = "read"
  self.chapter = nil
  self.search.text = word or ""
  self.scroll.read = 0
end

function Panel:draw_read(x, y, w, h)
  if self.chapter then return self:draw_chapter(x, y, w, h) end
  local f, fb = theme.font("sans", 14), theme.font("bold", 12)
  ui.textbox(self.search, x + PAD, y + 12, w - PAD * 2, 32, "search the guide…  (try: jump, sound)")
  if ui.pressed and ui.focus == self.search and not ui.inside(x + PAD, y + 12, w - PAD * 2, 32) then ui.focus = nil end
  local list = guide.search(self.search.text)
  local top = y + 54
  local lh = 30
  -- rows: part headings (when not searching) and chapters
  local rows = {}
  local part
  for _, c in ipairs(list) do
    if self.search.text == "" and c.part ~= part then
      part = c.part
      if part then rows[#rows + 1] = { head = part } end
    end
    rows[#rows + 1] = { c = c }
  end
  local content = #rows * lh + 20
  local s = self:scrolling("read", x, top, w, y + h - top, content)
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 1, top, w - 1, y + h - top)
  ui.clip(x + 1, top, w - 1, y + h - top)
  for i, r in ipairs(rows) do
    local ry = top + (i - 1) * lh - s
    if ry > top - lh and ry < y + h then
      if r.head then
        ui.text(r.head:upper(), x + PAD, ry + 10, "accent", fb)
      else
        local hover = ui.inside(x + 8, ry, w - 16, lh - 2)
        if hover then ui.rect("hover", x + 8, ry, w - 16, lh - 2, 6); ui.hand = true end
        ui.text(theme.fit(r.c.title, f, w - PAD * 2 - 8), x + PAD + 4, ry + 6, "text", f)
        if ui.clicked(x + 8, ry, w - 16, lh - 2) then self:open_chapter(r.c) end
      end
    end
  end
  if #rows == 0 then ui.text("Nothing found. Try another word.", x + PAD, top + 10, "dim", f) end
  ui.clip(x + 1, y, w - 1, h)
  love.graphics.setScissor(sx, sy, sw, sh)
end

function Panel:draw_chapter(x, y, w, h)
  local c = self.chapter
  local f13 = theme.font("sans", 13)
  if ui.button("◂ All chapters", x + 8, y + 8, 130, 28, { style = "ghost", font = f13 }) then self.chapter = nil; return end
  if c.part then ui.text(theme.fit(c.part, f13, w - 160), x + 146, y + 14, "faint", f13) end
  local top = y + 44
  local cw = w - PAD * 2 - 8
  local key = c.n .. ":" .. cw .. ":" .. theme.dpi
  if not self.layouts[key] then
    local items, total = layout(c, cw)
    self.layouts[key] = { items = items, total = total }
  end
  local L = self.layouts[key]
  local view = y + h - top
  local s = self:scrolling("read", x, top, w, view, L.total + 10)
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 1, top, w - 1, view)
  ui.clip(x + 1, top, w - 1, view)
  local lx = x + PAD
  for _, it in ipairs(L.items) do
    local iy = top + it.y - s + 4
    if iy + it.h > top and iy < y + h then self:draw_item(it, lx, iy, cw) end
  end
  ui.clip(x + 1, y, w - 1, h)
  love.graphics.setScissor(sx, sy, sw, sh)
end

function Panel:draw_item(it, x, y, w)
  if it.kind == "title" then
    ui.text(it.text, x, y, "text", theme.font("bold", 20), "left", w)
  elseif it.kind == "p" or it.kind == "h" then
    draw_lines(it.lines, it.lh, x, y, it.kind == "h" and 15 or 14)
  elseif it.kind == "quote" then
    ui.rect("accent", x, y, 3, it.h - 10, 1)
    draw_lines(it.lines, it.lh, x + 14, y, 14, "dim")
  elseif it.kind == "li" then
    local bx = x + it.inset - 16
    ui.text(it.n or "•", bx - (it.n and 6 or 0), y, "accent", theme.font("bold", 14))
    draw_lines(it.lines, it.lh, x + it.inset, y, 14)
  elseif it.kind == "code" then
    self:draw_code(it.text, it.lang, x, y, w, it.h - 10, it.lh, nil, it.snippet)
  elseif it.kind == "table" then
    for _, r in ipairs(it.rows) do
      ui.rect("line", x, y + r.y + r.h - 1, w, 1)
      for ci, cell in ipairs(r.cells) do
        draw_lines(cell.lines, cell.lh, x + (ci - 1) * it.cw + 4, y + r.y + 4, 13)
      end
    end
  elseif it.kind == "hr" then
    ui.rect("line", x, y + 9, w, 1)
  elseif it.kind == "nav" then
    local list = guide.chapters()
    local n = self.chapter.n
    if list[n - 1] and ui.button("◂ " .. theme.fit(list[n - 1].title, theme.font("sans", 12), w / 2 - 40), x, y + 16,
        w / 2 - 6, 34, { font = theme.font("sans", 12) }) then
      self:open_chapter(list[n - 1])
    end
    if list[n + 1] and ui.button(theme.fit(list[n + 1].title, theme.font("sans", 12), w / 2 - 40) .. " ▸", x + w / 2 + 6,
        y + 16, w / 2 - 6, 34, { font = theme.font("sans", 12), style = "accent" }) then
      self:open_chapter(list[n + 1])
    end
  end
end

-- a box of code, with Copy (and "Put in my code" for Lua)
function Panel:draw_code(text, lang, x, y, w, h, lh, buttons, snippet)
  local mono = theme.font("mono", 13)
  ui.rect("bg", x, y, w, h, 8)
  ui.border("line", x, y, w, h, 8)
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 4, y, w - 8, h)
  local i = 0
  for line in (text .. "\n"):gmatch("(.-)\n") do
    ui.text(line, x + 12, y + 8 + i * lh, "text", mono)
    i = i + 1
  end
  love.graphics.setScissor(sx, sy, sw, sh)
  local f12 = theme.font("sans", 12)
  local by = y + h - 32
  if buttons ~= false then
    ui.rect("line", x + 1, by - 5, w - 2, 1)
    if lang == "lua" and not snippet and guide_run.runnable(text) and ui.button("Run ▸", x + 8, by, 64, 26, { font = f12,
        style = (self.running and self.running.code == text) and "accent" or "normal",
        tip = "Run this example here in the guide, with your project's sprites and map" }) then
      self:run_example(text)
    end
    if ui.button("Copy", x + w - 64, by, 56, 26, { font = f12, tip = "Copy this code (paste with Ctrl+V)" }) then
      love.system.setClipboardText(text)
      self.ws:say("Copied")
    end
    if lang == "lua" and ui.button("Put in my code", x + w - 184, by, 114, 26, { font = f12,
        tip = "Add this to the script you have open, where the cursor is" }) then
      self.ws:set_tab("code")
      if self.ws.code.readonly then
        self.ws:say("This project is made with Events, so its code is read-only")
      else
        self.ws.code:insert_block(text)
        self.ws:say("Added to " .. (self.ws.code.name or "main.lua") .. " (Ctrl+Z takes it out again)")
      end
    end
  end
end

-- lessons ------------------------------------------------------------------------------------------
function Panel:check()
  local ws = self.ws
  local cur = ws.project.data.lesson
  local l = lessons.get(cur.id)
  local step = l.steps[cur.step]
  ws:save_all(true)
  local ok, hint = lessons.check(step, ws.project)
  self.result = { ok = ok, text = ok and "✓ Well done!" or (hint or "Not quite yet."), step = cur.step }
  if ok and cur.step == #l.steps then lessons.mark_done(l.id) end
end

function Panel:use_answer(text)
  local ws = self.ws
  ws:save_all(true)
  pcall(history.snapshot, ws.project, "before_lesson_answer", 0)   -- your own try is kept in the time machine
  love.filesystem.write(ws.project.dir .. "/main.lua", text)
  ws:reload_everything()
  ws:set_tab("code")
  ws:say("Answer in main.lua (your own version is in the time machine)")
end

function Panel:draw_lessons(x, y, w, h)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  local cw = w - PAD * 2
  local content = self.lessons_h or h
  local s = self:scrolling("lessons", x, y, w, h, content)
  local top = y + 12 - s
  local cy = top
  local cur = self.ws.project.data.lesson
  local l = cur and lessons.get(cur.id)
  if l then
    local step = l.steps[cur.step]
    local _, n = lessons.get(cur.id)
    local where = ("LESSON %d"):format(n)
    for _, rank in ipairs(lessons.RANKS) do
      for _, course in ipairs(rank.courses) do
        for i, id in ipairs(course.ids) do
          if id == cur.id then where = ("%s · LESSON %d"):format(course.title:upper(), i) end
        end
      end
    end
    ui.text(where, x + PAD, cy, "accent", theme.font("bold", 12), "left", cw - 90)
    ui.text(("step %d of %d"):format(cur.step, #l.steps), x + PAD, cy, "faint", f12, "right", cw)
    cy = cy + 20
    ui.text(l.title, x + PAD, cy, "text", theme.font("bold", 20), "left", cw)
    cy = cy + 34
    -- the step dots
    for i = 1, #l.steps do
      ui.rect(i < cur.step and "good" or (i == cur.step and "accent" or "line"), x + PAD + (i - 1) * 22, cy, 16, 6, 3)
    end
    cy = cy + 18
    local lines, lh = wrap(step.text, cw, 14)
    draw_lines(lines, lh, x + PAD, cy, 14)
    cy = cy + #lines * lh + 12
    local done = self.result and self.result.ok and self.result.step == cur.step
    if done and cur.step < #l.steps then
      if ui.button("Next step ▸", x + PAD, cy, 150, 36, { style = "accent" }) then
        cur.step = cur.step + 1
        projects.save_data(self.ws.project)
        self.result, self.show_answer = nil, false
      end
    elseif done then
      local nxt = lessons.LIST[n + 1]
      if nxt and ui.button("Next lesson ▸", x + PAD, cy, 150, 36, { style = "accent",
          tip = "Starts \"" .. nxt.title .. "\" as a new project" }) then
        self:start_lesson(nxt.id)
        return
      end
    else
      if ui.button("Check my work", x + PAD, cy, 150, 36, { style = "accent",
          tip = "Saves, runs your game for a moment, and looks at what it does" }) then
        self:check()
      end
    end
    if step.answer and ui.button(self.show_answer and "Hide the answer" or "Show the answer", x + PAD + 160, cy, 140, 36,
        { style = "ghost", font = f }) then
      self.show_answer = not self.show_answer
    end
    cy = cy + 46
    if self.result and self.result.step == cur.step then
      local text = self.result.text
      if self.result.ok and cur.step == #l.steps then
        text = n <= 6 and ("✓ Lesson finished! You made a whole " .. (n >= 5 and "game" or "thing") .. " from scratch.")
          or "✓ Lesson finished! It's ticked off on the list below."
      end
      local rl, rlh = wrap(text, cw - 24, 14)
      local rh = #rl * rlh + 16
      ui.rect(theme.a(self.result.ok and "good" or "bad", 0.16), x + PAD, cy, cw, rh, 8)
      draw_lines(rl, rlh, x + PAD + 12, cy + 9, 14, self.result.ok and "good" or "text")
      cy = cy + rh + 12
    end
    if self.show_answer and step.answer then
      local mono = theme.font("mono", 13)
      local lhc = mono:getHeight() + 2
      local nl = select(2, step.answer:gsub("\n", ""))
      local bh = nl * lhc + 16
      self:draw_code(step.answer:gsub("\n$", ""), "lua", x + PAD, cy, cw, bh, lhc, false)
      cy = cy + bh + 8
      if ui.button("Use this answer", x + PAD, cy, 150, 30, { font = f12,
          tip = "Replaces main.lua with the answer. Your own version is kept in the time machine." }) then
        self:use_answer(step.answer)
      end
      cy = cy + 40
    end
    cy = cy + 10
    ui.rect("line", x + PAD, cy, cw, 1)
    cy = cy + 16
  else
    local lines, lh = wrap("From your very first line of code to **Master Game Dev**. Every lesson starts a new " ..
      "project, gives you one small thing to do at a time, and **checks your work** by running your game. " ..
      "Stuck? Every step has an answer.", cw, 14)
    draw_lines(lines, lh, x + PAD, cy, 14)
    cy = cy + #lines * lh + 14
  end
  cy = self:draw_courses(x + PAD, cy, cw, cur)
  if cy == nil then return end
  self.lessons_h = cy - top + 20
end

-- how many lessons of a list are done
local function progress(ids, done)
  local n = 0
  for _, id in ipairs(ids) do if done[id] then n = n + 1 end end
  return n
end

local function bar(x, y, w, k)
  ui.rect("line", x, y, w, 4, 2)
  if k > 0 then ui.rect("good", x, y, math.max(4, math.floor(w * k)), 4, 2) end
end

-- the open course: the one you're in, else the first one with lessons left
function Panel:default_course(cur, done)
  if cur then
    local l = lessons.get(cur.id)
    if l and l.course then return l.course end
    return "first_steps"
  end
  for _, rank in ipairs(lessons.RANKS) do
    for _, course in ipairs(rank.courses) do
      if progress(course.ids, done) < #course.ids then return course.id end
    end
  end
end

-- every rank and course; a course row opens to show its lessons. Returns the y below, or nil if a lesson started.
function Panel:draw_courses(x, cy, cw, cur)
  local fb, f12, fb12 = theme.font("bold", 14), theme.font("sans", 12), theme.font("bold", 12)
  local done = lessons.done()
  if self.open_course == nil then self.open_course = self:default_course(cur, done) or false end
  -- everything, at a glance
  local all, all_done = 0, 0
  for _, rank in ipairs(lessons.RANKS) do
    for _, course in ipairs(rank.courses) do all, all_done = all + #course.ids, all_done + progress(course.ids, done) end
  end
  ui.text(("%d of %d lessons done"):format(all_done, all), x, cy, "dim", f12)
  cy = cy + 20
  bar(x, cy, cw, all_done / math.max(1, all))
  cy = cy + 22
  for _, rank in ipairs(lessons.RANKS) do
    local r_all, r_done = 0, 0
    for _, course in ipairs(rank.courses) do r_all, r_done = r_all + #course.ids, r_done + progress(course.ids, done) end
    -- the rank: its name, what it's about, and a stamp once every lesson in it is done
    local name = rank.name:upper()
    ui.text(name, x, cy, "accent", fb12)
    if r_done == r_all then
      local sw = fb12:getWidth(name)
      ui.rect(theme.a("good", 0.18), x + sw + 8, cy - 2, 70, 18, 9)
      ui.text("✓ earned", x + sw + 8, cy, "good", f12, "center", 70)
    end
    ui.text(("%d/%d"):format(r_done, r_all), x, cy, "faint", f12, "right", cw)
    cy = cy + 18
    local al, alh = wrap(rank.about, cw, 12)
    draw_lines(al, alh, x, cy, 12, "dim")
    cy = cy + #al * alh + 8
    for _, course in ipairs(rank.courses) do
      local open = self.open_course == course.id
      local c_done = progress(course.ids, done)
      local bl, blh = wrap(course.blurb, cw - 60, 12)
      local rh = 44 + #bl * blh
      local hover = ui.inside(x, cy, cw, rh)
      ui.rect((open or hover) and "panel2" or "bg", x, cy, cw, rh, 8)
      ui.text(open and "▾" or "▸", x + 10, cy + 10, "dim", fb)
      ui.text(course.title, x + 28, cy + 10, "text", fb, "left", cw - 90)
      ui.text(c_done == #course.ids and "✓" or ("%d/%d"):format(c_done, #course.ids), x, cy + 11,
        c_done == #course.ids and "good" or "faint", f12, "right", cw - 12)
      draw_lines(bl, blh, x + 28, cy + 32, 12, "dim")
      bar(x + 28, cy + rh - 8, cw - 40, c_done / math.max(1, #course.ids))
      if hover then ui.hand = true end
      if ui.clicked(x, cy, cw, rh) then self.open_course = (not open) and course.id or false end
      cy = cy + rh + 6
      if open then
        for i, id in ipairs(course.ids) do
          local les = lessons.get(id)
          if les then
            local active = cur and cur.id == id
            local ll, llh = wrap(les.blurb, cw - 128, 12)
            local lh2 = math.max(52, 32 + #ll * llh)
            if active then ui.rect(theme.a("accent", 0.12), x + 16, cy, cw - 16, lh2, 6) end
            ui.text(("%d. %s"):format(i, les.title), x + 28, cy + 8, done[id] and "dim" or "text", fb12, "left", cw - 128)
            if done[id] then ui.text("✓", x + 12, cy + 8, "good", fb12) end
            draw_lines(ll, llh, x + 28, cy + 27, 12, "faint")
            if active then
              ui.text("you're here", x, cy + 16, "accent", f12, "right", cw - 12)
            elseif ui.button(done[id] and "Again" or "Start", x + cw - 84, cy + 11, 72, 28,
                { style = done[id] and "normal" or "accent", font = f12, tip = "Starts the lesson as a new project" }) then
              self:start_lesson(id)
              return nil
            end
            cy = cy + lh2 + 4
          end
        end
        cy = cy + 8
      end
    end
    cy = cy + 14
  end
  return cy
end

function Panel:start_lesson(id)
  local ws = self.ws
  ws:save_all(true)
  local p = lessons.start(id)
  ws.app:open_project(p)
end

-- notes: this project's notes and to-dos (notes.json), each a line you can tick off ---------------------
local json = require("lib.json")
function Panel:notes()
  if not self.notes_list then
    local raw = love.filesystem.getInfo(self.ws.project.dir .. "/notes.json") and love.filesystem.read(self.ws.project.dir .. "/notes.json")
    local ok, t = pcall(json.decode, raw or "")
    self.notes_list = ok and type(t) == "table" and type(t.notes) == "table" and t.notes or {}
  end
  return self.notes_list
end
function Panel:save_notes()
  love.filesystem.write(self.ws.project.dir .. "/notes.json", json.encode({ notes = self.notes_list }, true))
end

function Panel:draw_notes(x, y, w, h)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  local list = self:notes()
  local cw = w - PAD * 2
  self.note_box = self.note_box or { text = "" }
  local intro = "Ideas, bugs to fix, things to do next. Kept with this project."
  ui.text(intro, x + PAD, y + 12, "dim", f12, "left", cw)
  local _, il = f12:getWrap(intro, cw)
  local by = y + 18 + #il * f12:getHeight()
  ui.textbox(self.note_box, x + PAD, by, cw - 70, 32, "add a note, then Enter")
  if ui.button("Add", x + PAD + cw - 62, by, 62, 32, { style = "accent" }) or self.note_box.committed then
    self.note_box.committed = false
    local t = self.note_box.text:gsub("^%s+", ""):gsub("%s+$", "")
    if t ~= "" then
      table.insert(list, 1, { text = t, done = false })
      self:save_notes()
      self.note_box.text = ""
      ui.focus = self.note_box
    end
  end
  -- to do first, then done (faded)
  local order = {}
  for i, n in ipairs(list) do if not n.done then order[#order + 1] = i end end
  for i, n in ipairs(list) do if n.done then order[#order + 1] = i end end
  local top = by + 44
  local view = y + h - top
  local s = self:scrolling("notes", x, top, w, view, self.notes_h or view)
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 1, top, w - 1, view)
  ui.clip(x + 1, top, w - 1, view)
  local cy = top - s
  if #list == 0 then ui.text("No notes yet.", x + PAD, cy + 6, "faint", f) end
  for _, i in ipairs(order) do
    local n = list[i]
    local lines, lh = wrap(n.text, cw - 64, 14)
    local rh = math.max(32, #lines * lh + 10)
    local hover = ui.inside(x + PAD, cy, cw, rh)
    if hover then ui.rect("hover", x + PAD - 4, cy, cw + 8, rh, 6) end
    ui.rect(n.done and "good" or "bg", x + PAD, cy + 7, 18, 18, 4)
    ui.border(n.done and "good" or "line", x + PAD, cy + 7, 18, 18, 4)
    if n.done then ui.text("✓", x + PAD, cy + 7, "bg", theme.font("bold", 13), "center", 18) end
    if ui.clicked(x + PAD, cy + 4, 24, 24) then n.done = not n.done; self:save_notes() end
    draw_lines(lines, lh, x + PAD + 30, cy + 6, 14, n.done and "faint" or "text")
    if hover and ui.icon_button("trash", x + PAD + cw - 28, cy + 4, 26, 24, { style = "ghost", tip = "Delete this note" }) then
      table.remove(list, i)
      self:save_notes()
      break
    end
    cy = cy + rh + 4
  end
  self.notes_h = cy + s - top + 10
  ui.clip(x + 1, y, w - 1, h)
  love.graphics.setScissor(sx, sy, sw, sh)
end

-- jam ideas ----------------------------------------------------------------------------------------
function Panel:start_jam()
  local ws = self.ws
  ws:save_all(true)
  local idea = self.idea
  local name = idea.theme:gsub("^a ", ""):gsub("^the ", ""):gsub("^%l", string.upper)
  local p = projects.create(name)
  local header = "-- jam idea!\n-- theme: " .. idea.theme .. "\n-- twist: " .. idea.twist .. "\n-- limit: " .. idea.limit .. "\n\n"
  love.filesystem.write(p.dir .. "/main.lua", header .. love.filesystem.read(p.dir .. "/main.lua"))
  p.data.jam = { theme = idea.theme, twist = idea.twist, limit = idea.limit,
                 ends = self.jam_minutes > 0 and (os.time() + self.jam_minutes * 60) or nil }
  projects.save_data(p)
  ws.app:open_project(p)
end

function Panel:draw_jam(x, y, w, h)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  local cw = w - PAD * 2
  local s = self:scrolling("jam", x, y, w, h, self.jam_h or h)
  local top = y + 14 - s
  local cy = top
  local mine = self.ws.project.data.jam
  local lines, lh = wrap(mine and "**This project's jam idea.** Make the smallest version first, then make it fun." or
    "Stuck for an idea? Spin one up! **A jam** is a game made quickly around a theme. Small and finished beats big and unfinished.", cw, 14)
  draw_lines(lines, lh, x + PAD, cy, 14)
  cy = cy + #lines * lh + 14
  local idea = mine or self.idea
  for _, part in ipairs({ { "theme", "Theme" }, { "twist", "Twist" }, { "limit", "Limit" } }) do
    local k = part[1]
    local tl, tlh = wrap("**" .. idea[k] .. "**", cw - 70, 16)
    local bh = #tl * tlh + 36
    ui.rect("bg", x + PAD, cy, cw, bh, 10)
    ui.text(part[2]:upper(), x + PAD + 14, cy + 10, "accent", theme.font("bold", 11))
    draw_lines(tl, tlh, x + PAD + 14, cy + 26, 16)
    if not mine then
      local kept = self.keep[k]
      if ui.button(kept and "◆" or "◇", x + PAD + cw - 44, cy + 10, 32, 28, { style = kept and "accent" or "ghost",
          tip = kept and "Kept: a new idea won't change this" or "Keep this part when you spin a new idea" }) then
        self.keep[k] = not kept
      end
    end
    cy = cy + bh + 8
  end
  if not mine then
    if ui.button("↻ New idea", x + PAD, cy + 4, 130, 34, { style = "normal" }) then
      self.idea = guide.jam_idea(self.idea, self.keep)
    end
    if ui.button("Copy", x + PAD + 138, cy + 4, 70, 34, { font = f }) then
      love.system.setClipboardText(guide.jam_text(self.idea))
      self.ws:say("Copied the idea")
    end
    cy = cy + 54
    ui.text("Timer", x + PAD, cy + 6, "dim", f12)
    local bx = x + PAD + 48
    for _, m in ipairs({ { 30, "30 min" }, { 60, "1 hour" }, { 120, "2 hours" }, { 0, "none" } }) do
      local bw = f12:getWidth(m[2]) + 22
      if ui.button(m[2], bx, cy, bw, 28, { font = f12, style = self.jam_minutes == m[1] and "accent" or "ghost" }) then
        self.jam_minutes = m[1]
      end
      bx = bx + bw + 4
    end
    cy = cy + 40
    if ui.button("Start a jam project", x + PAD, cy, cw, 40, { style = "accent",
        tip = "A new project with this idea at the top of main.lua" .. (self.jam_minutes > 0 and " and a timer in the status bar" or "") }) then
      self:start_jam()
      return
    end
    cy = cy + 52
  elseif mine.ends then
    local left = mine.ends - os.time()
    local msg = left > 0 and ("%d:%02d left on the timer"):format(math.floor(left / 3600), math.floor(left / 60) % 60)
      or "Time's up! Play it, share it, be proud of it. ✦"
    ui.text(msg, x + PAD, cy + 4, left > 0 and "text" or "good", theme.font("bold", 15))
    cy = cy + 30
    if left > 0 and ui.button("Stop the timer", x + PAD, cy, 130, 28, { font = f12, style = "ghost" }) then
      mine.ends = nil
      projects.save_data(self.ws.project)
    end
    cy = cy + 40
  end
  local tips = { "**Jam tips**",
    "Make it playable in the first 20 minutes, even with boxes for art.",
    "One idea, done well. Cut anything that isn't fun.",
    "Sound and a little screen shake make anything feel better.",
    "Leave time to export it and show someone!" }
  for i, t in ipairs(tips) do
    local tl, tlh = wrap((i > 1 and "• " or "") .. t, cw, 13)
    draw_lines(tl, tlh, x + PAD, cy, 13, i > 1 and "dim" or nil)
    cy = cy + #tl * tlh + 4
  end
  self.jam_h = cy - top + 20
end

return Panel
