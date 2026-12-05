-- Kotatsu's tiny synthesizer: turns sound effect notes into audio. No sound files needed.
--
-- A sound effect (sfx) is 32 notes played one after another:
--   { speed = 16, notes = { { pitch, wave, volume, effect }, ... } }
--   pitch   0-63   (0 = C2, 12 = C3, 24 = C4 ...)
--   wave    0-5    see WAVES below
--   volume  0-7    0 = silent (the note is a rest)
--   effect  0-7    see EFFECTS below
--   speed   1-64   how long each note lasts, in 1/120ths of a second (like PICO-8)

local audio = {}

audio.RATE = 22050
audio.NOTES = 32
audio.SLOTS = 64
audio.WAVES = { "sine", "triangle", "saw", "square", "pulse", "noise" }
audio.EFFECTS = { "none", "slide", "vibrato", "drop", "fade in", "fade out", "arpeggio", "echo" }

local TAU = math.pi * 2
local NOTE_NAMES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }

function audio.note_name(p)
  return NOTE_NAMES[p % 12 + 1] .. (math.floor(p / 12) + 2)
end

function audio.freq(p) return 65.406 * 2 ^ (p / 12) end

function audio.empty()
  local notes = {}
  for i = 1, audio.NOTES do notes[i] = { 24, 0, 0, 0 } end
  return { speed = 16, notes = notes }
end

-- the last note that makes a sound (so effects don't trail long silences)
function audio.length(def)
  local last = 0
  for i, n in ipairs(def.notes) do if n[3] > 0 then last = i end end
  return last
end

local function wave_sample(w, phase, state)
  local t = phase % 1
  if w == 0 then return math.sin(phase * TAU)
  elseif w == 1 then return 1 - 4 * math.abs(t - 0.5)
  elseif w == 2 then return 2 * t - 1
  elseif w == 3 then return t < 0.5 and 0.7 or -0.7
  elseif w == 4 then return t < 0.25 and 0.7 or -0.7
  else
    -- noise: a new random value every half cycle, so pitch still matters
    local step = math.floor(phase * 2)
    if step ~= state.noise_step then
      state.noise_step = step
      state.noise_val = math.random() * 2 - 1
    end
    return state.noise_val
  end
end

-- render a sound effect into LÖVE SoundData (mono, 16-bit)
function audio.render(def, master)
  master = master or 0.3
  local count = audio.length(def)
  local per_note = math.max(1, math.floor(audio.RATE * (def.speed or 16) / 120))
  local total = math.max(1, count * per_note)
  -- echo notes ring on a little after the end
  local has_echo = false
  for i = 1, count do if def.notes[i][4] == 7 then has_echo = true end end
  local echo_gap = math.floor(audio.RATE * 0.11)
  if has_echo then total = total + echo_gap * 3 end
  local buf = {}
  for i = 0, total - 1 do buf[i] = 0 end
  local phase, state = 0, {}
  local prev_freq = nil
  local prev_vol = 0
  local s = 0
  for i = 1, count do
    local n = def.notes[i]
    local pitch, w, vol, fx = n[1], n[2], n[3] / 7, n[4]
    local f = audio.freq(pitch)
    local from = (fx == 1 and prev_freq) or f
    for k = 0, per_note - 1 do
      local t = k / per_note
      local freq = from + (f - from) * t
      if fx == 2 then freq = freq * (1 + 0.025 * math.sin(k / audio.RATE * TAU * 7)) end
      if fx == 3 then freq = freq * (1 - t * 0.9) end
      -- arpeggio: hop quickly between the note, 4 and 7 semitones up (a chord, the chiptune way)
      if fx == 6 then freq = freq * 2 ^ (({ 0, 4, 7 })[math.floor(k / audio.RATE * 30) % 3 + 1] / 12) end
      local v = vol
      if fx == 4 then v = vol * t elseif fx == 5 then v = vol * (1 - t) end
      -- smooth the start of each note a little to avoid clicks
      if k < 40 then v = prev_vol + (v - prev_vol) * (k / 40) end
      phase = phase + freq / audio.RATE
      local sample = vol > 0 and wave_sample(w, phase, state) * v * master or 0
      buf[s] = buf[s] + sample
      -- echo: the same sound again, quieter, three times
      if fx == 7 and sample ~= 0 then
        for r = 1, 3 do
          local at = s + echo_gap * r
          if at < total then buf[at] = buf[at] + sample * (0.45 ^ r) end
        end
      end
      s = s + 1
    end
    if vol > 0 then prev_freq = f end
    prev_vol = (fx == 5) and 0 or vol
  end
  local data = love.sound.newSoundData(total, audio.RATE, 16, 1)
  for i = 0, total - 1 do data:setSample(i, math.max(-1, math.min(1, buf[i]))) end
  return data
end

-- ready-made starting points (the editor's preset buttons)
local function make(speed, fn)
  local def = audio.empty()
  def.speed = speed
  for i = 1, audio.NOTES do
    local p, w, v, e = fn(i)
    if p then def.notes[i] = { math.max(0, math.min(63, math.floor(p))), w or 0, v or 0, e or 0 } end
  end
  return def
end

audio.PRESETS = {
  { "Jump", function() return make(4, function(i) if i <= 8 then return 20 + i * 3, 3, 6 - math.floor(i / 3) end end) end },
  { "Coin", function() return make(6, function(i)
      if i == 1 then return 43, 3, 6 elseif i == 2 then return 50, 3, 6 elseif i <= 5 then return 50, 3, 7 - i, 0 end end) end },
  { "Laser", function() return make(3, function(i) if i <= 10 then return 55 - i * 4, 2, 6, 0 end end) end },
  { "Explosion", function() return make(6, function(i) if i <= 14 then return 30 - i, 5, math.max(1, 7 - math.floor(i / 2)) end end) end },
  { "Hit", function() return make(3, function(i) if i <= 4 then return 24 - i * 2, 5, 7 - i end end) end },
  { "Power up", function() return make(4, function(i)
      if i <= 16 then return 24 + ({ 0, 4, 7, 12 })[(i - 1) % 4 + 1] + math.floor((i - 1) / 4) * 2, 1, 5 end end) end },
  { "Blip", function() return make(5, function(i) if i <= 2 then return 40, 0, 6 end end) end },
  { "Random", function()
      local w, speed = math.random(0, 5), math.random(2, 10)
      local base, dir = math.random(10, 50), math.random(-3, 3)
      local len = math.random(3, 14)
      return make(speed, function(i)
        if i <= len then return base + dir * i + math.random(-2, 2), w, math.max(1, 7 - math.floor(i * 7 / len)),
          math.random() < 0.15 and math.random(1, 5) or 0 end
      end)
    end },
}

-- sfx.json: { "sfx": { "0": {...}, "5": {...} } } (only slots that have notes)
function audio.load_bank(dir, json)
  local bank = {}
  local raw = love.filesystem.getInfo(dir .. "/sfx.json") and love.filesystem.read(dir .. "/sfx.json")
  local t = raw and json.decode(raw)
  for k, def in pairs((t and t.sfx) or {}) do
    local n = tonumber(k)
    if n and def.notes then
      local full = audio.empty()
      full.speed = def.speed or 16
      for i = 1, audio.NOTES do
        local src = def.notes[i]
        if src then full.notes[i] = { src[1] or 24, src[2] or 0, src[3] or 0, src[4] or 0 } end
      end
      bank[n] = full
    end
  end
  return bank
end

function audio.save_bank(dir, json, bank)
  local out = {}
  for n, def in pairs(bank) do
    if audio.length(def) > 0 then out[tostring(n)] = def end
  end
  love.filesystem.write(dir .. "/sfx.json", json.encode({ sfx = out }))
end

return audio
