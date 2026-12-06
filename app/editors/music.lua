-- The music editor: a piano roll for 16 patterns, and a song row that plays them in order.
--
-- Click an empty spot to add a note (drag right to make it longer). Click a note or right-click to remove it.
-- Pick the instrument first: Lead, Bass, Pad, Pluck, or drums (Kick, Snare, Hat).
-- Space plays the pattern, Shift+Space plays the whole song. Mouse wheel scrolls up and down the keys.
-- Ctrl+C / Ctrl+V copy and paste a pattern, Ctrl+Z / Ctrl+Y undo and redo.
-- Play notes on your computer keyboard: A W S E D F T G Y H U J K = one octave (Z / X: lower / higher).
-- With Record on, each note you play is written at the cursor (the blue line), which then moves on.
-- Shift+drag selects notes: arrows move them (Shift+up/down = an octave), Delete removes them.
-- Chord buttons drop a whole chord at the cursor.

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
  self.octave = 24       -- the lowest note the computer keyboard plays (C4)
  self.cursor = 0        -- where recorded notes and chords go
  self.rec_len = 2       -- how long recorded notes are, in steps
  self.selected = {}     -- notes picked with Shift+drag
  self.m.mix = self.m.mix or {}
  return self
end

-- the computer keyboard as a piano: the A row is the white keys, the row above the black keys
local PIANO = { a = 0, w = 1, s = 2, e = 3, d = 4, f = 5, t = 6, g = 7, y = 8, h = 9, u = 10, j = 11, k = 12,
                o = 13, l = 14, p = 15 }
Music.PIANO = PIANO

-- chords: the notes above the root (in semitones), and where the root sits in the scale of C
local CHORDS = {
  { "C", 0, { 0, 4, 7 } }, { "Dm", 2, { 0, 3, 7 } }, { "Em", 4, { 0, 3, 7 } }, { "F", 5, { 0, 4, 7 } },
  { "G", 7, { 0, 4, 7 } }, { "Am", 9, { 0, 3, 7 } }, { "G7", 7, { 0, 4, 7, 10 } },
}
Music.CHORDS = CHORDS

-- put a note at the cursor and move the cursor on (when recording / using chords)
function Music:place(pitch, len, advance)
  local notes = self.m.patterns[self.pattern]
  local idx = self:note_at(self.cursor, pitch)
  if idx then table.remove(notes, idx) end
  table.insert(notes, { s = self.cursor, p = math.max(0, math.min(63, pitch)),
                        l = math.max(1, math.min(music.STEPS - self.cursor, len)), i = self.inst })
  self.dirty = true
  if advance then self.cursor = (self.cursor + len) % music.STEPS end
end

function Music:chord(c)
  self:push_undo()
  local root = self.octave + c[2]
  for _, d in ipairs(c[3]) do self:place(root + d, 4, false) end
  local tmp = { bpm = self.m.bpm, patterns = { [0] = {} }, song = { 0 } }
  for _, d in ipairs(c[3]) do table.insert(tmp.patterns[0], { s = 0, p = root + d, l = 3, i = self.inst }) end
  love.audio.newSource(music.render(tmp, { 0 }), "static"):play()
  self.cursor = (self.cursor + 4) % music.STEPS
end

-- move / delete the selected notes
function Music:move_selected(ds, dp)
  if not next(self.selected) then return false end
  self:push_undo()
  for n in pairs(self.selected) do
    n.s = math.max(0, math.min(music.STEPS - n.l, n.s + ds))
    n.p = math.max(0, math.min(63, n.p + dp))
  end
  self.dirty = true
  return true
end

function Music:delete_selected()
  if not next(self.selected) then return false end
  self:push_undo()
  local notes = self.m.patterns[self.pattern]
  for i = #notes, 1, -1 do if self.selected[notes[i]] then table.remove(notes, i) end end
  self.selected = {}
  self.dirty = true
  return true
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
    if key == "z" then self.selected = {}; self:restore(self.undo, self.redo)
    elseif key == "y" then self.selected = {}; self:restore(self.redo, self.undo)
    elseif key == "c" then
      -- copy the selected notes, or the whole pattern
      if next(self.selected) then
        local list, first = {}, music.STEPS
        for n in pairs(self.selected) do list[#list + 1] = n; first = math.min(first, n.s) end
        self.clip = copy_notes(list)
        for _, n in ipairs(self.clip) do n.s = n.s - first end
        self.clip.part = true
      else
        self.clip = copy_notes(self.m.patterns[self.pattern])
      end
    elseif key == "v" and self.clip then
      self:push_undo()
      if self.clip.part then
        -- a few notes: paste them at the cursor
        local notes = self.m.patterns[self.pattern]
        self.selected = {}
        for _, n in ipairs(self.clip) do
          local c = { s = n.s + self.cursor, p = n.p, l = n.l, i = n.i }
          if c.s < music.STEPS then c.l = math.min(c.l, music.STEPS - c.s); table.insert(notes, c); self.selected[c] = true end
        end
      else
        self.m.patterns[self.pattern] = copy_notes(self.clip)
      end
      self.dirty = true
    end
    return
  end
  -- the computer keyboard piano
  local semi = PIANO[key]
  if semi then
    local pitch = self.octave + semi
    self:preview({ p = pitch, i = self.inst })
    if self.recording then self:push_undo(); self:place(pitch, self.rec_len, true) end
    return
  end
  if key == "z" then self.octave = math.max(0, self.octave - 12); return end
  if key == "x" then self.octave = math.min(48, self.octave + 12); return end
  -- selected notes
  local big = ui.shift() and 12 or 1
  if key == "up" and self:move_selected(0, big) then return end
  if key == "down" and self:move_selected(0, -big) then return end
  if key == "left" and self:move_selected(-1, 0) then return end
  if key == "right" and self:move_selected(1, 0) then return end
  if (key == "delete" or key == "backspace") and self:delete_selected() then return end
  if key == "escape" then self.selected = {}; return end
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
  -- loop marker: where the song goes back to after the end (slot 1 = the whole song loops)
  local loop = self.m.loop or 1
  if loop > #self.m.song then loop = 1 end
  if #self.m.song > 1 then
    local ly2 = ay + 76
    ui.text("loop from slot", lx, ly2 + 5, "dim", theme.font("sans", 12))
    local f12 = theme.font("sans", 12)
    if ui.button("-", lx + 96, ly2, 22, 24, { font = f12 }) then self.m.loop = math.max(1, loop - 1); self.dirty = true end
    ui.text(tostring(loop), lx + 118, ly2 + 5, "text", f12, "center", 26)
    if ui.button("+", lx + 144, ly2, 22, 24, { font = f12 }) then self.m.loop = math.min(#self.m.song, loop + 1); self.dirty = true end
    ui.tip("Slots before this one are an intro: they play once, then the song loops from here.", lx, ly2, 170, 24)
    if self.m.loop == 1 then self.m.loop = nil end
    -- a little arrow over the slot the loop goes back to
    if loop > 1 then
      local bx = lx + ((loop - 1) % 5) * 36
      local by = sy + 42 + math.floor((loop - 1) / 5) * 34
      ui.text("↺", bx + 10, by - 14, "accent", theme.font("bold", 12))
    end
  end

  -- top controls: one tidy flow that wraps onto more rows when the space is narrow
  local left = lx + 4 * 46 + 20
  local f12 = theme.font("sans", 12)
  local fl = ui.flow(left, y + 12, x + w - 10 - left, 28, 6)
  local bx, by = fl:place(110)
  if ui.button("Play pattern", bx, by, 110, 28, { style = "accent", font = font }) then self:play({ self.pattern }) end
  bx, by = fl:place(90)
  if ui.button("Play song", bx, by, 90, 28, { font = font }) then self:play(self.m.song) end
  bx, by = fl:place(60)
  if ui.button("Stop", bx, by, 60, 28, { font = font }) then self:stop() end
  fl:skip(8)
  bx, by = fl:place(46 + 24 + 60 + 24)
  ui.text("tempo", bx, by + 6, "dim", font)
  if ui.button("-", bx + 46, by, 24, 28, { font = font }) then self:push_undo(); self.m.bpm = math.max(40, self.m.bpm - 5); self.dirty = true end
  ui.text(self.m.bpm .. " bpm", bx + 70, by + 6, "text", font, "center", 60)
  if ui.button("+", bx + 130, by, 24, 28, { font = font }) then self:push_undo(); self.m.bpm = math.min(240, self.m.bpm + 5); self.dirty = true end
  fl:newline()

  -- instruments, and the chosen one's volume in the mix
  fl:text("instrument", font, "dim")
  for i, inst in ipairs(music.INSTRUMENTS) do
    local bw = font:getWidth(inst.name) + 24
    bx, by = fl:place(bw, 26)
    if ui.button(inst.name, bx, by, bw, 26, { style = self.inst == i and "accent" or "normal", font = font }) then
      self.inst = i
    end
    theme.set(palette.color(inst.color))
    love.graphics.rectangle("fill", bx + 4, by + 21, bw - 8, 3)
  end
  local vol = self.m.mix[self.inst] or 1
  fl:skip(8)
  bx, by = fl:place(144, 26)
  ui.text("volume", bx, by + 6, "dim", f12)
  if ui.button("-", bx + 48, by, 22, 26, { font = f12, tip = "Quieter (this instrument only)" }) then
    self.m.mix[self.inst] = math.max(0, math.floor(vol * 10 - 1 + 0.5) / 10); self.dirty = true
  end
  ui.text(math.floor(vol * 100 + 0.5) .. "%", bx + 70, by + 6, "text", f12, "center", 44)
  if ui.button("+", bx + 114, by, 22, 26, { font = f12, tip = "Louder (this instrument only)" }) then
    self.m.mix[self.inst] = math.min(2, math.floor(vol * 10 + 1 + 0.5) / 10); self.dirty = true
  end
  fl:newline()

  -- playing and writing with the computer keyboard, and chords
  bx, by = fl:place(100, 26)
  if ui.button(self.recording and "● Recording" or "● Record", bx, by, 100, 26,
      { font = f12, style = self.recording and "accent" or "normal",
        tip = "When on, every note you play on the keyboard (A W S E D F T G Y H U J K) is written at the blue cursor" }) then
    self.recording = not self.recording
  end
  local okt = "octave " .. (math.floor(self.octave / 12) + 2)
  bx, by = fl:place(f12:getWidth(okt) + 8 + 48, 26)
  ui.text(okt, bx, by + 6, "dim", f12)
  ui.tip("A W S E D F T G Y H U J K play notes like a piano. Z / X: octave down / up.", bx, by, f12:getWidth(okt), 26)
  local ox = bx + f12:getWidth(okt) + 8
  if ui.button("Z", ox, by, 22, 26, { font = f12, tip = "Octave down (Z)" }) then self.octave = math.max(0, self.octave - 12) end
  if ui.button("X", ox + 24, by, 22, 26, { font = f12, tip = "Octave up (X)" }) then self.octave = math.min(48, self.octave + 12) end
  fl:skip(8)
  fl:text("chords", f12, "dim")
  for _, c in ipairs(CHORDS) do
    local bw = f12:getWidth(c[1]) + 16
    bx, by = fl:place(bw, 26)
    if ui.button(c[1], bx, by, bw, 26, { font = f12,
        tip = c[1] .. " chord: " .. #c[3] .. " notes at the cursor (one beat long). Try C, F, G, C or Am, F, C, G." }) then
      self:chord(c)
    end
  end
  local roll_top = fl:bottom() + 14

  -- piano roll
  local keys_w = 44
  local rx, ry = left + keys_w, roll_top
  local rw = x + w - rx - 16
  local rh = math.max(60, y + h - roll_top - 40)
  local step_w = math.floor(rw / music.STEPS)
  rw = step_w * music.STEPS
  local row_h = 14
  local rows = math.floor(rh / row_h)
  rh = rows * row_h
  if ui.inside(left, ry, rw + keys_w, rh) and ui.wheel ~= 0 then
    self.top = math.max(rows - 1, math.min(63, self.top + (ui.wheel > 0 and 3 or -3)))
  end
  self.top = math.max(rows - 1, math.min(63, self.top))
  ui.scissor(left, ry, rw + keys_w, rh)
  for r = 0, rows - 1 do
    local p = self.top - r
    local yy = ry + r * row_h
    local black = BLACK[p % 12]
    ui.rect(black and "deep" or "bg", rx, yy, rw, row_h)
    ui.rect(black and "panel2" or theme.hex("e9e1d6"), left, yy, keys_w - 2, row_h - 1)
    if p % 12 == 0 then
      ui.text(audio.note_name(p), left + 2, yy, "bg", theme.font("bold", 10))
      ui.rect(theme.a("text", 0.08), rx, yy + row_h - 1, rw, 1)
    end
  end
  for s = 0, music.STEPS do
    ui.rect(theme.a("text", s % 4 == 0 and 0.10 or 0.03), rx + s * step_w, ry, 1, rh)
  end
  -- the cursor: where recorded notes and chords go
  ui.rect(theme.a("fn", 0.6), rx + self.cursor * step_w, ry, 2, rh)
  for _, n in ipairs(notes) do
    local r = self.top - n.p
    if r >= 0 and r < rows then
      local inst = music.INSTRUMENTS[n.i] or music.INSTRUMENTS[1]
      theme.set(palette.color(inst.color))
      love.graphics.rectangle("fill", rx + n.s * step_w + 1, ry + r * row_h + 1, n.l * step_w - 2, row_h - 2, 3, 3)
      if self.selected[n] then ui.border("text", rx + n.s * step_w, ry + r * row_h, n.l * step_w, row_h, 3) end
    end
  end
  -- mouse
  local over = ui.inside(rx, ry, rw, rh)
  local step = math.floor((ui.mx - rx) / step_w)
  local pitch = self.top - math.floor((ui.my - ry) / row_h)
  -- the ruler above the roll: click it to move the cursor
  ui.rect("panel", rx, ry - 12, rw, 10, 3)
  ui.rect("fn", rx + self.cursor * step_w, ry - 12, step_w, 10, 3)
  ui.tip("The cursor: recorded notes and chords go here. Click to move it.", rx, ry - 12, rw, 10)
  if ui.clicked(rx, ry - 14, rw, 14) then self.cursor = math.max(0, math.min(music.STEPS - 1, math.floor((ui.mx - rx) / step_w))) end
  -- Shift+drag: pick notes with a box
  if over and ui.shift() and ui.pressed and not ui.consumed then
    ui.consumed = true
    self.box = { s0 = step, p0 = pitch }
  end
  if self.box then
    local s0, s1 = math.min(self.box.s0, step), math.max(self.box.s0, step)
    local p0, p1 = math.min(self.box.p0, pitch), math.max(self.box.p0, pitch)
    ui.border("fn", rx + s0 * step_w, ry + (self.top - p1) * row_h, (s1 - s0 + 1) * step_w, (p1 - p0 + 1) * row_h)
    if not ui.down then
      self.selected = {}
      for _, n in ipairs(notes) do
        if n.p >= p0 and n.p <= p1 and n.s <= s1 and n.s + n.l - 1 >= s0 then self.selected[n] = true end
      end
      self.box = nil
    end
  end
  if over and ui.clicked(rx, ry, rw, rh) then
    self.selected = {}
    self.cursor = math.max(0, math.min(music.STEPS - 1, step))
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
    ui.border(theme.a("text", 0.5), rx + step * step_w, ry + math.floor((ui.my - ry) / row_h) * row_h, step_w, row_h)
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
  ui.scissor()
  local fs = theme.font("sans", 12)
  ui.text(theme.fit(("pattern %d  ·  %d notes  ·  space: play pattern  ·  shift+space: play song  ·  1-7: instrument"):format(
    self.pattern, #notes), fs, x + w - 220 - left), left, ry + rh + 10, "faint", fs)
  ui.text("in your game:  music(0)", x + w - 200, ry + rh + 10, "faint", theme.font("mono", 12))
end

-- hear a note when you place it
function Music:preview(n)
  local tmp = { bpm = self.m.bpm, patterns = { [0] = { { s = 0, p = n.p, l = 2, i = n.i } } }, song = { 0 }, mix = self.m.mix }
  local data = music.render(tmp, { 0 })
  local src = love.audio.newSource(data, "static")
  src:play()
end

return Music
