-- A tiny ZIP writer (files are stored, not compressed). Enough to build .love files.
local bit = require("bit")
local zip = {}

local crc_table = {}
for i = 0, 255 do
  local c = i
  for _ = 1, 8 do
    if bit.band(c, 1) == 1 then c = bit.bxor(0xEDB88320, bit.rshift(c, 1)) else c = bit.rshift(c, 1) end
  end
  crc_table[i] = c
end

function zip.crc32(s)
  local c = 0xFFFFFFFF
  for i = 1, #s do
    c = bit.bxor(crc_table[bit.band(bit.bxor(c, s:byte(i)), 0xFF)], bit.rshift(c, 8))
  end
  c = bit.bxor(c, 0xFFFFFFFF)
  if c < 0 then c = c + 4294967296 end
  return c
end

local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function u32(n)
  return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end

-- files: list of { name = "path/in/zip.lua", data = "contents" }
function zip.build(files)
  local out, central, offset = {}, {}, 0
  for _, f in ipairs(files) do
    local crc, size = zip.crc32(f.data), #f.data
    local header = "PK\3\4" .. u16(10) .. u16(0) .. u16(0) .. u16(0) .. u16(0x21) .. u32(crc) ..
                   u32(size) .. u32(size) .. u16(#f.name) .. u16(0) .. f.name
    out[#out + 1] = header
    out[#out + 1] = f.data
    central[#central + 1] = "PK\1\2" .. u16(20) .. u16(10) .. u16(0) .. u16(0) .. u16(0) .. u16(0x21) ..
                            u32(crc) .. u32(size) .. u32(size) .. u16(#f.name) .. u16(0) .. u16(0) .. u16(0) ..
                            u16(0) .. u32(0) .. u32(offset) .. f.name
    offset = offset + #header + size
  end
  local cd = table.concat(central)
  out[#out + 1] = cd
  out[#out + 1] = "PK\5\6" .. u16(0) .. u16(0) .. u16(#files) .. u16(#files) .. u32(#cd) .. u32(offset) .. u16(0)
  return table.concat(out)
end

return zip
