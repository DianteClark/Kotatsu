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

function palette.hex(i)
  local c = palette.rgb[i]
  return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function palette.color(i)
  i = math.floor(tonumber(i) or 0) % palette.size
  return palette.rgb[i]
end

return palette
