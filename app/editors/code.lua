-- The code editor: a small, comfy text editor for main.lua.
--
-- Keys: arrows / Home / End / PgUp / PgDn move (hold Shift to select), Ctrl+A select all,
-- Ctrl+C / X / V copy cut paste, Ctrl+Z / Y undo redo, Ctrl+D duplicate line,
-- Ctrl+/ comment or uncomment, Tab / Shift+Tab indent, Ctrl+S save.
-- Ctrl+F find (Enter / F3 for the next match). Autocomplete pops up as you type: Tab or Enter accepts.
-- Hover over a Kotatsu function name to see what it does.
-- Ctrl+H find and replace. Ctrl+D (with a word selected) also selects the next copy: type to change them all.
-- Ctrl+click (or F12) a name to jump to where it's made. Right-click a line: what does it do?
-- Click the ▾ next to a function / if / for to fold it away. Typos get a red squiggle as you type.

local ui = require("ui.ui")
local theme = require("ui.theme")
local lexer = require("runtime.lexer")
local DOCS = require("app.api_docs")
local tools = require("app.code_tools")

local Code = {}
Code.__index = Code

local INDENT = "  "
local LINE_H = 21
local GUTTER = 58

local API = {}
for w in ([[cls pset line rect rectfill circ circfill print spr sspr map mget mset fget fset btn btnp key
  mouse camera clip color pal palt font text_width time t flr ceil abs sqrt min max mid sgn sin cos atan2 rnd
  srand add del deli count all foreach sub chr ord split tostr tonum store fetch sfx music printh include overlap tile_at flag_at after every cancel tween fade_out fade_in sound stop_sound tile_size map_width map_height screen_width screen_height]]):gmatch("%S+") do
  API[w] = true
end

function Code.new(path)
  local self = setmetatable({ path = path }, Code)
  self:load()
  return self
end

-- file -------------------------------------------------------------------------
function Code:load()
  local text = love.filesystem.read(self.path) or ""
  self:set_text(text)
  local info = love.filesystem.getInfo(self.path)
  self.modtime = info and info.modtime or 0
  self.dirty = false
  self.undo, self.redo = {}, {}
  self.cx, self.cy = 0, 1
  self.ax, self.ay = nil, nil
  self.scroll_y, self.scroll_x = 0, 0
  self.folds, self.multi = {}, nil
  self.check_at = 0
end

function Code:set_text(text)
  self.lines = {}
  for line in (text:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do
    self.lines[#self.lines + 1] = (line:gsub("\t", INDENT))
  end
  if #self.lines == 0 then self.lines = { "" } end
  self:rehighlight()
end

function Code:text() return table.concat(self.lines, "\n") end

function Code:save()
  if not self.dirty then return false end
  love.filesystem.write(self.path, self:text())
  local info = love.filesystem.getInfo(self.path)
  self.modtime = info and info.modtime or 0
  self.dirty = false
  return true
end

-- if the file was changed outside Kotatsu and we have no unsaved edits, reload it
function Code:check_external()
  local info = love.filesystem.getInfo(self.path)
  if info and info.modtime ~= self.modtime then
    if self.dirty then
      self.modtime = info.modtime
      return "conflict"
    end
    local cx, cy, sy = self.cx, self.cy, self.scroll_y
    self:load()
    self.cy = math.min(cy, #self.lines)
    self.cx = math.min(cx, #self.lines[self.cy])
    self.scroll_y = sy
    return "reloaded"
  end
end

-- syntax colours -------------------------------------------------------------------
local DECL = { ["local"] = true, ["function"] = true }
local CONST = { ["true"] = true, ["false"] = true, ["nil"] = true }
function Code:rehighlight()
  local lines = { {} }
  local tokens = lexer.tokenize(table.concat(self.lines, "\n"))
  local words = {}
  for _, t in ipairs(tokens) do if t.type == "name" and #t.text > 2 then words[t.text] = true end end
  self.words = words
  for i, t in ipairs(tokens) do
    local color = "text"
    if t.type == "keyword" then
      color = DECL[t.text] and "decl" or (CONST[t.text] and "const" or "kw")
    elseif t.type == "string" then color = "str"
    elseif t.type == "number" then color = "num"
    elseif t.type == "comment" then color = "com"
    elseif t.type == "op" then color = "op"
    elseif t.type == "name" then
      local nxt = tokens[i + 1]
      if API[t.text] then color = "api"                                  -- Kotatsu's own commands
      elseif (nxt and nxt.text == "(") or t.text:match("^_") then color = "fn"
      else color = "var" end
    end
    local first = true
    for piece in (t.text .. "\n"):gmatch("(.-)\n") do
      if not first then lines[#lines + 1] = {} end
      first = false
      if piece ~= "" then local l = lines[#lines]; l[#l + 1] = { piece, color } end
    end
  end
  self.colored = lines
end

-- editing helpers ------------------------------------------------------------------
function Code:snapshot()
  local lines = {}
  for i = 1, #self.lines do lines[i] = self.lines[i] end
  return { lines = lines, cx = self.cx, cy = self.cy }
end

-- remember the state before an edit; typing in a burst counts as one undo step
function Code:push_undo(kind)
  local now = love.timer.getTime()
  if kind == "type" and self.last_kind == "type" and now - (self.last_time or 0) < 1 then
    self.last_time = now
    return
  end
  self.undo[#self.undo + 1] = self:snapshot()
  if #self.undo > 300 then table.remove(self.undo, 1) end
  self.redo = {}
  self.last_kind, self.last_time = kind, now
end

function Code:changed()
  self.dirty = true
  self:rehighlight()
  self.keep_visible = true
  self.check_at = love.timer.getTime() + 0.5     -- look for typos once typing pauses
  if #self.lines ~= self.folded_count then self.folds = {} end
  self.rows = nil
end

-- folding -------------------------------------------------------------------------
-- a line that opens a block (function, if ... then, for/while ... do, repeat) can be folded:
-- its body (down to the matching end, found by indentation) is hidden
local OPEN_BLOCK = { "then%s*$", "do%s*$", "function[^%)]*%)%s*$", "repeat%s*$", "{%s*$" }
local function indent_of(l) return #(l:match("^%s*")) end

function Code:fold_end(i)
  local l = self.lines[i]
  if not l or not l:match("%S") then return nil end
  local code = l:gsub("%-%-.*$", "")
  local opens = false
  for _, pat in ipairs(OPEN_BLOCK) do if code:match(pat) then opens = true end end
  if not opens then return nil end
  local ind = indent_of(l)
  for j = i + 1, #self.lines do
    if self.lines[j]:match("%S") and indent_of(self.lines[j]) <= ind then
      return j - 1 > i and j - 1 or nil
    end
  end
  return nil
end

-- the lines you can see (folded ones left out), as a list of line numbers
function Code:visible_rows()
  if self.rows then return self.rows end
  local rows, i = {}, 1
  while i <= #self.lines do
    rows[#rows + 1] = i
    local e = self.folds[i] and self:fold_end(i)
    if e then i = e + 1 else i = i + 1 end
  end
  self.rows, self.row_of = rows, {}
  for r, l in ipairs(rows) do self.row_of[l] = r end
  self.folded_count = #self.lines
  return rows
end

function Code:toggle_fold(i)
  if self.folds[i] then self.folds[i] = nil
  else
    local e = self:fold_end(i)
    if e then
      self.folds[i] = true
      -- the cursor can't hide inside a fold: move it to the folded line
      if self.cy > i and self.cy <= e then self.cy, self.cx = i, #self.lines[i]; self.ax, self.ay = nil, nil end
    end
  end
  self.rows = nil
end

-- if the cursor ends up inside a folded block (find, go to line...), open that fold
function Code:unfold_cursor()
  self:visible_rows()
  if self.row_of[self.cy] then return end
  for i in pairs(self.folds) do
    local e = self:fold_end(i)
    if e and self.cy > i and self.cy <= e then self.folds[i] = nil end
  end
  self.rows = nil
end

function Code:has_selection()
  return self.ay and (self.ay ~= self.cy or self.ax ~= self.cx)
end

-- selection as (y1, x1, y2, x2) in document order
function Code:sel_range()
  local y1, x1, y2, x2 = self.ay, self.ax, self.cy, self.cx
  if y1 > y2 or (y1 == y2 and x1 > x2) then y1, x1, y2, x2 = y2, x2, y1, x1 end
  return y1, x1, y2, x2
end

function Code:selected_text()
  if not self:has_selection() then return "" end
  local y1, x1, y2, x2 = self:sel_range()
  if y1 == y2 then return self.lines[y1]:sub(x1 + 1, x2) end
  local out = { self.lines[y1]:sub(x1 + 1) }
  for y = y1 + 1, y2 - 1 do out[#out + 1] = self.lines[y] end
  out[#out + 1] = self.lines[y2]:sub(1, x2)
  return table.concat(out, "\n")
end

function Code:delete_selection()
  if not self:has_selection() then self.ax, self.ay = nil, nil; return false end
  local y1, x1, y2, x2 = self:sel_range()
  local merged = self.lines[y1]:sub(1, x1) .. self.lines[y2]:sub(x2 + 1)
  for _ = y1 + 1, y2 do table.remove(self.lines, y1 + 1) end
  self.lines[y1] = merged
  self.cx, self.cy = x1, y1
  self.ax, self.ay = nil, nil
  return true
end

function Code:insert(text)
  self:delete_selection()
  text = text:gsub("\r\n", "\n"):gsub("\t", INDENT)
  local line = self.lines[self.cy]
  local before, after = line:sub(1, self.cx), line:sub(self.cx + 1)
  local parts = {}
  for p in (text .. "\n"):gmatch("(.-)\n") do parts[#parts + 1] = p end
  if #parts == 1 then
    self.lines[self.cy] = before .. text .. after
    self.cx = self.cx + #text
  else
    self.lines[self.cy] = before .. parts[1]
    for i = 2, #parts do table.insert(self.lines, self.cy + i - 1, parts[i]) end
    self.cy = self.cy + #parts - 1
    self.cx = #parts[#parts]
    self.lines[self.cy] = self.lines[self.cy] .. after
  end
end

local function is_cont(b) return b and b >= 128 and b < 192 end   -- UTF-8 continuation byte

function Code:move_left()
  if self.cx > 0 then
    repeat self.cx = self.cx - 1 until self.cx == 0 or not is_cont(self.lines[self.cy]:byte(self.cx + 1))
  elseif self.cy > 1 then
    self.cy = self.cy - 1; self.cx = #self.lines[self.cy]
  end
end

function Code:move_right()
  local line = self.lines[self.cy]
  if self.cx < #line then
    repeat self.cx = self.cx + 1 until self.cx >= #line or not is_cont(line:byte(self.cx + 1))
  elseif self.cy < #self.lines then
    self.cy = self.cy + 1; self.cx = 0
  end
end

-- autocomplete ----------------------------------------------------------------------
local KEYWORDS = { "function", "local", "return", "then", "else", "elseif", "while", "repeat", "until", "true",
                   "false", "and", "not", "break" }

-- your snippets (app/snippets.lua), read again every couple of seconds so new ones show up
local snippet_cache, snippet_t = {}, -10
local function snippet_names()
  local now = love.timer.getTime()
  if now - snippet_t > 2 then
    snippet_t = now
    snippet_cache = {}
    for _, sn in ipairs(require("app.snippets").list()) do snippet_cache[sn.name] = true end
  end
  return snippet_cache
end

-- swap the word before the cursor for a snippet (indented like the line it goes in)
function Code:expand_snippet(name)
  local snippets = require("app.snippets")
  local code = snippets.get(name)
  if not code or self.readonly then return false end
  local prefix = self:word_before_cursor() or ""
  self:push_undo("snippet")
  local line = self.lines[self.cy]
  local indent = line:match("^%s*")
  local before = line:sub(1, self.cx - #prefix)
  self.lines[self.cy] = before .. line:sub(self.cx + 1)
  self.cx = #before
  self.ax, self.ay = nil, nil
  self.complete = nil
  self:insert(snippets.indented(code, indent))
  self:changed()
  return true
end

function Code:word_before_cursor()
  return self.lines[self.cy]:sub(1, self.cx):match("[%a_][%w_]*$")
end

function Code:update_complete()
  local prefix = self:word_before_cursor()
  self.complete = nil
  if not prefix or #prefix < 2 then return end
  local seen, list = {}, {}
  local function consider(w, kind)
    if not seen[w] and w ~= prefix and w:sub(1, #prefix) == prefix then
      seen[w] = true
      list[#list + 1] = { word = w, kind = kind }
    end
  end
  for w in pairs(DOCS) do consider(w, "kotatsu") end
  for _, w in ipairs(KEYWORDS) do consider(w, "lua") end
  for w in pairs(self.words or {}) do consider(w, "yours") end
  for w in pairs(snippet_names()) do
    if w:sub(1, #prefix) == prefix and not seen[w .. "+"] then
      seen[w .. "+"] = true
      list[#list + 1] = { word = w, kind = "snippet" }
    end
  end
  if #list == 0 then return end
  table.sort(list, function(a, b)
    if (a.kind == "kotatsu") ~= (b.kind == "kotatsu") then return a.kind == "kotatsu" end
    return a.word < b.word
  end)
  while #list > 8 do table.remove(list) end
  self.complete = { prefix = prefix, list = list, sel = 1 }
end

function Code:accept_complete()
  local c = self.complete
  if not c then return end
  local word = c.list[c.sel].word
  if c.list[c.sel].kind == "snippet" then self:expand_snippet(word); return end
  self:push_undo("complete")
  local line = self.lines[self.cy]
  self.lines[self.cy] = line:sub(1, self.cx - #c.prefix) .. word .. line:sub(self.cx + 1)
  self.cx = self.cx - #c.prefix + #word
  self.complete = nil
  self:changed()
end

-- find ------------------------------------------------------------------------------
function Code:find_next(from_start)
  local q = self.find and self.find.text or ""
  if q == "" then return end
  local ql = q:lower()
  local sy, sx = self.cy, (from_start and 0 or self.cx)
  for k = 0, #self.lines do
    local y = (sy - 1 + k) % #self.lines + 1
    local start = (k == 0) and sx + 1 or 1
    local a, b = self.lines[y]:lower():find(ql, start, true)
    if a then
      self.ay, self.ax, self.cy, self.cx = y, a - 1, y, b
      self.center_on_cursor = true
      return true
    end
  end
  self.find.missing = true
end

-- replace the current match, then go to the next one
function Code:replace_one()
  local f = self.find
  if not (f and f.replace) or self.readonly then return end
  local sel = self:selected_text()
  if sel ~= "" and sel:lower() == f.text:lower() then
    self:push_undo("replace")
    self:insert(f.replace.text)
    self:changed()
  end
  self:find_next()
end

-- replace every match in this script; returns how many
function Code:replace_all()
  local f = self.find
  if not (f and f.replace) or f.text == "" or self.readonly then return 0 end
  local q, with, n = f.text:lower(), f.replace.text, 0
  self:push_undo("replace")
  for y, l in ipairs(self.lines) do
    local out, i = {}, 1
    while true do
      local a, b = l:lower():find(q, i, true)
      if not a then break end
      out[#out + 1] = l:sub(i, a - 1) .. with
      i, n = b + 1, n + 1
    end
    out[#out + 1] = l:sub(i)
    self.lines[y] = table.concat(out)
  end
  self.cx = math.min(self.cx, #self.lines[self.cy])
  self.ax, self.ay = nil, nil
  if n > 0 then self:changed() end
  return n
end

-- drop some code in on its own lines, above the cursor's line (used by the recipe drawer)
function Code:insert_block(text)
  if self.readonly then return end
  self:push_undo("recipe")
  self.ax, self.ay = nil, nil
  self.cx = 0
  self:insert(text:gsub("\n$", "") .. "\n\n")
  self:changed()
end

-- brackets: the ( [ { next to the cursor and its partner, so you can see what goes with what.
-- Returns the bracket's { line, column } and its partner's (nil when it has no partner: a missing bracket!)
local OPEN = { ["("] = ")", ["["] = "]", ["{"] = "}" }
local CLOSE = { [")"] = "(", ["]"] = "[", ["}"] = "{" }
function Code:bracket_pair()
  local line = self.lines[self.cy]
  if not line then return nil end
  local x = self.cx + 1                       -- just after the cursor...
  local c = line:sub(x, x)
  if not (OPEN[c] or CLOSE[c]) then           -- ...or just before it
    x = self.cx
    c = x >= 1 and line:sub(x, x) or ""
  end
  if not (OPEN[c] or CLOSE[c]) then return nil end
  local dir = OPEN[c] and 1 or -1
  local want = OPEN[c] or CLOSE[c]
  local depth, y, i, steps = 0, self.cy, x, 0
  while self.lines[y] and steps < 50000 do
    local l = self.lines[y]
    while i >= 1 and i <= #l do
      local ch = l:sub(i, i)
      if ch == c then
        depth = depth + 1
      elseif ch == want then
        depth = depth - 1
        if depth == 0 then return { self.cy, x }, { y, i } end
      end
      i, steps = i + dir, steps + 1
    end
    y = y + dir
    if self.lines[y] then i = dir == 1 and 1 or #self.lines[y] end
  end
  return { self.cy, x }, nil
end

-- keyboard ------------------------------------------------------------------------
-- "edit all copies" (Ctrl+D): extra single-line ranges that change together with the selection
function Code:multi_ranges()
  local list = {}
  local y1, x1, y2, x2
  if self:has_selection() then y1, x1, y2, x2 = self:sel_range() end
  if y1 and y1 == y2 then list[1] = { y = y1, x1 = x1, x2 = x2, main = true }
  else list[1] = { y = self.cy, x1 = self.cx, x2 = self.cx, main = true } end
  for _, r in ipairs(self.multi or {}) do list[#list + 1] = { y = r.y, x1 = r.x1, x2 = r.x2 } end
  -- last in the text first, so earlier positions don't move while we edit
  table.sort(list, function(a, b) return a.y > b.y or (a.y == b.y and a.x1 > b.x1) end)
  return list
end

function Code:select_next_copy()
  local text = self:selected_text()
  if text == "" or text:find("\n") then return false end
  self.multi = self.multi or {}
  local taken = {}
  local y1, x1 = self:sel_range()
  taken[y1 .. ":" .. x1] = true
  local ly, lx = y1, x1
  for _, r in ipairs(self.multi) do taken[r.y .. ":" .. r.x1] = true; ly, lx = r.y, r.x1 end
  -- look after the last copy, wrapping round to the top
  for k = 0, #self.lines do
    local y = (ly - 1 + k) % #self.lines + 1
    local from = (k == 0) and lx + 2 or 1
    local a = self.lines[y]:find(text, from, true)
    while a and taken[y .. ":" .. (a - 1)] do a = self.lines[y]:find(text, a + 1, true) end
    if a then
      table.insert(self.multi, { y = y, x1 = a - 1, x2 = a - 1 + #text })
      return true
    end
  end
  return false
end

function Code:textinput(t)
  if self.readonly then return end
  if self.multi then
    -- type into every copy at once
    local ranges = self:multi_ranges()
    self:push_undo("multi")
    local main_line, main_c
    for _, r in ipairs(ranges) do
      local l = self.lines[r.y]
      self.lines[r.y] = l:sub(1, r.x1) .. t .. l:sub(r.x2 + 1)
    end
    -- carets after the typed text; earlier copies on the same line shift the later ones
    local shift = {}
    local ordered = {}
    for i = #ranges, 1, -1 do ordered[#ordered + 1] = ranges[i] end
    self.multi = {}
    for _, r in ipairs(ordered) do
      local d = shift[r.y] or 0
      local c = r.x1 + d + #t
      if r.main then main_line, main_c = r.y, c else table.insert(self.multi, { y = r.y, x1 = c, x2 = c }) end
      shift[r.y] = d + #t - (r.x2 - r.x1)
    end
    self.cy, self.cx, self.ax, self.ay = main_line, main_c, nil, nil
    self:changed()
    return
  end
  self:push_undo("type")
  self:insert(t)
  self:changed()
  if t:match("^[%w_]$") then self:update_complete() else self.complete = nil end
end

local OPENERS = { "then%s*$", "do%s*$", "else%s*$", "function[^%)]*%)%s*$", "{%s*$", "repeat%s*$" }

function Code:keypressed(key)
  local ctrl = ui.ctrl()
  local shift = ui.shift()
  self.explain = nil
  -- "edit all copies" mode: backspace deletes in every copy; most other keys leave the mode
  if self.multi then
    if key == "backspace" and not self.readonly then
      local ranges = self:multi_ranges()
      self:push_undo("multi")
      local shift_by, ordered = {}, {}
      for _, r in ipairs(ranges) do
        local l = self.lines[r.y]
        if r.x2 > r.x1 then self.lines[r.y] = l:sub(1, r.x1) .. l:sub(r.x2 + 1); r.removed = r.x2 - r.x1
        elseif r.x1 > 0 then self.lines[r.y] = l:sub(1, r.x1 - 1) .. l:sub(r.x1 + 1); r.x1 = r.x1 - 1; r.removed = 1
        else r.removed = 0 end
      end
      for i = #ranges, 1, -1 do ordered[#ordered + 1] = ranges[i] end
      self.multi = {}
      for _, r in ipairs(ordered) do
        local d = shift_by[r.y] or 0
        local c = r.x1 + d
        if r.main then self.cy, self.cx = r.y, c else table.insert(self.multi, { y = r.y, x1 = c, x2 = c }) end
        shift_by[r.y] = d - r.removed
      end
      self.ax, self.ay = nil, nil
      self:changed()
      return
    end
    if not (ctrl and key == "d") then
      self.multi = nil
      if key == "escape" then return end
    end
  end
  if ctrl and key == "d" and self:has_selection() and not self:selected_text():find("\n") then
    self:select_next_copy()
    return
  end
  if ctrl and key == "h" and not self.readonly then
    self.find = self.find or { text = "" }
    self.find.replace = self.find.replace or { text = "" }
    local sel = self:selected_text()
    if sel ~= "" and not sel:find("\n") then self.find.text = sel end
    ui.focus = self.find
    return
  end
  if key == "f12" and self.on_goto then
    local word = self.lines[self.cy]:sub(1, self.cx):match("[%w_]*$") .. (self.lines[self.cy]:sub(self.cx + 1):match("^[%w_]*") or "")
    if word ~= "" then self.on_goto(word) end
    return
  end
  -- autocomplete popup gets first go at the keys
  if self.complete then
    if key == "down" then self.complete.sel = self.complete.sel % #self.complete.list + 1; return end
    if key == "up" then self.complete.sel = (self.complete.sel - 2) % #self.complete.list + 1; return end
    if key == "tab" or key == "return" or key == "kpenter" then self:accept_complete(); return end
    if key == "escape" then self.complete = nil; return end
    if key ~= "backspace" then self.complete = nil end
  end
  if ctrl and key == "f" then
    self.find = self.find or { text = "" }
    local sel = self:selected_text()
    if sel ~= "" and not sel:find("\n") then self.find.text = sel end
    ui.focus = self.find
    return
  end
  if key == "f3" or (ctrl and key == "g") then self:find_next(); return end
  if key == "escape" and self.find then self.find = nil; return end
  -- read-only: allow moving around, selecting and copying, but no edits
  local nav = { left = 1, right = 1, up = 1, down = 1, home = 1, ["end"] = 1, pageup = 1, pagedown = 1 }
  if self.readonly and not nav[key] and not (ctrl and (key == "c" or key == "a")) then return end
  local moving = { left = 1, right = 1, up = 1, down = 1, home = 1, ["end"] = 1, pageup = 1, pagedown = 1 }

  if moving[key] then
    if shift and not self.ay then self.ax, self.ay = self.cx, self.cy end
    if not shift then
      if self:has_selection() and (key == "left" or key == "right") then
        local y1, x1, y2, x2 = self:sel_range()
        if key == "left" then self.cx, self.cy = x1, y1 else self.cx, self.cy = x2, y2 end
        self.ax, self.ay = nil, nil
        self.keep_visible = true
        return
      end
      self.ax, self.ay = nil, nil
    end
    local page = math.max(1, math.floor((self.view_h or 400) / LINE_H) - 2)
    local vertical = key == "up" or key == "down" or key == "pageup" or key == "pagedown"
    if vertical and not self.want_x then self.want_x = self.cx end
    if key == "left" then self:move_left()
    elseif key == "right" then self:move_right()
    elseif key == "up" or key == "down" then
      local rows = self:visible_rows()
      local r = self.row_of[self.cy] or 1
      r = key == "up" and math.max(1, r - 1) or math.min(#rows, r + 1)
      self.cy = rows[r]
    elseif key == "pageup" then self.cy = math.max(1, self.cy - page)
    elseif key == "pagedown" then self.cy = math.min(#self.lines, self.cy + page)
    elseif key == "home" then
      if ctrl then self.cy = 1; self.cx = 0
      else
        local indent = #(self.lines[self.cy]:match("^%s*"))
        self.cx = (self.cx == indent) and 0 or indent
      end
    elseif key == "end" then
      if ctrl then self.cy = #self.lines end
      self.cx = #self.lines[self.cy]
    end
    if vertical then self.cx = math.min(self.want_x, #self.lines[self.cy]) else self.want_x = nil end
    self.keep_visible = true
    return
  end
  self.want_x = nil

  if ctrl then
    if key == "a" then
      self.ay, self.ax = 1, 0
      self.cy = #self.lines; self.cx = #self.lines[self.cy]
    elseif key == "c" or key == "x" then
      local text = self:selected_text()
      if text == "" then text = self.lines[self.cy] .. "\n" end      -- no selection: whole line
      love.system.setClipboardText(text)
      if key == "x" then
        self:push_undo("cut")
        if self:has_selection() then self:delete_selection()
        else
          table.remove(self.lines, self.cy)
          if #self.lines == 0 then self.lines = { "" } end
          self.cy = math.min(self.cy, #self.lines); self.cx = 0
        end
        self:changed()
      end
    elseif key == "v" then
      local text = love.system.getClipboardText() or ""
      if text ~= "" then self:push_undo("paste"); self:insert(text); self:changed() end
    elseif key == "z" and not shift then self:undo_step()
    elseif key == "y" or (key == "z" and shift) then self:redo_step()
    elseif key == "d" then
      self:push_undo("dup")
      table.insert(self.lines, self.cy + 1, self.lines[self.cy])
      self.cy = self.cy + 1
      self:changed()
    elseif key == "/" or key == "kp/" then
      self:toggle_comment()
    end
    return
  end

  if key == "backspace" then
    self:push_undo("delete")
    local had_popup = self.complete ~= nil
    if not self:delete_selection() then
      local line = self.lines[self.cy]
      local before = line:sub(1, self.cx)
      if self.cx > 0 and before:match("^ +$") and #before % #INDENT == 0 then
        self.lines[self.cy] = line:sub(1, self.cx - #INDENT) .. line:sub(self.cx + 1)   -- un-indent
        self.cx = self.cx - #INDENT
      elseif self.cx > 0 then
        local old = self.cx
        self:move_left()
        self.lines[self.cy] = line:sub(1, self.cx) .. line:sub(old + 1)
      elseif self.cy > 1 then
        local prev = self.lines[self.cy - 1]
        self.lines[self.cy - 1] = prev .. line
        table.remove(self.lines, self.cy)
        self.cy = self.cy - 1; self.cx = #prev
      end
    end
    self:changed()
    if had_popup then self:update_complete() end
  elseif key == "delete" then
    self:push_undo("delete")
    if not self:delete_selection() then
      local line = self.lines[self.cy]
      if self.cx < #line then
        local x = self.cx
        self:move_right()
        self.lines[self.cy] = line:sub(1, x) .. line:sub(self.cx + 1)
        self.cx = x
      elseif self.cy < #self.lines then
        self.lines[self.cy] = line .. self.lines[self.cy + 1]
        table.remove(self.lines, self.cy + 1)
      end
    end
    self:changed()
  elseif key == "return" or key == "kpenter" then
    self:push_undo("newline")
    self:fix_closing_indent()
    local line = self.lines[self.cy]
    local indent = line:match("^%s*")
    local before = line:sub(1, self.cx)
    for _, pat in ipairs(OPENERS) do
      if before:match(pat) then indent = indent .. INDENT; break end
    end
    self:insert("\n" .. indent)
    self:changed()
  elseif key == "tab" then
    self:push_undo("indent")
    if self:has_selection() or shift then
      local y1, y2 = self.cy, self.cy
      if self:has_selection() then
        local a, _, b = self:sel_range()
        y1, y2 = a, b
      end
      for y = y1, y2 do
        if shift then self.lines[y] = self.lines[y]:gsub("^" .. INDENT, "")
        else self.lines[y] = INDENT .. self.lines[y] end
      end
      self.cx = math.min(self.cx, #self.lines[self.cy])
    else
      -- a snippet's name before the cursor? Tab puts the snippet in
      local word = self:word_before_cursor()
      if word and snippet_names()[word] and self:expand_snippet(word) then return end
      self:insert(INDENT)
    end
    self:changed()
  end
end

-- "end", "else", "elseif ... then", "until" and "}" belong one level left of the block they close
local CLOSERS = { "^end[%s%),;]*$", "^else%s*$", "^elseif%s.*then%s*$", "^until%s", "^until$", "^}[%s%),;]*$" }
function Code:fix_closing_indent()
  local line = self.lines[self.cy]
  local indent, rest = line:match("^(%s*)(.-)$")
  if #indent < #INDENT then return end
  local closes = false
  for _, pat in ipairs(CLOSERS) do if rest:match(pat) then closes = true end end
  if not closes then return end
  local prev = ""
  for y = self.cy - 1, 1, -1 do
    if self.lines[y]:match("%S") then prev = self.lines[y]:match("^%s*"); break end
  end
  if #indent >= #prev then
    self.lines[self.cy] = indent:sub(#INDENT + 1) .. rest
    self.cx = math.max(0, self.cx - #INDENT)
  end
end

function Code:toggle_comment()
  self:push_undo("comment")
  local y1, y2 = self.cy, self.cy
  if self:has_selection() then
    local a, _, b = self:sel_range()
    y1, y2 = a, b
  end
  local all_commented = true
  for y = y1, y2 do
    if self.lines[y]:match("%S") and not self.lines[y]:match("^%s*%-%-") then all_commented = false end
  end
  for y = y1, y2 do
    if all_commented then
      self.lines[y] = self.lines[y]:gsub("^(%s*)%-%- ?", "%1")
    elseif self.lines[y]:match("%S") then
      self.lines[y] = self.lines[y]:gsub("^(%s*)", "%1-- ")
    end
  end
  self.cx = math.min(self.cx, #self.lines[self.cy])
  self:changed()
end

function Code:undo_step()
  local s = table.remove(self.undo)
  if not s then return end
  self.redo[#self.redo + 1] = self:snapshot()
  self.lines, self.cx, self.cy = s.lines, s.cx, s.cy
  self.ax, self.ay = nil, nil
  self.last_kind = nil
  self:changed()
end

function Code:redo_step()
  local s = table.remove(self.redo)
  if not s then return end
  self.undo[#self.undo + 1] = self:snapshot()
  self.lines, self.cx, self.cy = s.lines, s.cx, s.cy
  self.ax, self.ay = nil, nil
  self:changed()
end

function Code:goto_line(n)
  self.cy = math.max(1, math.min(n or 1, #self.lines))
  self.cx = #(self.lines[self.cy]:match("^%s*"))
  self.ax, self.ay = nil, nil
  self.multi = nil
  self:unfold_cursor()
  self.center_on_cursor = true
end

-- drawing and mouse ---------------------------------------------------------------
function Code:pos_from_mouse(x0, y0, font)
  local cw = font:getWidth("M")
  local rows = self:visible_rows()
  local r = math.floor((ui.my - y0 + self.scroll_y) / LINE_H) + 1
  local row = rows[math.max(1, math.min(#rows, r))]
  local col = math.floor((ui.mx - x0 + self.scroll_x) / cw + 0.5)
  col = math.max(0, math.min(#self.lines[row], col))
  return col, row
end

function Code:draw(x, y, w, h, err_line)
  local font = theme.font("mono", 15)
  local cw = font:getWidth("M")
  -- look for typos a moment after typing stops
  if self.check_at and love.timer.getTime() >= self.check_at then
    self.check_at = nil
    self.syntax = tools.check(self:text(), self.name or "main.lua")
  end
  -- a strip at the bottom explains the typo, if there is one
  if self.syntax then
    local sh = 28
    h = h - sh
    ui.rect("errbg", x, y + h, w, sh)
    ui.rect("bad", x, y + h, 3, sh)
    local msg = ("Line %d: %s"):format(self.syntax.line, self.syntax.message)
    local f13 = theme.font("sans", 13)
    ui.text(theme.fit(msg, f13, w - 140), x + 14, y + h + 7, "text", f13)
    if ui.button("Show me", x + w - 96, y + h + 3, 84, 22, { font = theme.font("sans", 12), tip = "Jump to the typo" }) then
      self:goto_line(self.syntax.line)
    end
  end
  self.view_h = h
  ui.rect("bg", x, y, w, h)
  local tx = x + GUTTER
  self:unfold_cursor()
  local rows = self:visible_rows()

  -- mouse: click to place the cursor, drag to select, wheel to scroll
  if ui.inside(x, y, w, h) then
    ui.hand = false
    if ui.wheel ~= 0 then
      self.scroll_y = self.scroll_y - ui.wheel * LINE_H * 3
    end
    -- right-click: explain this line in plain English
    if ui.rpressed and ui.inside(tx, y, w - GUTTER, h) then
      local _, row = self:pos_from_mouse(tx, y + 8, font)
      self.explain = { line = row, text = tools.explain(self.lines[row]), x = ui.mx, y = ui.my }
    end
    -- the fold arrows in the gutter
    if ui.pressed and ui.inside(x, y, 18, h) and not ui.consumed then
      local _, row = self:pos_from_mouse(tx, y + 8, font)
      if self:fold_end(row) or self.folds[row] then ui.consumed = true; self:toggle_fold(row) end
    end
    if ui.clicked(x, y, w, h) then
      self.explain = nil
      self.multi = nil
      local col, row = self:pos_from_mouse(tx, y + 8, font)
      -- Ctrl+click a name: jump to where it's made
      if ui.ctrl() and self.on_goto then
        local line = self.lines[row]
        local s0 = col
        while s0 > 0 and line:sub(s0, s0):match("[%w_]") do s0 = s0 - 1 end
        local word = line:sub(s0 + 1):match("^[%a_][%w_]*")
        if word then self.on_goto(word); return end
      end
      local now = love.timer.getTime()
      if self.last_click and now - self.last_click < 0.35 and row == self.cy then
        -- double click: select the word under the mouse
        local line = self.lines[row]
        local s = col
        while s > 0 and line:sub(s, s):match("[%w_]") do s = s - 1 end
        local e = col
        while e < #line and line:sub(e + 1, e + 1):match("[%w_]") do e = e + 1 end
        self.ax, self.ay, self.cx, self.cy = s, row, e, row
        self.last_click = nil
      else
        if ui.shift() then
          if not self.ay then self.ax, self.ay = self.cx, self.cy end
        else
          self.ax, self.ay = col, row
        end
        self.cx, self.cy = col, row
        self.dragging = true
        self.last_click = now
      end
      self.want_x = nil
    end
  end
  if self.dragging then
    if ui.down then
      self.cx, self.cy = self:pos_from_mouse(tx, y + 8, font)
      if ui.my < y + 10 then self.scroll_y = self.scroll_y - LINE_H end
      if ui.my > y + h - 10 then self.scroll_y = self.scroll_y + LINE_H end
    else
      self.dragging = false
    end
  end

  -- keep the cursor on screen after edits / key moves
  local cur_row = self.row_of[self.cy] or 1
  if self.center_on_cursor then
    self.scroll_y = (cur_row - 1) * LINE_H - h / 2
    self.center_on_cursor = false
  elseif self.keep_visible then
    local cy_px = (cur_row - 1) * LINE_H
    if cy_px < self.scroll_y then self.scroll_y = cy_px end
    if cy_px + LINE_H * 2 > self.scroll_y + h then self.scroll_y = cy_px + LINE_H * 2 - h end
    local cx_px = font:getWidth(self.lines[self.cy]:sub(1, self.cx))
    local text_w = w - GUTTER - 20
    if cx_px < self.scroll_x then self.scroll_x = math.max(0, cx_px - 40) end
    if cx_px > self.scroll_x + text_w then self.scroll_x = cx_px - text_w + 40 end
    self.keep_visible = false
  end
  local max_scroll = math.max(0, #rows * LINE_H - h + LINE_H * 4)
  self.scroll_y = math.max(0, math.min(max_scroll, self.scroll_y))

  ui.scissor(x, y, w, h)
  love.graphics.setFont(font)
  local top = y + 8
  local first = math.max(1, math.floor(self.scroll_y / LINE_H) + 1)
  local last = math.min(#rows, first + math.ceil(h / LINE_H) + 1)
  local sel = self:has_selection() and { self:sel_range() }
  local bra, ket
  if not sel then bra, ket = self:bracket_pair() end

  for r = first, last do
    local i = rows[r]
    local ly = top + (r - 1) * LINE_H - self.scroll_y
    if i == self.cy and not sel then ui.rect("curline", x, ly - 2, w, LINE_H) end
    if i == err_line then ui.rect(theme.a("bad", 0.18), x, ly - 2, w, LINE_H) end
    -- selection
    if sel and i >= sel[1] and i <= sel[3] then
      local s = (i == sel[1]) and sel[2] or 0
      local e = (i == sel[3]) and sel[4] or #self.lines[i] + 1
      local sx = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, s))
      local ex = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, e))
      if e > #self.lines[i] then ex = ex + cw / 2 end
      ui.rect(theme.a("accent", 0.28), sx, ly - 2, math.max(2, ex - sx), LINE_H)
    end
    -- the other copies being edited together (Ctrl+D)
    for _, m in ipairs(self.multi or {}) do
      if m.y == i then
        local sx = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, m.x1))
        local ex = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, m.x2))
        ui.rect(theme.a("accent", 0.28), sx, ly - 2, math.max(2, ex - sx), LINE_H)
        ui.rect("accent", ex, ly - 1, 2, LINE_H - 2)
      end
    end
    ui.scissor(tx, y, w - GUTTER, h)
    -- the bracket by the cursor and its partner (red when it has none)
    for _, b in ipairs({ bra or false, ket or false }) do
      if b and b[1] == i then
        local bx = tx - self.scroll_x + font:getWidth(self.lines[i]:sub(1, b[2] - 1))
        local bw = font:getWidth(self.lines[i]:sub(b[2], b[2]))
        ui.rect(theme.a(ket and "accent" or "bad", ket and 0.22 or 0.35), bx - 1, ly - 1, bw + 2, LINE_H - 2, 3)
        ui.border(ket and "accent" or "bad", bx - 1, ly - 1, bw + 2, LINE_H - 2, 3)
      end
    end
    local cx = tx - self.scroll_x
    for _, seg in ipairs(self.colored[i] or {}) do
      theme.set(seg[2])
      love.graphics.print(seg[1], cx, ly)
      cx = cx + font:getWidth(seg[1])
    end
    if self.folds[i] then
      -- a folded block shows a little "…" you can click to open again
      local fx = cx + 8
      ui.rect("panel2", fx, ly + 1, 34, LINE_H - 4, 4)
      ui.text("…", fx, ly - 1, "dim", font, "center", 34)
      if ui.clicked(fx, ly, 34, LINE_H) then self:toggle_fold(i) end
    end
    -- a red squiggle under a typo
    if self.syntax and self.syntax.line == i then
      local l = self.lines[i]
      local s0 = tx - self.scroll_x + font:getWidth(l:match("^%s*"))
      local e0 = math.max(s0 + cw * 3, tx - self.scroll_x + font:getWidth(l))
      theme.set("bad")
      love.graphics.setLineWidth(1.5)
      local pts = {}
      for px = s0, e0, 3 do pts[#pts + 1] = px; pts[#pts + 1] = ly + LINE_H - 3 + ((px - s0) / 3 % 2 == 0 and 0 or 2) end
      if #pts >= 4 then love.graphics.line(pts) end
      love.graphics.setLineWidth(1)
    end
    ui.scissor(x, y, w, h)
  end
  -- gutter: line numbers, fold arrows, typo dots
  ui.rect("bg", x, y, GUTTER - 8, h)
  for r = first, last do
    local i = rows[r]
    local ly = top + (r - 1) * LINE_H - self.scroll_y
    local bad = i == err_line or (self.syntax and self.syntax.line == i)
    ui.text(tostring(i), x, ly, (bad and "bad") or (i == self.cy and "dim") or "faint", font, "right", GUTTER - 18)
    if self.folds[i] then ui.text("▸", x + 2, ly, "accent", theme.font("sans", 13))
    elseif ui.inside(x, y, GUTTER, h) and self:fold_end(i) then ui.text("▾", x + 2, ly, "faint", theme.font("sans", 13)) end
  end
  -- find bar
  if self.find then
    local fw = 360
    local fx, fy = x + w - fw - 16, y + 8
    local fh = self.find.replace and 76 or 40
    ui.rect("panel2", fx, fy, fw, fh, 8)
    if self.find.replace then
      local fs12 = theme.font("sans", 12)
      ui.textbox(self.find.replace, fx + 8, fy + 42, 170, 28, "replace with…")
      if ui.button("Replace", fx + 184, fy + 42, 70, 28, { font = fs12, tip = "Change this match, then go to the next" }) then
        self:replace_one()
      end
      if ui.button("All", fx + 258, fy + 42, 44, 28, { font = fs12, tip = "Change every match in this script" }) then
        self.replaced = self:replace_all()
      end
      if self.replaced then ui.text(self.replaced .. " changed", fx + 8, fy + fh + 2, "good", fs12) end
    end
    ui.textbox(self.find, fx + 8, fy + 6, 230, 28, "find…")
    if self.find.committed then
      self.find.committed = false
      self.find.missing = false
      self:find_next()
      ui.focus = self.find
    end
    if ui.button("Next", fx + 246, fy + 6, 52, 28, { font = theme.font("sans", 12) }) then self:find_next() end
    if ui.button("x", fx + 304, fy + 6, 44, 28, { font = theme.font("sans", 12) }) then
      self.find, self.replaced = nil, nil
      ui.focus = nil
    end
    if self.find and self.find.missing then ui.text("not found", fx + 8, fy + fh + 2, "bad", theme.font("sans", 12)) end
  end

  -- hover help for Kotatsu functions
  if ui.inside(tx, y, w - GUTTER, h) and not ui.down and not self.complete then
    local col, row = self:pos_from_mouse(tx, top, font)
    local line = self.lines[row] or ""
    local s0 = col
    while s0 > 0 and line:sub(s0, s0):match("[%w_]") do s0 = s0 - 1 end
    local word = line:sub(s0 + 1):match("^[%a_][%w_]*")
    local doc = word and DOCS[word]
    if doc then
      if self.hover_word ~= word .. row then self.hover_word, self.hover_t = word .. row, love.timer.getTime() end
      if love.timer.getTime() - self.hover_t > 0.35 then
        self:draw_tip(doc, ui.mx + 12, ui.my + 18, x + w)
      end
    else
      self.hover_word = nil
    end
  end

  -- cursor
  if (love.timer.getTime() * 2) % 2 < 1.3 then
    local cy_px = top + ((self.row_of[self.cy] or 1) - 1) * LINE_H - self.scroll_y
    local cx_px = tx - self.scroll_x + font:getWidth(self.lines[self.cy]:sub(1, self.cx))
    if cx_px >= tx - 1 then ui.rect("accent", cx_px, cy_px - 1, 2, LINE_H - 2) end
  end

  -- autocomplete popup
  if self.complete then
    local c = self.complete
    local px = tx - self.scroll_x + font:getWidth(self.lines[self.cy]:sub(1, self.cx - #c.prefix))
    local py = top + (self.row_of[self.cy] or 1) * LINE_H - self.scroll_y + 2
    local pw = 220
    local ph = #c.list * 24 + 8
    if py + ph > y + h then py = py - ph - LINE_H - 4 end
    ui.rect("panel2", px, py, pw, ph, 8)
    ui.border("line", px, py, pw, ph, 8)
    for i, item in ipairs(c.list) do
      local iy = py + 4 + (i - 1) * 24
      if i == c.sel then ui.rect(theme.a("accent", 0.25), px + 4, iy, pw - 8, 24, 5) end
      ui.text(item.word, px + 12, iy + 3, item.kind == "kotatsu" and "fn" or (item.kind == "lua" and "kw" or "text"), font)
      ui.text(item.kind, px + pw - 70, iy + 5, "faint", theme.font("sans", 11), "right", 60)
    end
    local doc = DOCS[c.list[c.sel].word]
    if doc then self:draw_tip(doc, px + pw + 6, py, x + w) end
  end
  -- while editing several copies at once, say so (some may be off screen)
  if self.multi and #self.multi > 0 then
    local f12 = theme.font("bold", 12)
    local msg = ("Editing %d copies at once  ·  Ctrl+D: one more  ·  Esc: stop"):format(#self.multi + 1)
    local bw = f12:getWidth(msg) + 24
    ui.rect("accent", x + w - bw - 16, y + h - 34, bw, 26, 13)
    ui.text(msg, x + w - bw - 16, y + h - 28, "on_accent", f12, "center", bw)
  end
  -- "what does this line do?" (right-click)
  if self.explain then
    local e = self.explain
    local f = theme.font("sans", 14)
    local bw = math.min(460, w - 40)
    local _, wrapped = f:getWrap(e.text, bw - 28)
    local can_save = self:has_selection() and self.on_save_snippet
    local bh = 40 + #wrapped * f:getHeight() + 16 + (can_save and 40 or 0)
    local bx = math.min(e.x, x + w - bw - 10)
    local by = math.min(e.y + 10, y + h - bh - 10)
    ui.rect(theme.hex("000000", 0.25), bx + 3, by + 4, bw, bh, 10)
    ui.rect("panel2", bx, by, bw, bh, 10)
    ui.border("accent", bx, by, bw, bh, 10)
    ui.text(("What line %d does"):format(e.line), bx + 14, by + 10, "accent2", theme.font("bold", 14))
    ui.text(e.text, bx + 14, by + 36, "text", f, "left", bw - 28)
    -- with code selected: keep it as a snippet for every project
    if can_save and ui.icon_button("plus", bx + 14, by + bh - 42, bw - 28, 30, { label = "Save selection as a snippet",
        style = "accent", tip = "Keep this code in My snippets, to use in any project" }) then
      self.on_save_snippet(self:selected_text())
      self.explain = nil
    end
    if ui.pressed and not ui.consumed and not ui.inside(bx, by, bw, bh) then self.explain = nil end
  end
  ui.scissor()
end

function Code:draw_tip(doc, tx, ty, right)
  local f1, f2 = theme.font("mono", 13), theme.font("sans", 13)
  local tw = math.max(f1:getWidth(doc[1]), math.min(380, f2:getWidth(doc[2]))) + 24
  tw = math.min(tw, 420)
  local _, wrapped = f2:getWrap(doc[2], tw - 24)
  local th = 30 + #wrapped * f2:getHeight() + 10
  if tx + tw > right - 8 then tx = right - tw - 8 end
  ui.rect("deep", tx, ty, tw, th, 8)
  ui.border("accent", tx, ty, tw, th, 8)
  ui.text(doc[1], tx + 12, ty + 8, "fn", f1)
  ui.text(doc[2], tx + 12, ty + 30, "text", f2, "left", tw - 24)
end

return Code
