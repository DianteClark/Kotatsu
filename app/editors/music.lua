-- The music editor: a piano roll for 16 patterns, and a song row that plays them in order.
--
-- Click an empty spot to add a note (drag right to make it longer). Click a note or right-click to remove it.
-- Pick the instrument first: Lead, Bass, Pad, Pluck, or drums (Kick, Snare, Hat).
-- Space plays the pattern, Shift+Space plays the whole song. Mouse wheel scrolls up and down the keys.
-- Ctrl+C / Ctrl+V copy and paste a pattern, Ctrl+Z / Ctrl+Y undo and redo.

local ui = require("ui.ui")
local theme = require("ui.theme")
local music = require("runtime.music")
local palette = require("runtime.palette")
local audio = require("runtime.audio")
local json = require("lib.json")

local Music = {}
Music.__index = Music

local BLACK = { [1] = true, [3] = true, [6] = true, [8] = true, [10] = true }

function Music.new(project)
  local self = setmetatable({ project = project }, Music)
  self.m = music.load(project.dir, json)
  self.pattern = 0
  self.inst = 1
  self.top = 47          -- highest pitch shown
  self.undo, self.redo = {}, {}
  self.dirty = false
  return self
end

local function copy_notes(list)
  local c = {}
  for i, n in ipairs(list) do c[i] = { s = n.s, p = n.p, l = n.l, i = n.i } end
  return c
end

function Music:state()
  return { pattern = self.pattern, notes = copy_notes(self.m.patterns[self.pattern]), song = { unpack(self.m.song) },
           bpm = self.m.bpm }
end

function Music:push_undo()
  self.undo[#self.undo + 1] = self:state()
  if #self.undo > 80 then table.remove(self.undo, 1) end
  self.redo = {}
end

function Music:restore(from, to)
  local s = table.remove(from)
  if not s then return end
  local cur = self.pattern
  self.pattern = s.pattern
  to[#to + 1] = self:state()
  self.pattern = cur
  self.m.patterns[s.pattern] = s.notes
  self.m.song, self.m.bpm = s.song, s.bpm
  self.pattern = s.pattern
  self.dirty = true
end

function Music:save()
  if not self.dirty then return false end
  music.save(self.project.dir, json, self.m)
  self.dirty = false
  return true
end

function Music:play(order)
  self:stop()
  self.source = love.audio.newSource(music.render(self.m, order), "static")
  self.source:play()
  self.play_start = love.timer.getTime()
  self.play_order = order
end

function Music:stop()
  if self.source then self.source:stop() end
  self.source = nil
end

function Music:keypressed(key)
  if ui.ctrl() then
    if key == "z" then self:restore(self.undo, self.redo)
    elseif key == "y" then self:restore(self.redo, self.undo)
    elseif key == "c" then self.clip = copy_notes(self.m.patterns[self.pattern])
    elseif key == "v" and self.clip then
      self:push_undo(); self.m.patterns[self.pattern] = copy_notes(self.clip); self.dirty = true
    end
    return
  end
  if key == "space" then
    if self.source and self.source:isPlaying() then self:stop()
    elseif ui.shift() then self:play(self.m.song)
    else self:play({ self.pattern }) end
  end
  for i = 1, #music.INSTRUMENTS do
    if key == tostring(i) then self.inst = i end
  end
end

function Music:note_at(step, pitch)
  for idx, n in ipairs(self.m.patterns[self.pattern]) do
    if n.p == pitch and step >= n.s and step < n.s + n.l then return idx end
  end
end

function Music:draw(x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local font = theme.font("sans", 13)
  local notes = self.m.patterns[self.pattern]

  -- left: patterns and the song
  local lx = x + 16
  ui.text("Patterns", lx, y + 12, "text", theme.font("bold", 14))
  for n = 0, music.PATTERNS - 1 do
    local bx, by = lx + (n % 4) * 46, y + 38 + math.floor(n / 4) * 38
    local has = #self.m.patterns[n] > 0
    if ui.button(tostring(n), bx, by, 40, 32, { style = n == self.pattern and "accent" or "normal",
        font = theme.font(has and "bold" or "sans", 13) }) then
      self.pattern = n
    end
    if has and n ~= self.pattern then ui.rect("accent", bx + 32, by + 4, 4, 4, 2) end
  end
  local sy = y + 38 + 4 * 38 + 16
  ui.text("Song", lx, sy, "text", theme.font("bold", 14))
  ui.text("plays left to right, then loops", lx, sy + 20, "faint", theme.font("sans", 11))
  local remove
  for i, p in ipairs(self.m.song) do
    local bx, by = lx + ((i - 1) % 5) * 36, sy + 42 + math.floor((i - 1) / 5) * 34
    local playing = self.source and self.source:isPlaying() and self.play_order == self.m.song and self.play_index == i
    if ui.button(tostring(p), bx, by, 32, 28, { style = playing and "accent" or "normal", font = font }) then remove = i end
  end
  if remove then self:push_undo(); table.remove(self.m.song, remove); self.dirty = true end
  local n_song = #self.m.song
  local ax, ay = lx + (n_song % 5) * 36, sy + 42 + math.floor(n_song / 5) * 34
  if n_song < 40 and ui.button("+" .. self.pattern, ax, ay, 40, 28, { font = font }) then
    self:push_undo(); table.insert(self.m.song, self.pattern); self.dirty = true
  end
  ui.text("click a pattern in the song\nto take it out", lx, ay + 40, "faint", theme.font("sans", 11))

  -- top controls
  local left = lx + 4 * 46 + 20
  local cx, cy = left, y + 12
  if ui.button("Play pattern", cx, cy, 110, 28, { style = "accent", font = font }) then self:play({ self.pattern }) end
  if ui.button("Play song", cx + 116, cy, 90, 28, { font = font }) then self:play(self.m.song) end
  if ui.button("Stop", cx + 212, cy, 60, 28, { font = font }) then self:stop() end
  cx = cx + 290
  ui.text("tempo", cx, cy + 6, "dim", font)
  if ui.button("-", cx + 46, cy, 24, 28, { font = font }) then self:push_undo(); self.m.bpm = math.max(40, self.m.bpm - 5); self.dirty = true end
  ui.text(self.m.bpm .. " bpm", cx + 70, cy + 6, "text", font, "center", 60)
  if ui.button("+", cx + 130, cy, 24, 28, { font = font }) then self:push_undo(); self.m.bpm = math.min(240, self.m.bpm + 5); self.dirty = true end
  -- instruments
  local iy = y + 48
  ui.text("instrument", left, iy + 6, "dim", font)
  local ix = left + 76
  for i, inst in ipairs(music.INSTRUMENTS) do
    local bw = font:getWidth(inst.name) + 24
    if ui.button(inst.name, ix, iy, bw, 26, { style = self.inst == i and "accent" or "normal", font = font }) then
      self.inst = i
    end
    theme.set(palette.color(inst.color))
    love.graphics.rectangle("fill", ix + 4, iy + 21, bw - 8, 3)
    ix = ix + bw + 4
  end

  -- piano roll
  local keys_w = 44
  local rx, ry = left + keys_w, y + 86
  local rw = x + w - rx - 16
  local rh = h - 86 - 40
  local step_w = math.floor(rw / music.STEPS)
  rw = step_w * music.STEPS
  local row_h = 14
  local rows = math.floor(rh / row_h)
  rh = rows * row_h
  if ui.inside(left, ry, rw + keys_w, rh) and ui.wheel ~= 0 then
    self.top = math.max(rows - 1, math.min(63, self.top + (ui.wheel > 0 and 3 or -3)))
  end
  self.top = math.max(rows - 1, math.min(63, self.top))
  love.graphics.setScissor(left, ry, rw + keys_w, rh)
  for r = 0, rows - 1 do
    local p = self.top - r
    local yy = ry + r * row_h
    local black = BLACK[p % 12]
    ui.rect(black and theme.hex("1a161f") or theme.hex("231e29"), rx, yy, rw, row_h)
    ui.rect(black and theme.hex("2b2531") or theme.hex("e9e1d6"), left, yy, keys_w - 2, row_h - 1)
    if p % 12 == 0 then
      ui.text(audio.note_name(p), left + 2, yy, "bg", theme.font("bold", 10))
      ui.rect(theme.hex("ffffff", 0.08), rx, yy + row_h - 1, rw, 1)
    end
  end
  for s = 0, music.STEPS do
    ui.rect(theme.hex("ffffff", s % 4 == 0 and 0.10 or 0.03), rx + s * step_w, ry, 1, rh)
  end
  for _, n in ipairs(notes) do
    local r = self.top - n.p
    if r >= 0 and r < rows then
      local inst = music.INSTRUMENTS[n.i] or music.INSTRUMENTS[1]
      theme.set(palette.color(inst.color))
      love.graphics.rectangle("fill", rx + n.s * step_w + 1, ry + r * row_h + 1, n.l * step_w - 2, row_h - 2, 3, 3)
    end
  end
  -- mouse
  local over = ui.inside(rx, ry, rw, rh)
  local step = math.floor((ui.mx - rx) / step_w)
  local pitch = self.top - math.floor((ui.my - ry) / row_h)
  if over and ui.clicked(rx, ry, rw, rh) then
    self:push_undo()
    local idx = self:note_at(step, pitch)
    if idx then
      table.remove(notes, idx)
    else
      local n = { s = step, p = pitch, l = 1, i = self.inst }
      table.insert(notes, n)
      self.growing = n
      self:preview(n)
    end
    self.dirty = true
  end
  if over and love.mouse.isDown(2) then
    local idx = self:note_at(step, pitch)
    if idx then self:push_undo(); table.remove(notes, idx); self.dirty = true end
  end
  if self.growing then
    if ui.down then
      self.growing.l = math.max(1, math.min(music.STEPS - self.growing.s, step - self.growing.s + 1))
    else
      self.growing = nil
    end
  end
  if over then
    ui.border(theme.hex("ffffff", 0.5), rx + step * step_w, ry + math.floor((ui.my - ry) / row_h) * row_h, step_w, row_h)
  end
  -- playhead
  if self.source and self.source:isPlaying() then
    local t = love.timer.getTime() - self.play_start
    local pat_len = music.step_seconds(self.m) * music.STEPS
    self.play_index = math.floor(t / pat_len) + 1
    local within = (t % pat_len) / music.step_seconds(self.m)
    if self.play_order[self.play_index] == self.pattern then
      ui.rect("text", rx + within * step_w, ry, 2, rh)
    end
  end
  love.graphics.setScissor()
  ui.text(("pattern %d  ·  %d notes  ·  space: play pattern  ·  shift+space: play song  ·  1-7: instrument"):format(
    self.pattern, #notes), left, ry + rh + 10, "faint", theme.font("sans", 12))
  ui.text("in your game:  music(0)", x + w - 200, ry + rh + 10, "faint", theme.font("mono", 12))
end

-- hear a note when you place it
function Music:preview(n)
  local tmp = { bpm = self.m.bpm, patterns = { [0] = { { s = 0, p = n.p, l = 2, i = n.i } } }, song = { 0 } }
  local data = music.render(tmp, { 0 })
  local src = love.audio.newSource(data, "static")
  src:play()
end

return Music
