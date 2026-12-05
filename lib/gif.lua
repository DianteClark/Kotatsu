-- A small animated GIF writer, so Kotatsu can record your game without any other program.
--
-- gif.encode(frames, w, h, palette, delay, scale) -> the .gif file as a string
--   frames   list of strings, one byte per pixel (a palette index), w*h bytes each
--   palette  list of { r, g, b } (0-255), at most 256 colours
--   delay    time per frame in 1/100 s
--   scale    1, 2, 3... (each pixel becomes a scale x scale block)
--
-- GIFs squeeze pictures with "LZW": it remembers runs of colours it has seen before and writes a short
-- number instead of repeating them. That's the loop in lzw() below.

local bit = require("bit")
local band, bor, lshift, rshift = bit.band, bit.bor, bit.lshift, bit.rshift
local char, byte, concat = string.char, string.byte, table.concat

local gif = {}

local function u16(n) return char(band(n, 255), band(rshift(n, 8), 255)) end

-- squeeze one frame's colour indices. pixels: string. min_size: bits per colour (at least 2)
local function lzw(pixels, min_size, out)
  local clear, eoi = lshift(1, min_size), lshift(1, min_size) + 1
  local size, next_code = min_size + 1, eoi + 1
  local dict = {}
  local acc, nbits = 0, 0
  local block = {}

  local function put_byte(b)
    block[#block + 1] = b
    if #block == 255 then
      out[#out + 1] = char(255) .. char(unpack(block))
      block = {}
    end
  end
  local function emit(code)
    acc = bor(acc, lshift(code, nbits))
    nbits = nbits + size
    while nbits >= 8 do
      put_byte(band(acc, 255))
      acc = rshift(acc, 8)
      nbits = nbits - 8
    end
  end

  emit(clear)
  local prefix = byte(pixels, 1)
  for i = 2, #pixels do
    local k = byte(pixels, i)
    local key = prefix * 256 + k
    local code = dict[key]
    if code then
      prefix = code
    else
      emit(prefix)
      -- the reader needs one more bit per code once the codes get this big
      if next_code > lshift(1, size) - 1 and size < 12 then size = size + 1 end
      if next_code < 4096 then
        dict[key] = next_code
        next_code = next_code + 1
      else
        emit(clear)
        dict, size, next_code = {}, min_size + 1, eoi + 1
      end
      prefix = k
    end
  end
  emit(prefix)
  emit(eoi)
  if nbits > 0 then put_byte(band(acc, 255)) end
  if #block > 0 then out[#out + 1] = char(#block) .. char(unpack(block)) end
  out[#out + 1] = char(0)
end

-- make each pixel scale x scale
local function upscale(pixels, w, h, scale)
  if scale == 1 then return pixels end
  local rows = {}
  for y = 0, h - 1 do
    local row = pixels:sub(y * w + 1, y * w + w)
    local wide = row:gsub(".", function(c) return c:rep(scale) end)
    for _ = 1, scale do rows[#rows + 1] = wide end
  end
  return concat(rows)
end

function gif.encode(frames, w, h, palette, delay, scale, progress)
  scale = scale or 1
  local bits = 2
  while lshift(1, bits) < #palette do bits = bits + 1 end
  local W, H = w * scale, h * scale
  local out = { "GIF89a", u16(W), u16(H), char(0x80 + (bits - 1) * 16 + (bits - 1)), char(0), char(0) }
  for i = 1, lshift(1, bits) do
    local c = palette[i] or { 0, 0, 0 }
    out[#out + 1] = char(c[1], c[2], c[3])
  end
  -- loop forever
  out[#out + 1] = "\33\255\11NETSCAPE2.0\3\1\0\0\0"
  for n, f in ipairs(frames) do
    out[#out + 1] = "\33\249\4\0" .. u16(delay) .. "\0\0"
    out[#out + 1] = "\44" .. u16(0) .. u16(0) .. u16(W) .. u16(H) .. "\0"
    out[#out + 1] = char(bits)
    lzw(upscale(f, w, h, scale), bits, out)
    if progress then progress(n / #frames) end
  end
  out[#out + 1] = ";"
  return concat(out)
end

return gif
