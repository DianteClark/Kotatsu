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
return passed, failed
