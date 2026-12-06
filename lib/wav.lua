-- Turn LÖVE SoundData into a .wav file (16-bit, uncompressed), so sounds can be used in other tools too.
local ffi = require("ffi")

local wav = {}

function wav.encode(data)
  local bits, channels, rate = data:getBitDepth(), data:getChannelCount(), data:getSampleRate()
  local pcm
  if bits == 16 then
    pcm = ffi.string(data:getFFIPointer(), data:getSize())     -- already the right shape
  else
    -- (8-bit sound: turn each sample into 16-bit)
    local n = data:getSampleCount() * channels
    local out = ffi.new("int16_t[?]", n)
    for i = 0, n - 1 do
      local s = data:getSample(i)
      out[i] = math.floor(math.max(-1, math.min(1, s)) * 32767 + 0.5)
    end
    pcm, bits = ffi.string(out, n * 2), 16
  end
  local block = channels * bits / 8
  local header = love.data.pack("string", "<c4I4c4c4I4I2I2I4I4I2I2c4I4",
    "RIFF", 36 + #pcm, "WAVE", "fmt ", 16, 1, channels, rate, rate * block, block, bits, "data", #pcm)
  return header .. pcm
end

return wav
