-- Kotatsu music: patterns of notes (a piano roll) arranged into a song, played by built-in instruments.
--
-- music.json:
--   { "bpm": 110,
--     "patterns": { "0": [ { "s": 0, "p": 24, "l": 2, "i": 1 }, ... ] },   s = step 0-31, p = pitch 0-63,
--     "song": [0, 0, 1, 2],                                              l = length in steps, i = instrument
--     "loop": 2,                       optional: after the end, go back to the 2nd song slot (so slot 1 is an intro)
--     "mix": { "2": 0.5 } }            optional: volume per instrument (1 = normal)
-- Each pattern is 32 steps; 4 steps make one beat.

local audio = require("runtime.audio")
local music = {}

music.STEPS = 32
music.PATTERNS = 16
local RATE = audio.RATE
local TAU = math.pi * 2

-- instruments: wave shape + how fast the sound fades
music.INSTRUMENTS = {
  { name = "Lead", color = 12, wave = 3, attack = 0.005, decay = 0.25, sustain = 0.6, vol = 0.22 },
  { name = "Bass", color = 9, wave = 1, attack = 0.005, decay = 0.2, sustain = 0.8, vol = 0.35 },
  { name = "Pad", color = 13, wave = 0, attack = 0.08, decay = 0.6, sustain = 0.7, vol = 0.22 },
  { name = "Pluck", color = 11, wave = 2, attack = 0.002, decay = 0.12, sustain = 0.0, vol = 0.22 },
  { name = "Kick", color = 8, drum = "kick", vol = 0.6 },
  { name = "Snare", color = 15, drum = "snare", vol = 0.35 },
  { name = "Hat", color = 6, drum = "hat", vol = 0.18 },
}

function music.empty()
  local patterns = {}
  for n = 0, music.PATTERNS - 1 do patterns[n] = {} end
  return { bpm = 110, patterns = patterns, song = { 0 } }
end

function music.step_seconds(m) return 60 / (m.bpm or 110) / 4 end

local function osc(w, phase, noise_state)
  local t = phase % 1
  if w == 0 then return math.sin(phase * TAU)
  elseif w == 1 then return 1 - 4 * math.abs(t - 0.5)
  elseif w == 2 then return 2 * t - 1
  elseif w == 3 then return t < 0.5 and 0.6 or -0.6
  else return math.random() * 2 - 1 end
end

-- add one note into the buffer (a Lua array of floats)
local function add_note(buf, start, note, step_len, mix)
  local inst = music.INSTRUMENTS[note.i] or music.INSTRUMENTS[1]
  local level = (mix and mix[note.i]) or 1
  local freq = audio.freq(note.p)
  local held = note.l * step_len
  if inst.drum then
    local len = math.floor(RATE * (inst.drum == "kick" and 0.25 or inst.drum == "snare" and 0.18 or 0.05))
    local phase = 0
    for k = 0, len - 1 do
      local t = k / RATE
      local env = 1 - k / len
      local v
      if inst.drum == "kick" then
        phase = phase + (120 * math.exp(-t * 18) + 45) / RATE
        v = math.sin(phase * TAU) * env * env
      elseif inst.drum == "snare" then
        phase = phase + 190 / RATE
        v = ((math.random() * 2 - 1) * 0.7 + math.sin(phase * TAU) * 0.3) * env * env
      else
        v = (math.random() * 2 - 1) * env * env * env
      end
      local i = start + k
      if i <= #buf then buf[i] = buf[i] + v * inst.vol * level end
    end
    return
  end
  local release = 0.06
  local len = math.floor(RATE * (held + release))
  local phase = 0
  for k = 0, len - 1 do
    local t = k / RATE
    local env
    if t < inst.attack then env = t / inst.attack
    elseif t < held then
      local d = (t - inst.attack) / inst.decay
      env = inst.sustain + (1 - inst.sustain) * math.max(0, 1 - d)
    else
      local s_at_release = inst.sustain + (1 - inst.sustain) * math.max(0, 1 - (held - inst.attack) / inst.decay)
      env = s_at_release * math.max(0, 1 - (t - held) / release)
    end
    phase = phase + freq / RATE
    local i = start + k
    if i <= #buf then buf[i] = buf[i] + osc(inst.wave, phase) * env * inst.vol * level end
  end
end

-- render a list of pattern numbers back to back into SoundData
function music.render(m, order)
  local step_len = music.step_seconds(m)
  local pat_samples = math.floor(RATE * step_len * music.STEPS)
  local total = math.max(1, pat_samples * #order)
  local buf = {}
  for i = 1, total do buf[i] = 0 end
  for slot, pnum in ipairs(order) do
    local base = (slot - 1) * pat_samples
    for _, note in ipairs(m.patterns[pnum] or {}) do
      add_note(buf, base + math.floor(note.s * step_len * RATE) + 1, note, step_len, m.mix)
    end
  end
  local data = love.sound.newSoundData(total, RATE, 16, 1)
  for i = 1, total do
    local v = buf[i]
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    data:setSample(i - 1, v)
  end
  return data
end

function music.song_from(m, start)
  local order = {}
  local song = m.song or { 0 }
  local first = 1
  for i, p in ipairs(song) do if p == start then first = i; break end end
  for i = first, #song do order[#order + 1] = song[i] end
  if #order == 0 then order = { start or 0 } end
  return order
end

function music.load(dir, json)
  local m = music.empty()
  local raw = love.filesystem.getInfo(dir .. "/music.json") and love.filesystem.read(dir .. "/music.json")
  local t = raw and json.decode(raw)
  if t then
    m.bpm = t.bpm or m.bpm
    for k, notes in pairs(t.patterns or {}) do
      local n = tonumber(k)
      if n then m.patterns[n] = notes end
    end
    if t.song and #t.song > 0 then m.song = t.song end
    m.loop = t.loop
    if t.mix then
      m.mix = {}
      for k, v in pairs(t.mix) do m.mix[tonumber(k)] = v end
    end
  end
  return m
end

function music.save(dir, json, m)
  local pats = {}
  for n, notes in pairs(m.patterns) do
    if #notes > 0 then pats[tostring(n)] = notes end
  end
  local mix
  for i, v in pairs(m.mix or {}) do
    if v ~= 1 then mix = mix or {}; mix[tostring(i)] = v end
  end
  love.filesystem.write(dir .. "/music.json", json.encode({ bpm = m.bpm, patterns = pats, song = m.song,
                                                            loop = m.loop, mix = mix }))
end

-- the parts of a song: the intro (played once) and the part that loops. Without a loop marker the whole
-- song loops. start = the pattern to start from (music(n))
function music.parts(m, start)
  local order = music.song_from(m, start)
  local loop = m.loop
  local song = m.song or { 0 }
  if not loop or loop <= 1 or loop > #song or (start and start ~= song[1]) then return nil, order end
  local intro, rest = {}, {}
  for i = 1, #song do
    if i < loop then intro[#intro + 1] = song[i] else rest[#rest + 1] = song[i] end
  end
  return intro, rest
end

return music
