-- Kotatsu default palette: 32 colours.
-- 0-15 match PICO-8 / Picotron, so colour numbers you already know still work
-- (8 = red, 12 = blue, 7 = white...). 16-31 add darker and warmer shades.

local hex = {
  -- 0-15
  "000000", "1d2b53", "7e2553", "008751", "ab5236", "5f574f", "c2c3c7", "fff1e8",
  "ff004d", "ffa300", "ffec27", "00e436", "29adff", "83769c", "ff77a8", "ffccaa",
  -- 16-31
  "291814", "111d35", "422136", "125359", "742f29", "49333b", "a28879", "f3ef7d",
  "be1250", "ff6c24", "a8e72e", "00b543", "065ab5", "754665", "ff6e59", "ff9d81",
}

local palette = { size = #hex, rgb = {} }

for i, h in ipairs(hex) do
  palette.rgb[i - 1] = {
    tonumber(h:sub(1, 2), 16) / 255,
    tonumber(h:sub(3, 4), 16) / 255,
    tonumber(h:sub(5, 6), 16) / 255,
    1,
  }
end

palette.DEFAULT = {}
for i, h in ipairs(hex) do palette.DEFAULT[i] = h end

-- use a project's own colours (a list of 32 "rrggbb"), or the default ones when colors is nil
function palette.apply(colors)
  for i = 1, palette.size do
    local h = (colors and colors[i]) or hex[i]
    local c = palette.rgb[i - 1]
    c[1], c[2], c[3] = tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
  end
end

-- colour presets: every colour number still works, it just looks different. Each of the 32 default
-- colours becomes the preset colour closest in brightness (Game Boy, 1-bit) or in look (the others).
local function lum(h)
  local r, g, b = tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)
  return 0.299 * r + 0.587 * g + 0.114 * b
end
local function by_brightness(shades)
  local out = {}
  for i, h in ipairs(hex) do
    local l = lum(h) / 255
    out[i] = shades[math.max(1, math.min(#shades, math.floor(l * #shades) + 1))]
  end
  return out
end
palette.PRESETS = {
  { id = "kotatsu", name = "Kotatsu", about = "32 colours (0-15 are PICO-8's)" },
  { id = "gameboy", name = "Game Boy", about = "4 greens, like the 1989 Game Boy",
    colors = by_brightness({ "0f380f", "306230", "8bac0f", "9bbc0f" }) },
  { id = "pocket", name = "Pocket", about = "4 greys, like the Game Boy Pocket",
    colors = by_brightness({ "181818", "4a5138", "8c926b", "c5caa4" }) },
  { id = "mono", name = "1-bit", about = "black and white only",
    colors = by_brightness({ "000000", "ffffff" }) },
  { id = "night", name = "Midnight", about = "8 cool blues and purples",
    colors = by_brightness({ "0d0b1e", "1c1b3a", "2f2d5e", "4b3f86", "6c63b5", "8f8fd8", "b9c3f0", "e8f0ff" }) },
}

function palette.preset(id)
  for _, p in ipairs(palette.PRESETS) do
    if p.id == id then return p.colors end         -- (nil for Kotatsu: the default colours)
  end
end

function palette.hex(i)
  local c = palette.rgb[i]
  return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function palette.color(i)
  i = math.floor(tonumber(i) or 0) % palette.size
  return palette.rgb[i]
end

return palette
