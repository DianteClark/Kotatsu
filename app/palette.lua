-- The command palette (Ctrl+Shift+P, like VS Code).
--
-- Type a few letters of what you want ("exp lov" finds "Export .love file"), use Up/Down, press Enter.
-- Extra tricks:
--   :42      jump to line 42 of the code
--   @        list the functions in main.lua and jump to one

local ui = require("ui.ui")
local theme = require("ui.theme")

local palette = {}

-- does `query` fit inside `text` in order? ("svsp" fits "Save sprites")
-- returns a score (higher is better) or nil when it doesn't fit at all
function palette.match(query, text)
  query, text = query:lower():gsub("%s+", ""), text:lower()
  if query == "" then return 0 end
  local score, pos, last = 0, 1, 0
  for i = 1, #query do
    local c = query:sub(i, i)
    local at = text:find(c, pos, true)
    if not at then return nil end
    if at == last + 1 then score = score + 3 end                      -- letters next to each other
    if at == 1 or text:sub(at - 1, at - 1):find("[%s%._%-]") then  -- start of a word
      score = score + 5
    end
    score = score - (at - pos) * 0.1                                -- small gaps are better
    last, pos = at, at + 1
  end
  return score - #text * 0.01
end

-- every function in the code: { { name = "_update", line = 12 }, ... }
function palette.functions(lines)
  local out = {}
  for i, l in ipairs(lines) do
    local name = l:match("^%s*function%s+([%w_%.:]+)%s*%(") or l:match("^%s*local%s+function%s+([%w_]+)%s*%(")
      or l:match("^%s*([%w_%.]+)%s*=%s*function%s*%(")
    if name then out[#out + 1] = { name = name, line = i } end
  end
  return out
end

-- filter a list of commands ({ label = ..., hint = ..., run = fn }) by the query, best first
function palette.filter(commands, query)
  local res = {}
  for i, c in ipairs(commands) do
    local s = palette.match(query, c.label)
    if s then res[#res + 1] = { cmd = c, score = s, order = i } end
  end
  table.sort(res, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return a.order < b.order
  end)
  local out = {}
  for i, r in ipairs(res) do out[i] = r.cmd end
  return out
end

-- get_code() gives the code editor that's open right now
function palette.new(get_commands, get_code, search)
  return setmetatable({ get_commands = get_commands, get_code = get_code, search = search, open = false },
                      { __index = palette })
end

function palette:show(prefix)
  self.open = true
  self.box = { text = prefix or "" }
  self.sel = 1
  ui.focus = self.box
end

function palette:close()
  self.open = false
  if ui.focus == self.box then ui.focus = nil end
end

-- what to list for the current text
function palette:results()
  local q = self.box.text
  local code = self.get_code()
  local line = q:match("^:%s*(%d*)$")
  if line then
    local n = tonumber(line)
    local total = #code.lines
    return { { label = n and ("Go to line %d"):format(math.min(n, total)) or ("Type a line number (1-%d)"):format(total),
               hint = "Code", run = n and function(ws) ws:set_tab("code"); code:goto_line(n) end } }
  end
  if q:sub(1, 1) == "#" and self.search then
    local found = self.search(q:sub(2))
    if q == "#" then return { { label = "Type some text to find it in every script", hint = "" } } end
    if #found == 0 then return { { label = "Not found in any script", hint = "" } } end
    return found
  end
  if q:sub(1, 1) == "@" then
    local list = {}
    for _, f in ipairs(palette.functions(code.lines)) do
      list[#list + 1] = { label = f.name, hint = "line " .. f.line,
                          run = function(ws) ws:set_tab("code"); code:goto_line(f.line) end }
    end
    if #list == 0 then return { { label = "No functions in " .. (code.name or "this script") .. " yet", hint = "" } } end
    return palette.filter(list, q:sub(2))
  end
  return palette.filter(self.get_commands(), q)
end

local MAX_SHOWN = 12

-- returns true when the palette used the key
function palette:keypressed(key, ws)
  if not self.open then return false end
  local list = self:results()
  if key == "escape" then self:close(); return true end
  if key == "down" then self.sel = self.sel % math.max(1, #list) + 1; return true end
  if key == "up" then self.sel = (self.sel - 2) % math.max(1, #list) + 1; return true end
  if key == "return" or key == "kpenter" then
    local c = list[self.sel]
    if c and c.run then
      self:close()
      c.run(ws)
    end
    return true
  end
  if key == "backspace" then
    local utf8 = require("utf8")
    local off = utf8.offset(self.box.text, -1)
    if off then self.box.text = self.box.text:sub(1, off - 1) end
    return true
  end
  return true -- everything else is swallowed while the palette is open (letters arrive as text input)
end

function palette:draw(W, H, ws)
  if not self.open then return end
  ui.focus = self.box
  if self.box.text ~= self.last_text then self.sel, self.last_text = 1, self.box.text end
  local list = self:results()
  if self.sel > #list then self.sel = math.max(1, #list) end
  local pw = math.min(620, W - 40)
  local x, y = math.floor((W - pw) / 2), 70
  local rowh = 32
  local shown = math.min(#list, MAX_SHOWN)
  local first = math.max(1, math.min(self.sel - MAX_SHOWN + 1, #list - MAX_SHOWN + 1))
  local ph = 56 + math.max(1, shown) * rowh + 34
  ui.rect(theme.hex("000000", 0.35), 0, 0, W, H)
  ui.rect("panel", x, y, pw, ph, 10)
  ui.border("accent", x, y, pw, ph, 10)
  ui.textbox(self.box, x + 10, y + 10, pw - 20, 36, "Type a command...   ( :42 line,  @ functions,  # search all scripts )")
  local f, fs = theme.font("sans", 15), theme.font("sans", 12)
  if #list == 0 then
    ui.text("Nothing matches. Try fewer letters.", x + 20, y + 62, "faint", f)
  end
  for i = first, math.min(#list, first + MAX_SHOWN - 1) do
    local c = list[i]
    local ry = y + 52 + (i - first) * rowh
    local hover = ui.inside(x + 6, ry, pw - 12, rowh)
    if i == self.sel or hover then ui.rect(i == self.sel and "hover" or "panel2", x + 6, ry, pw - 12, rowh, 6) end
    if hover then ui.hand = true end
    ui.text(c.label, x + 18, ry + 7, c.run and "text" or "faint", f)
    if c.hint then ui.text(c.hint, x + 18, ry + 9, "faint", fs, "right", pw - 40) end
    if hover and c.run and ui.clicked(x + 6, ry, pw - 12, rowh) then
      self:close()
      c.run(ws)
      return
    end
  end
  ui.text("Up/Down to pick  ·  Enter to run  ·  Esc to close", x + 18, y + ph - 26, "faint", fs)
  -- a click outside closes it
  if ui.pressed and not ui.consumed and not ui.inside(x, y, pw, ph) then
    ui.consumed = true
    self:close()
  end
end

return palette
