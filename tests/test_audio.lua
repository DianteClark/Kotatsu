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
return passed, failed
