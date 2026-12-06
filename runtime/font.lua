-- Kotatsu's game fonts.
--
--   "default": Monogram (clean and readable, real lowercase), 6px per letter, 11px per line
--   "small"  : Kotatsu's original 3x5 font (tiny, PICO-8-like), 4px wide, 6px per line
--
-- Games switch with font("small") / font("default").

-- the small font: each glyph is 15 characters, 5 rows of 3 pixels, "1" = filled.

local G = {
  A = "111101111101101", B = "111101110101111", C = "111100100100111", D = "110101101101110",
  E = "111100110100111", F = "111100110100100", G = "111100101101111", H = "101101111101101",
  I = "111010010010111", J = "111010010010110", K = "101101110101101", L = "100100100100111",
  M = "111111101101101", N = "110101101101101", O = "111101101101111", P = "111101111100100",
  Q = "010101101110011", R = "111101110101101", S = "011100111001110", T = "111010010010010",
  U = "101101101101011", V = "101101101111010", W = "101101101111111", X = "101101010101101",
  Y = "101101111001111", Z = "111001010100111",
  ["0"] = "111101101101111", ["1"] = "110010010010111", ["2"] = "111001111100111",
  ["3"] = "111001011001111", ["4"] = "101101111001001", ["5"] = "111100111001111",
  ["6"] = "100100111101111", ["7"] = "111001001001001", ["8"] = "111101111101111",
  ["9"] = "111101111001001",
  [" "] = "000000000000000", ["!"] = "010010010000010", ['"'] = "101101000000000",
  ["#"] = "101111101111101", ["$"] = "011110010011110", ["%"] = "101001010100101",
  ["&"] = "010101010101011", ["'"] = "010010000000000", ["("] = "001010010010001",
  [")"] = "100010010010100", ["*"] = "000101010101000", ["+"] = "000010111010000",
  [","] = "000000000010100", ["-"] = "000000111000000", ["."] = "000000000000010",
  ["/"] = "001001010100100", [":"] = "000010000010000", [";"] = "000010000010100",
  ["<"] = "001010100010001", ["="] = "000111000111000", [">"] = "100010001010100",
  ["?"] = "111001011000010", ["@"] = "010101111100011", ["["] = "011010010010011",
  ["\\"] = "100100010001001", ["]"] = "110010010010110", ["^"] = "010101000000000",
  ["_"] = "000000000000111", ["`"] = "100010000000000", ["{"] = "011010110010011",
  ["|"] = "010010010010010", ["}"] = "110010011010110", ["~"] = "000011110000000",
}

local font = {}

font.info = {
  default = { w = 6, h = 11 },
  small = { w = 4, h = 6 },
}

local function chars()
  local list = {}
  for code = 32, 126 do list[#list + 1] = string.char(code) end
  return list
end

-- turns a list of glyphs into a LÖVE ImageFont. Glyphs are white so print() can tint them.
local function make(list, gw, gh, extra, pixel_on)
  local w = 1 + #list * (gw + 1)
  local data = love.image.newImageData(w, gh)
  local x = 0
  for _, ch in ipairs(list) do
    for y = 0, gh - 1 do data:setPixel(x, y, 1, 0, 1, 1) end      -- separator column
    for row = 0, gh - 1 do
      for col = 0, gw - 1 do
        if pixel_on(ch, row, col) then data:setPixel(x + 1 + col, row, 1, 1, 1, 1) end
      end
    end
    x = x + gw + 1
  end
  for y = 0, gh - 1 do data:setPixel(x, y, 1, 0, 1, 1) end
  local f = love.graphics.newImageFont(data, table.concat(list), extra)
  f:setFilter("nearest", "nearest")
  return f
end

function font.build_small()
  local f = make(chars(), 3, 5, 1, function(ch, row, col)
    local g = G[ch] or G[ch:upper()] or G["?"]
    return g:sub(row * 3 + col + 1, row * 3 + col + 1) == "1"
  end)
  f:setLineHeight(6 / 5)
  return f
end

function font.build_default()
  local mono = require("runtime.fonts.monogram")
  local f = make(chars(), 5, 9, 1, function(ch, row, col)
    local bits = (mono[ch:byte()] or mono[63])[row + 1]
    return math.floor(bits / 2 ^ col) % 2 == 1
  end)
  f:setLineHeight(11 / 9)
  return f
end

-- kept for older code: the default font
function font.build() return font.build_default() end

return font
