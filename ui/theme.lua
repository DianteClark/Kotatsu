-- Kotatsu's look: warm, dark, cozy. Change colours here and the whole app follows.
local theme = {}

local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255,
           tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end
theme.hex = hex

theme.c = {
  bg        = hex("1e1a24"),   -- window background
  panel     = hex("29232f"),   -- panels and bars
  panel2    = hex("332b3a"),   -- raised things
  line      = hex("43394b"),   -- borders
  text      = hex("f4e9d8"),   -- main text (warm cream)
  dim       = hex("a89cae"),   -- secondary text
  faint     = hex("6f6577"),
  accent    = hex("ff9e5e"),   -- heater glow orange
  accent2   = hex("ffcf8a"),
  good      = hex("8ed081"),
  bad       = hex("ff6b6b"),
  hover     = hex("3d3446"),
  press     = hex("4a3f55"),
  -- code colours
  kw        = hex("ff9e5e"),
  str       = hex("a8d982"),
  num       = hex("ffcf8a"),
  com       = hex("7d7287"),
  fn        = hex("8ec9ff"),
  op        = hex("d9c7e6"),
}

local cache = {}
local files = {
  sans = "assets/fonts/DejaVuSans.ttf",
  bold = "assets/fonts/DejaVuSans-Bold.ttf",
  mono = "assets/fonts/DejaVuSansMono.ttf",
}

function theme.font(kind, size)
  local key = kind .. size
  if not cache[key] then
    cache[key] = love.graphics.newFont(files[kind], size)
  end
  return cache[key]
end

function theme.set(color, alpha)
  local c = theme.c[color] or color
  love.graphics.setColor(c[1], c[2], c[3], alpha or c[4] or 1)
end

-- shorten text with "…" so it fits in `width` pixels (for names in small boxes)
function theme.fit(text, font, width)
  text = tostring(text)
  if font:getWidth(text) <= width then return text end
  local utf8 = require("utf8")
  local n = utf8.len(text) or #text
  while n > 0 do
    local cut = text:sub(1, (utf8.offset(text, n + 1) or (#text + 1)) - 1) .. "…"
    if font:getWidth(cut) <= width then return cut end
    n = n - 1
  end
  return "…"
end

return theme
