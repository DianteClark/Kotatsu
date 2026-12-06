-- the synth must turn notes into real (non-silent) audio, and silence into nothing
local audio = require("runtime.audio")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

check("empty sfx has no length", audio.length(audio.empty()) == 0)
for _, p in ipairs(audio.PRESETS) do
  local def = p[2]()
  local data = audio.render(def)
  local peak = 0
  for i = 0, data:getSampleCount() - 1, 7 do peak = math.max(peak, math.abs(data:getSample(i))) end
  check("preset " .. p[1] .. " makes sound", peak > 0.05 and peak <= 1)
end
check("C4 is about 261.6 Hz", math.abs(audio.freq(24) - 261.6) < 0.5)
check("note names", audio.note_name(24) == "C4" and audio.note_name(33) == "A4")
local music = require("runtime.music")
local m = music.empty()
m.patterns[0] = { { s = 0, p = 24, l = 4, i = 1 }, { s = 4, p = 12, l = 4, i = 2 }, { s = 8, p = 30, l = 1, i = 5 },
                  { s = 12, p = 30, l = 1, i = 6 }, { s = 14, p = 30, l = 1, i = 7 }, { s = 16, p = 36, l = 8, i = 3 },
                  { s = 24, p = 40, l = 2, i = 4 } }
local data = music.render(m, { 0, 0 })
local peak = 0
for i = 0, data:getSampleCount() - 1, 11 do peak = math.max(peak, math.abs(data:getSample(i))) end
check("music renders sound", peak > 0.05 and peak <= 1)
check("two patterns are twice as long", math.abs(data:getDuration() - 2 * 32 * music.step_seconds(m)) < 0.01)
check("song_from starts at the asked pattern", music.song_from({ song = { 0, 1, 2 } }, 1)[1] == 1)
-- the Sound lab
local jump = audio.PRESETS[1][2]()
local up = audio.transpose(jump, 12)
check("lab: higher by an octave", up.notes[1][1] == math.min(63, jump.notes[1][1] + 12) and jump.notes[1][1] ~= up.notes[1][1])
check("lab: stays in range", audio.transpose(jump, 200).notes[1][1] == 63)
local rev = audio.reverse(jump)
local len = audio.length(jump)
check("lab: reverse", rev.notes[1][1] == jump.notes[len][1] and rev.notes[len][1] == jump.notes[1][1] and audio.length(rev) == len)
check("lab: softer, never silent", audio.loudness(jump, -10).notes[1][3] == 1 and audio.loudness(jump, 10).notes[1][3] == 7)
local same = true
for _ = 1, 10 do
  local mutated = audio.mutate(jump)
  if audio.length(mutated) ~= len then same = false end
end
check("lab: mutate keeps the shape", same)
local differ = false
for _ = 1, 10 do if audio.PRESETS[2][2]().notes[1][1] ~= audio.PRESETS[2][2]().notes[1][1] then differ = true end end
check("lab: a new variation each time", differ)
return passed, failed
