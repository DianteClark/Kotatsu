-- The sound effects editor: 64 slots, each 32 notes.
--
-- Draw notes in the big area (left drag = pitch, right drag = silence), set loudness in the volume row.
-- The pen wave and effect are used for every note you draw. Space plays, [ ] change slot,
-- Ctrl+C / Ctrl+V copy and paste a sound, Ctrl+Z / Ctrl+Y undo and redo.
-- Presets give you a starting point: press one, then tweak it.

local ui = require("ui.ui")
local theme = require("ui.theme")
local audio = require("runtime.audio")
local palette = require("runtime.palette")
local json = require("lib.json")

local Sfx = {}
Sfx.__index = Sfx

local WAVE_COLORS = { 12, 11, 9, 14, 13, 6 }

function Sfx.new(project)
  local self = setmetatable({ project = project }, Sfx)
  self.bank = audio.load_bank(project.dir, json)
  self.slot = 0
  self.pen_wave, self.pen_fx, self.pen_vol = 3, 0, 5
  self.col = 1           -- where notes typed on the keyboard go (1-32)
  self.octave = 24
  self.undo, self.redo = {}, {}
  self.dirty = false
  return self
end

function Sfx:def()
  if not self.bank[self.slot] then self.bank[self.slot] = audio.empty() end
  return self.bank[self.slot]
end

local function copy_def(d)
  local c = { speed = d.speed, notes = {} }
  for i, n in ipairs(d.notes) do c.notes[i] = { n[1], n[2], n[3], n[4] } end
  return c
end

function Sfx:push_undo()
  self.undo[#self.undo + 1] = { slot = self.slot, def = copy_def(self:def()) }
  if #self.undo > 80 then table.remove(self.undo, 1) end
  self.redo = {}
end

function Sfx:restore(from, to)
  local s = table.remove(from)
  if not s then return end
  to[#to + 1] = { slot = s.slot, def = copy_def(self.bank[s.slot] or audio.empty()) }
  self.bank[s.slot] = s.def
  self.slot = s.slot
  self:changed()
end

function Sfx:changed()
  self.dirty = true
  self.wave_cache = nil
end

function Sfx:save()
  if not self.dirty then return false end
  audio.save_bank(self.project.dir, json, self.bank)
  self.dirty = false
  return true
end

function Sfx:play()
  if self.source then self.source:stop() end
  local def = self:def()
  if audio.length(def) == 0 then return end
  self.source = love.audio.newSource(audio.render(def), "static")
  self.source:play()
  self.play_start = love.timer.getTime()
end

-- sound files dropped on the window (sounds/ in the project): play or delete them
function Sfx:draw_sound_files(x, y, w, h)
  if h < 50 then return end
  local f, fb = theme.font("sans", 12), theme.font("bold", 13)
  ui.text("Sound files", x, y, "text", fb)
  local dir = self.project.dir .. "/sounds"
  local files = love.filesystem.getDirectoryItems(dir)
  table.sort(files)
  if #files == 0 then
    ui.text("Drop .wav, .ogg or .mp3 files on the window to add them. Play them with sound(\"name\").",
            x, y + 22, "faint", f, "left", w)
    return
  end
  local ry = y + 24
  for _, file in ipairs(files) do
    if ry + 22 > y + h then break end
    local name = file:gsub("%.%w+$", "")
    if ui.button("▶", x, ry, 24, 22, { font = f, tip = "Listen" }) then
      if self.file_src then self.file_src:stop() end
      self.file_src = love.audio.newSource(dir .. "/" .. file, "static")
      self.file_src:play()
    end
    ui.text(theme.fit(('sound("%s")'):format(name), theme.font("mono", 12), w - 64), x + 30, ry + 4, "fn", theme.font("mono", 12))
    if ui.button("x", x + w - 24, ry, 24, 22, { font = f, tip = "Delete " .. file }) then
      love.filesystem.remove(dir .. "/" .. file)
    end
    ry = ry + 26
  end
end

function Sfx:keypressed(key)
  if ui.ctrl() then
    if key == "z" then self:restore(self.undo, self.redo)
    elseif key == "y" then self:restore(self.redo, self.undo)
    elseif key == "c" then self.clip = copy_def(self:def())
    elseif key == "v" and self.clip then self:push_undo(); self.bank[self.slot] = copy_def(self.clip); self:changed() end
    return
  end
  if key == "space" then self:play() end
  if key == "[" then self.slot = math.max(0, self.slot - 1) end
  if key == "]" then self.slot = math.min(audio.SLOTS - 1, self.slot + 1) end
  -- type notes like a tracker: the keyboard is a piano, each note goes in the next column
  local semi = require("app.editors.music").PIANO[key]
  if semi then
    self:push_undo()
    local def = self:def()
    local pitch = math.min(63, self.octave + semi)
    def.notes[self.col] = { pitch, self.pen_wave, self.pen_vol, self.pen_fx }
    self:changed()
    -- hear just that note
    local one = audio.empty()
    one.speed = 16
    one.notes[1] = { pitch, self.pen_wave, self.pen_vol, self.pen_fx }
    love.audio.newSource(audio.render(one), "static"):play()
    self.col = self.col % audio.NOTES + 1
  elseif key == "z" then self.octave = math.max(0, self.octave - 12)
  elseif key == "x" then self.octave = math.min(48, self.octave + 12)
  elseif key == "left" then self.col = (self.col - 2) % audio.NOTES + 1
  elseif key == "right" then self.col = self.col % audio.NOTES + 1
  elseif key == "backspace" or key == "delete" then
    self:push_undo()
    if key == "backspace" then self.col = (self.col - 2) % audio.NOTES + 1 end
    self:def().notes[self.col][3] = 0
    self:changed()
  end
end

-- the rendered waveform, for the little preview at the bottom
function Sfx:waveform()
  if self.wave_cache and self.wave_cache.slot == self.slot then return self.wave_cache end
  local def = self:def()
  local data = audio.length(def) > 0 and audio.render(def) or nil
  self.wave_cache = { slot = self.slot, data = data }
  return self.wave_cache
end

function Sfx:draw(x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local font = theme.font("sans", 13)
  local def = self:def()

  -- slot grid on the left (fewer columns when space is tight)
  local gs = w < 900 and 26 or 30
  local cols = math.max(4, math.min(8, math.floor((math.min(272, w * 0.3) + 4) / (gs + 4))))
  local gx, gy = x + 16, y + 40
  ui.text("Sounds", gx, y + 12, "text", theme.font("bold", 14))
  for n = 0, audio.SLOTS - 1 do
    local bx, by = gx + (n % cols) * (gs + 4), gy + math.floor(n / cols) * (gs + 4)
    local has = self.bank[n] and audio.length(self.bank[n]) > 0
    local style = (n == self.slot) and "accent" or "normal"
    if ui.button(tostring(n), bx, by, gs, gs, { style = style, font = theme.font(has and "bold" or "sans", 12) }) then
      self.slot = n
    end
    if has and n ~= self.slot then ui.rect("accent", bx + gs - 7, by + 3, 4, 4, 2) end
  end
  local rows = math.ceil(audio.SLOTS / cols)
  local left = gx + cols * (gs + 4) + 36  -- (room for the C3..C7 labels)
  local files_y = gy + rows * (gs + 4) + 16
  if y + h - files_y > 60 then self:draw_sound_files(gx, files_y, cols * (gs + 4), y + h - files_y - 10) end

  -- top controls: they wrap onto more rows when there isn't room (nothing gets hidden or overlaps)
  local fl = ui.flow(left, y + 12, x + w - 10 - left, 28, 6)
  local tx, ty = fl:place(74)
  ui.text("SFX " .. self.slot, tx, ty + 4, "text", theme.font("bold", 16))
  local bx, by = fl:place(110)
  if ui.button("Play  (space)", bx, by, 110, 28, { style = "accent", font = font }) then self:play() end
  bx, by = fl:place(font:getWidth("speed") + 6 + 84)
  ui.text("speed", bx, by + 6, "dim", font)
  bx = bx + font:getWidth("speed") + 6
  if ui.button("-", bx, by, 24, 28, { font = font }) then self:push_undo(); def.speed = math.max(1, def.speed - 1); self:changed() end
  ui.text(tostring(def.speed), bx + 24, by + 6, "text", font, "center", 30)
  if ui.button("+", bx + 54, by, 24, 28, { font = font }) then self:push_undo(); def.speed = math.min(64, def.speed + 1); self:changed() end
  fl:newline()
  -- the Sound lab: make a new sound from an idea (a new variation every click), then change it
  fl:text("make", font, "dim")
  for _, p in ipairs(audio.PRESETS) do
    local bw = font:getWidth(p[1]) + 16
    bx, by = fl:place(bw)
    if ui.button(p[1], bx, by, bw, 28, { font = font, tip = "A new " .. p[1]:lower() .. " sound (click again for another)" }) then
      self:push_undo()
      self.bank[self.slot] = p[2]()
      self:changed()
      self:play()
    end
  end
  fl:newline()
  fl:text("change it", font, "dim")
  local changes = {
    { "Mutate", "A small random change: click a few times to explore", function(d) return audio.mutate(d) end },
    { "Higher", "Every note up a step (Shift: an octave)", function(d) return audio.transpose(d, ui.shift() and 12 or 1) end },
    { "Lower", "Every note down a step (Shift: an octave)", function(d) return audio.transpose(d, ui.shift() and -12 or -1) end },
    { "Reverse", "Play it backwards", function(d) return audio.reverse(d) end },
    { "Louder", "Every note a little louder", function(d) return audio.loudness(d, 1) end },
    { "Softer", "Every note a little softer", function(d) return audio.loudness(d, -1) end },
  }
  for _, c in ipairs(changes) do
    local bw = font:getWidth(c[1]) + 16
    bx, by = fl:place(bw)
    if ui.button(c[1], bx, by, bw, 28, { font = font, tip = c[2] }) and audio.length(def) > 0 then
      self:push_undo()
      self.bank[self.slot] = c[3](def)
      self:changed()
      self:play()
    end
  end
  fl:newline()

  -- pen: wave and effect
  fl:text("pen wave", font, "dim")
  for i, name in ipairs(audio.WAVES) do
    local bw = font:getWidth(name) + 18
    bx, by = fl:place(bw, 26)
    if ui.button(name, bx, by, bw, 26, { style = self.pen_wave == i - 1 and "accent" or "normal", font = font }) then
      self.pen_wave = i - 1
    end
    theme.set(palette.color(WAVE_COLORS[i]))
    love.graphics.rectangle("fill", bx + 4, by + 20, bw - 8, 3)
  end
  fl:newline()
  fl:text("effect", font, "dim")
  for i, name in ipairs(audio.EFFECTS) do
    local bw = font:getWidth(name) + 16
    bx, by = fl:place(bw, 26)
    if ui.button(name, bx, by, bw, 26, { style = self.pen_fx == i - 1 and "accent" or "normal", font = font }) then
      self.pen_fx = i - 1
    end
  end
  local py = fl:bottom() - 26

  -- note grid
  local area_x, area_w = left, x + w - left - 20
  local col_w = math.floor(area_w / audio.NOTES)
  area_w = col_w * audio.NOTES
  local pitch_y = py + 42
  -- the room left is shared: pitch gets most, then volume, then the waveform (left out on short windows)
  local room = y + h - 30 - pitch_y
  local vol_h = room > 300 and 70 or 52
  local wave_h = room > 330 and math.min(110, math.floor(room * 0.22)) or 0
  local pitch_h = math.max(60, room - vol_h - 10 - (wave_h > 0 and (wave_h + 22 + 14) or 14))
  local vol_y = pitch_y + pitch_h + 10
  ui.rect("panel", area_x, pitch_y, area_w, pitch_h, 6)
  ui.rect("panel", area_x, vol_y, area_w, vol_h, 6)
  -- octave lines
  for o = 1, 5 do
    local ly = pitch_y + pitch_h - (o * 12 / 63) * pitch_h
    ui.rect(theme.a("text", 0.05), area_x, ly, area_w, 1)
    ui.text("C" .. (o + 2), area_x - 26, ly - 7, "faint", theme.font("sans", 11))
  end
  local length = audio.length(def)
  -- drawing with the mouse also moves the typing column
  if ui.down and ui.inside(area_x, pitch_y, area_w, pitch_h) then
    self.col = math.max(1, math.min(audio.NOTES, math.floor((ui.mx - area_x) / col_w) + 1))
  end
  -- the column keyboard notes go into
  ui.rect(theme.a("fn", 0.18), area_x + (self.col - 1) * col_w, pitch_y, col_w, pitch_h)
  ui.tip("Type notes here with your keyboard: A W S E D F T G Y H U J K (Z / X: octave). Arrows move.",
         area_x + (self.col - 1) * col_w, pitch_y, col_w, pitch_h)
  for i, n in ipairs(def.notes) do
    local nx = area_x + (i - 1) * col_w
    if i > length then ui.rect(theme.hex("000000", 0.18), nx, pitch_y, col_w, pitch_h) end
    if n[3] > 0 then
      local top = pitch_y + pitch_h - ((n[1] + 1) / 64) * pitch_h
      local c = palette.color(WAVE_COLORS[n[2] + 1])
      love.graphics.setColor(c[1], c[2], c[3], 0.25 + 0.75 * n[3] / 7)
      love.graphics.rectangle("fill", nx + 2, top, col_w - 4, pitch_y + pitch_h - top)
      love.graphics.setColor(c)
      love.graphics.rectangle("fill", nx + 2, top, col_w - 4, 4)
      local vh = n[3] / 7 * (vol_h - 8)
      ui.rect("accent2", nx + 3, vol_y + vol_h - 4 - vh, col_w - 6, vh)
      if n[4] > 0 then
        ui.text(audio.EFFECTS[n[4] + 1]:sub(1, 2), nx, vol_y + vol_h + 4, "faint", theme.font("sans", 10), "center", col_w)
      end
    end
  end
  ui.text("pitch", area_x, pitch_y - 16, "faint", theme.font("sans", 11))
  ui.text("volume", area_x, vol_y + 4, "faint", theme.font("sans", 11))

  -- drawing notes with the mouse
  local over_pitch = ui.inside(area_x, pitch_y, area_w, pitch_h)
  local over_vol = ui.inside(area_x, vol_y, area_w, vol_h)
  local col = math.floor((ui.mx - area_x) / col_w) + 1
  if (over_pitch or over_vol) and ui.clicked(area_x, pitch_y, area_w, vol_y + vol_h - pitch_y) then
    self:push_undo()
    self.drag = over_pitch and "pitch" or "vol"
  end
  if (over_pitch or over_vol) and love.mouse.isDown(2) then
    if not self.rdrag then self:push_undo(); self.rdrag = true end
    if col >= 1 and col <= audio.NOTES then def.notes[col][3] = 0; self:changed() end
  elseif not love.mouse.isDown(2) then
    self.rdrag = nil
  end
  if self.drag then
    if ui.down and col >= 1 and col <= audio.NOTES then
      local n = def.notes[col]
      if self.drag == "pitch" then
        local p = math.floor((pitch_y + pitch_h - ui.my) / pitch_h * 64)
        n[1] = math.max(0, math.min(63, p))
        n[2], n[4] = self.pen_wave, self.pen_fx
        if n[3] == 0 then n[3] = self.pen_vol end
      else
        local v = math.floor((vol_y + vol_h - ui.my) / vol_h * 8)
        n[3] = math.max(0, math.min(7, v))
        if n[3] > 0 then self.pen_vol = n[3] end
      end
      self:changed()
    elseif not ui.down then
      self.drag = nil
    end
  end
  if over_pitch and col >= 1 and col <= audio.NOTES then
    local p = math.max(0, math.min(63, math.floor((pitch_y + pitch_h - ui.my) / pitch_h * 64)))
    ui.text(audio.note_name(p), area_x + (col - 1) * col_w, pitch_y + 4, "text", theme.font("bold", 11), "center", col_w)
  end

  -- playhead
  if self.source and self.source:isPlaying() then
    local t = love.timer.getTime() - self.play_start
    local i = t / (def.speed / 120)
    ui.rect("text", area_x + i * col_w, pitch_y, 2, vol_y + vol_h - pitch_y)
  end

  -- waveform preview
  local wy, wh = vol_y + vol_h + 22, wave_h
  local wf = wh > 0 and self:waveform() or {}
  if wh > 0 then ui.rect("panel", area_x, wy, area_w, wh, 6) end
  if wh > 0 and wf.data then
    local count = wf.data:getSampleCount()
    local step = math.max(1, math.floor(count / area_w))
    theme.set("good")
    for px2 = 0, area_w - 1 do
      local s0 = px2 * step
      if s0 >= count then break end
      local lo, hi = 0, 0
      for k = s0, math.min(count - 1, s0 + step - 1), math.max(1, math.floor(step / 8)) do
        local v = wf.data:getSample(k)
        if v < lo then lo = v end
        if v > hi then hi = v end
      end
      love.graphics.rectangle("fill", area_x + px2, wy + wh / 2 - hi * wh / 2 / 0.35, 1,
                              math.max(1, (hi - lo) * wh / 2 / 0.35))
    end
    ui.text(("%.2f s"):format(count / audio.RATE), area_x + area_w - 60, wy + 4, "faint", theme.font("sans", 11))
  elseif wh > 0 then
    ui.text("draw some notes, or press a preset", area_x + 12, wy + wh / 2 - 8, "faint", font)
  end
  local call = "in your game:  sfx(" .. self.slot .. ")"
  local mono12 = theme.font("mono", 12)
  ui.text(call, left, y + h - 26 + 4, "faint", mono12)
  local kx = left + mono12:getWidth(call) + 24
  local hint = ("keyboard: A W S E D F T G Y H U J K type notes  ·  octave %d (Z / X)"):format(math.floor(self.octave / 12) + 2)
  if x + w - 10 - kx > 120 then
    ui.text(theme.fit(hint, theme.font("sans", 12), x + w - 10 - kx), kx, y + h - 26 + 5, "faint", theme.font("sans", 12))
  end
end

return Sfx
