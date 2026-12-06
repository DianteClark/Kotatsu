-- Kotatsu's look: colours and fonts. Change colours here and the whole app follows.
local theme = {}

local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255,
           tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end
theme.hex = hex

-- Every theme names the same colours. Pick one on the home screen (or "Theme" in the command palette).
--   bg panel panel2 line   backgrounds, from the back to the front, and borders
--   text dim faint         text, from loud to quiet
--   accent accent2         the warm glow (buttons, highlights) and its lighter friend
--   good bad               happy green, oops red
--   hover press            under the mouse / being clicked
--   deep                   behind the game and the map (darkest)
--   curline                the line your cursor is on in the code
--   on_accent              text on accent buttons
--   errbg                  the "oops" box behind error messages
--   kw str num com fn op   code colours: keywords, "strings", numbers, -- comments, functions, + - = ( )
--   decl var api const     more code colours (themes without them borrow kw / text / fn / num):
--                          local and function, your variables, Kotatsu's own commands, true false nil
theme.THEMES = {
  { id = "kotatsu", name = "Kotatsu", c = {
    bg = "1e1a24", panel = "29232f", panel2 = "332b3a", line = "43394b", text = "f4e9d8", dim = "a89cae",
    faint = "6f6577", accent = "ff9e5e", accent2 = "ffcf8a", good = "8ed081", bad = "ff6b6b", hover = "3d3446",
    press = "4a3f55", deep = "16131a", curline = "2a2431", on_accent = "2a1d14", errbg = "2b1d24",
    kw = "ff8f5a", decl = "f78fd8", const = "c39bff", str = "b7ec7a", num = "ffd36b", com = "857a90",
    fn = "7fd4ff", api = "5ee6c4", var = "eadff5", op = "d9c7e6" } },
  { id = "vivid", name = "Vivid", c = {
    bg = "1e1e1e", panel = "252526", panel2 = "2d2d30", line = "3e3e42", text = "d4d4d4", dim = "a0a0a0",
    faint = "6e6e6e", accent = "3794ff", accent2 = "75beff", good = "89d185", bad = "f48771", hover = "37373d",
    press = "45454b", deep = "181818", curline = "282828", on_accent = "ffffff", errbg = "3a1d1d",
    kw = "c586c0", decl = "569cd6", str = "ce9178", num = "b5cea8", com = "6a9955", fn = "dcdcaa", op = "d4d4d4",
    var = "9cdcfe", api = "4ec9b0", const = "569cd6" } },
  { id = "matcha", name = "Matcha", c = {
    bg = "1a211c", panel = "222b25", panel2 = "2b362e", line = "3a473d", text = "e8f0e0", dim = "a3b3a0",
    faint = "6b7a68", accent = "9ccf6a", accent2 = "d8e8a0", good = "9ccf6a", bad = "ff7b72", hover = "324036",
    press = "3d4d41", deep = "141a16", curline = "25302a", on_accent = "17220f", errbg = "2e1f22",
    kw = "9ccf6a", str = "e8c98a", num = "f2b880", com = "6f8070", fn = "8ecfd0", op = "cfd8c8" } },
  { id = "midnight", name = "Midnight", c = {
    bg = "161b26", panel = "1d2433", panel2 = "252e40", line = "343f56", text = "e6ecf8", dim = "9ba7c0",
    faint = "627090", accent = "7aa2ff", accent2 = "b4c8ff", good = "8fd694", bad = "ff7a8a", hover = "2b3549",
    press = "354259", deep = "10141c", curline = "1f2738", on_accent = "0e1530", errbg = "2e1d26",
    kw = "c792ea", str = "c3e88d", num = "f78c6c", com = "637090", fn = "82aaff", op = "89ddff" } },
  { id = "sakura", name = "Sakura", c = {
    bg = "241a20", panel = "2e2129", panel2 = "392932", line = "4b3642", text = "fbe9ef", dim = "c2a3b1",
    faint = "806470", accent = "ff8fb1", accent2 = "ffc4d6", good = "a8dd8c", bad = "ff6b6b", hover = "43303b",
    press = "503947", deep = "1a1217", curline = "33252e", on_accent = "2a1420", errbg = "3a1e26",
    kw = "ff8fb1", str = "b8e0a0", num = "ffd29a", com = "8a6a78", fn = "9fd0ff", op = "e6cbd6" } },
  { id = "paper", name = "Paper", light = true, c = {
    bg = "f6f0e6", panel = "ebe3d6", panel2 = "e0d6c6", line = "cbbfac", text = "3a2f28", dim = "6e6157",
    faint = "9d9085", accent = "d9733b", accent2 = "b05a28", good = "3f8f3a", bad = "c8403c", hover = "ddd2c0",
    press = "d2c5b0", deep = "ddd4c4", curline = "efe7da", on_accent = "fffaf3", errbg = "fbe6e1",
    kw = "c0531f", str = "4f8a2e", num = "a0631a", com = "9a8e82", fn = "2f6fb0", op = "6a5470" } },
  { id = "clear", name = "Colour-blind friendly", c = {
    bg = "1b1d24", panel = "232631", panel2 = "2c303d", line = "40455a", text = "eef0f6", dim = "a9afc2",
    faint = "6f758c", accent = "ffb000", accent2 = "ffd166", good = "4ea8ff", bad = "ff8c1a", hover = "343949",
    press = "3f4558", deep = "14161c", curline = "252935", on_accent = "1b1300", errbg = "33240f",
    kw = "ffb000", decl = "ff8c1a", const = "c7a0ff", str = "7cc4ff", num = "ffd166", com = "8a90a6",
    fn = "4ea8ff", api = "a6e1ff", var = "eef0f6", op = "d6dae6" } },
  { id = "contrast", name = "High contrast", c = {
    bg = "000000", panel = "0f0f0f", panel2 = "1c1c1c", line = "6a6a6a", text = "ffffff", dim = "d8d8d8",
    faint = "a8a8a8", accent = "ffb000", accent2 = "ffd24d", good = "5fff5f", bad = "ff6060", hover = "2c2c2c",
    press = "3c3c3c", deep = "000000", curline = "1e1e1e", on_accent = "000000", errbg = "300a0a",
    kw = "ffb000", str = "7dff7d", num = "ffd24d", com = "b0b0b0", fn = "6fc3ff", op = "ffffff" } },
}

theme.c = {}
theme.current = "kotatsu"
theme.THEMES_BY_ID = {}
for _, t in ipairs(theme.THEMES) do theme.THEMES_BY_ID[t.id] = t end

-- switch the whole app to another theme (colours change in place, so everything follows at once)
function theme.apply(id)
  local t = theme.THEMES[1]
  for _, th in ipairs(theme.THEMES) do if th.id == id then t = th end end
  local cols = {}
  for k, v in pairs(t.c) do cols[k] = v end
  -- (the extra code colours: a theme without them uses its nearest ones)
  local borrow = { decl = "kw", var = "text", api = "fn", const = "num" }
  for k, from in pairs(borrow) do cols[k] = cols[k] or cols[from] end
  for k, v in pairs(cols) do
    local c = hex(v)
    -- change the colour tables in place, so anything holding on to one sees the new colour too
    if theme.c[k] then for i = 1, 4 do theme.c[k][i] = c[i] end else theme.c[k] = c end
  end
  theme.current, theme.light = t.id, t.light or false
  return t
end
theme.apply("kotatsu")

-- UI size: 1 = normal. The window must still fit at least 960x560 "UI units", so on a small window
-- a big setting gets limited (it goes back up when the window is bigger).
theme.ui_size = 1
function theme.apply_ui_size(window_w, window_h)
  local ui = require("ui.ui")
  local s = math.max(0.75, math.min(theme.ui_size, window_w / 960, window_h / 560))
  s = math.floor(s * 20 + 0.001) / 20   -- (round down, so the window always keeps its minimum room)
  if s ~= ui.scale then ui.scale, theme.dpi = s, s end
end

function theme.set_ui_size(size)
  theme.ui_size = math.max(0.75, math.min(2, size))
  local projects = require("app.projects")
  local st = projects.settings()
  st.ui_size = theme.ui_size
  projects.save_settings(st)
end

-- pick a theme and remember it for next time
function theme.choose(id)
  theme.apply(id)
  local projects = require("app.projects")
  local s = projects.settings()
  s.theme = id
  projects.save_settings(s)
end

-- a theme colour see-through: theme.a("accent", 0.25)
function theme.a(name, alpha)
  local c = theme.c[name]
  return { c[1], c[2], c[3], alpha }
end

local cache = {}
local files = {
  sans = "assets/fonts/DejaVuSans.ttf",
  bold = "assets/fonts/DejaVuSans-Bold.ttf",
  mono = "assets/fonts/DejaVuSansMono.ttf",
}

-- "readable text": Atkinson Hyperlegible, made by the Braille Institute so letters are hard to mix up
-- (l, I and 1; O and 0). Symbols it doesn't have come from DejaVu.
local readable_files = {
  sans = "assets/fonts/AtkinsonHyperlegible-Regular.ttf",
  bold = "assets/fonts/AtkinsonHyperlegible-Bold.ttf",
  mono = "assets/fonts/AtkinsonHyperlegibleMono-Regular.ttf",
}
theme.readable = false

-- fonts are made at the real pixel size for the current UI size, so text stays crisp when it's scaled
theme.dpi = 1
function theme.font(kind, size)
  local key = kind .. size .. "@" .. theme.dpi .. (theme.readable and "r" or "")
  if not cache[key] then
    local f = love.graphics.newFont(files[kind], size, "normal", theme.dpi)
    if theme.readable and readable_files[kind] then
      local nice = love.graphics.newFont(readable_files[kind], size, "normal", theme.dpi)
      nice:setFallbacks(f)
      f = nice
    end
    cache[key] = f
  end
  return cache[key]
end

function theme.set_readable(on)
  theme.readable = on and true or false
  local projects = require("app.projects")
  local st = projects.settings()
  st.readable = theme.readable
  projects.save_settings(st)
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
