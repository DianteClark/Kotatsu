-- Helpers for the code editor that don't draw anything:
--   explain(line)        a plain-English explanation of one line of Lua
--   check(text, name)    finds a typo (syntax error) without running the code: { line =, message = }
--   find_definition(...) where a function is made, across all your scripts
--   search(...)          every line, in every script, that contains some text

local pre = require("runtime.preprocess")
local DOCS = require("app.api_docs")

local tools = {}

local BUTTONS = { [0] = "left", "right", "up", "down", "Z (or C)", "X" }

-- a few words about what a piece of code (a value) is
local function describe_value(v)
  v = v:gsub("^%s+", ""):gsub("%s+$", "")
  if v == "{}" then return "an empty table (a box that can hold a list of things)" end
  if v:match("^{.*}$") then return "a table holding " .. v end
  if v:match("^%-?[%d%.]+$") then return "the number " .. v end
  if v == "true" or v == "false" then return v .. " (a yes/no value)" end
  if v == "nil" then return "nil (nothing at all)" end
  if v:match('^".*"$') or v:match("^'.*'$") then return "the text " .. v end
  local fn = v:match("^([%w_%.:]+)%(")
  if fn and DOCS[fn] then return "what " .. fn .. "() gives back (" .. DOCS[fn][2]:gsub("%.$", "") .. ")" end
  if fn then return "what your function " .. fn .. "() gives back" end
  return v
end

-- explain the conditions used in if / while: btn(0) -> "the left button is held"
local function describe_condition(c)
  local out = c
  out = out:gsub("btnp%((%d)%)", function(n) return "button " .. n .. " (" .. (BUTTONS[tonumber(n)] or "?") .. ") was just pressed" end)
  out = out:gsub("btn%((%d)%)", function(n) return "button " .. n .. " (" .. (BUTTONS[tonumber(n)] or "?") .. ") is held down" end)
  out = out:gsub(" ~= ", " is not "):gsub(" != ", " is not "):gsub(" == ", " is ")
  out = out:gsub(" >= ", " is at least "):gsub(" <= ", " is at most ")
  out = out:gsub(" > ", " is more than "):gsub(" < ", " is less than ")
  out = out:gsub("^not ", "it's NOT true that ")
  return out
end

local SPECIAL = {
  _init = "Kotatsu runs _init once, when the game starts. Set up your variables here.",
  _update = "Kotatsu runs _update 60 times a second. Move things and check buttons here.",
  _update60 = "Kotatsu runs _update60 60 times a second (the same as _update).",
  _draw = "Kotatsu runs _draw after every update. Draw everything here, starting with cls() to clear the screen.",
}

local OPS = { ["+"] = "adds %s to", ["-"] = "takes %s away from", ["*"] = "multiplies", ["/"] = "divides" }

function tools.explain(line)
  local s = (line or ""):gsub("^%s+", ""):gsub("%s+$", "")
  -- several things on one line ("a = 1; b = 2"): explain each part
  local code_only = s:gsub("%-%-.*$", "")
  local first_word = code_only:match("^%s*(%a+)")
  local block = first_word == "if" or first_word == "for" or first_word == "while"
  if code_only:find(";", 1, true) and not code_only:find("[\"']") and not block then
    local parts = {}
    for part in code_only:gmatch("[^;]+") do
      if part:match("%S") then parts[#parts + 1] = "• " .. tools.explain(part):gsub("\n\n.*$", "") end
    end
    if #parts > 1 then return "This line does " .. #parts .. " things, one after another:\n" .. table.concat(parts, "\n") end
  end
  local comment = s:match("%-%-%s*(.*)$")
  local code = s:gsub("%-%-.*$", ""):gsub("%s+$", "")
  local out

  if code == "" then
    if comment then return "A comment: a note for people reading the code. The computer skips it." end
    return "An empty line. It just makes the code easier to read."
  end

  local fname, args = code:match("^local function ([%w_]+)%s*%((.-)%)")
  if not fname then fname, args = code:match("^function ([%w_%.:]+)%s*%((.-)%)") end
  if not fname then fname, args = code:match("^([%w_%.]+)%s*=%s*function%s*%((.-)%)") end
  if fname then
    out = "Makes a function (your own command) called " .. fname .. "."
    if args ~= "" then out = out .. " When it's used, it's given: " .. args .. "." end
    if SPECIAL[fname] then out = out .. " " .. SPECIAL[fname] end
    out = out .. " Its lines go down to the matching 'end'."
  end

  local cond, inner = code:match("^if (.+) then (.+) end$")
  if not out and cond then
    out = "If " .. describe_condition(cond) .. ", then: " .. tools.explain(inner):gsub("^%u", string.lower)
  end
  cond = not out and code:match("^if (.+) then$")
  if cond then out = "Checks if " .. describe_condition(cond) .. ". If so, the lines below run (up to 'else', 'elseif' or 'end')." end
  cond = not out and code:match("^elseif (.+) then$")
  if cond then out = "Otherwise, if " .. describe_condition(cond) .. ", the lines below run instead." end
  if not out and code == "else" then out = "Otherwise (when the 'if' above wasn't true), the lines below run instead." end
  if not out and code:match("^end[%s%),]*$") then out = "Closes the block that started above (a function, if, for or while)." end

  local v, a, b, st = code:match("^for ([%w_]+)%s*=%s*([^,]+),%s*([^,]+),?%s*(.-)%s*do$")
  if not out and v then
    out = ("Counts with %s from %s to %s%s, running the lines below once for each number.")
      :format(v, a, b, st ~= "" and (" in steps of " .. st) or "")
  end
  local item, list = code:match("^for ([%w_]+) in all%((.-)%) do$")
  if not out and item then
    out = ("Goes through every item in %s, one at a time. Inside the loop, the item is called %s."):format(list, item)
  end
  if not out and code:match("^for .+ in .+ do$") then out = "Goes through each item of a list, running the lines below for each one." end
  cond = not out and code:match("^while (.+) do$")
  if cond then out = "Keeps repeating the lines below for as long as " .. describe_condition(cond) .. "." end
  if not out and code == "repeat" then out = "Repeats the lines below until the 'until' line says to stop." end
  local val = not out and code:match("^return%s*(.*)$")
  if val then
    out = val == "" and "Stops this function here and goes back." or ("Stops this function and gives back " .. describe_value(val) .. ".")
  end
  if not out and code == "break" then out = "Jumps out of the loop straight away." end

  local name, op, amount = code:match("^([%w_%.%[%]\"']+)%s*([%+%-%*/])=%s*(.+)$")
  if not out and name then
    if op == "+" or op == "-" then out = ("Changes %s: %s it."):format(name, OPS[op]:format(amount))
    else out = ("Changes %s: %s it by %s."):format(name, OPS[op], amount) end
  end
  local is_local = code:match("^local%s+") ~= nil
  local rest = code:gsub("^local%s+", "")
  local lname, lval = rest:match("^([%w_%.%[%]\"', ]+)%s*=%s*(.+)$")
  if not out and lname and not lval:match("^=") then
    lname = lname:gsub("%s+$", "")
    if lname:find(",") then
      out = ("Stores several values at once: %s get %s."):format(lname, lval)
    else
      out = ("Stores %s in %s%s."):format(describe_value(lval), lname,
        is_local and " (a 'local' variable: it only exists inside this block)" or "")
    end
  elseif not out and is_local and rest:match("^[%w_, ]+$") then
    out = "Makes the local variable(s) " .. rest .. ", empty for now (nil)."
  end
  local call = not out and code:match("^([%w_%.:]+)%(")
  if call then
    local d = DOCS[call]
    if d then out = "Uses " .. call .. "(): " .. d[2]
    else out = "Runs your function " .. call .. "()." end
  end
  out = out or "A line of Lua. Try hovering the words in it: Kotatsu's own commands show what they do."

  -- add help for any Kotatsu command used inside the line (once each)
  local extra, seen = {}, {}
  for w in code:gmatch("([%a_][%w_]*)%s*%(") do
    if DOCS[w] and not seen[w] and not out:find(w .. "()", 1, true) then
      seen[w] = true
      extra[#extra + 1] = w .. "(): " .. DOCS[w][2]
    end
  end
  if #extra > 0 then out = out .. "\n\n" .. table.concat(extra, "\n") end
  if comment and comment ~= "" then out = out .. "\n\nThe note at the end says: " .. comment end
  return out
end

-- turn Lua's error words into friendlier ones
function tools.friendly(msg)
  local m = msg
  local what, at = m:match("'end' expected %(to close '(%w+)' at line (%d+)%)")
  if what then return ("The '%s' on line %s needs an 'end' to close it."):format(what, at) end
  if m:find("'end' expected") then return "An 'end' is missing here (every function, if, for and while needs one)." end
  if m:find("'then' expected") then return "An 'if' needs 'then' at the end of its line." end
  if m:find("'do' expected") then return "A 'for' or 'while' needs 'do' at the end of its line." end
  if m:find("unfinished string") then return "Some text is missing its closing quote mark." end
  if m:find("'=' expected") then return "Lua expected an '=' here (is a word misspelled?)." end
  local near = m:match("unexpected symbol near '(.-)'$") or m:match("unexpected symbol near (.-)$")
  if near then return "Lua didn't expect " .. near .. " here. A typo, or a missing bracket or operator?" end
  if m:find("'%)' expected") then return "A ')' is missing: every '(' needs a ')'." end
  if m:find("'}' expected") then return "A '}' is missing: every '{' needs a '}'." end
  if m:find("'<eof>' expected") then return "There's an extra 'end' (or something after the last 'end')." end
  return m
end

-- look for a typo without running anything. nil if the code looks fine
function tools.check(text, name)
  local ok, src = pcall(pre.process, text)
  if not ok then return { line = 1, message = tostring(src) } end
  local fn, err = loadstring(src, "=" .. (name or "code"))
  if fn then return nil end
  local line, msg = tostring(err):match(":(%d+): (.*)$")
  return { line = tonumber(line) or 1, message = tools.friendly(msg or tostring(err)), raw = err }
end

-- where is a function made? scripts = { path = lines (table of strings) }
function tools.find_definition(scripts, word)
  local pats = { "^%s*function%s+" .. word .. "%s*%(", "^%s*local%s+function%s+" .. word .. "%s*%(",
                 "^%s*function%s+[%w_]+[%.:]" .. word .. "%s*%(", "^%s*" .. word .. "%s*=%s*function",
                 "^%s*local%s+" .. word .. "%s*=" , "^%s*" .. word .. "%s*=" }
  for _, pat in ipairs(pats) do
    local paths = {}
    for p in pairs(scripts) do paths[#paths + 1] = p end
    table.sort(paths, function(a, b) return a == "main.lua" or (b ~= "main.lua" and a < b) end)
    for _, p in ipairs(paths) do
      for i, l in ipairs(scripts[p]) do
        if l:match(pat) then return p, i end
      end
    end
  end
  return nil
end

-- every line containing `text` (not case-sensitive): { { path =, line =, text = } }
function tools.search(scripts, text, limit)
  local out = {}
  if text == "" then return out end
  local q = text:lower()
  local paths = {}
  for p in pairs(scripts) do paths[#paths + 1] = p end
  table.sort(paths)
  for _, p in ipairs(paths) do
    for i, l in ipairs(scripts[p]) do
      if l:lower():find(q, 1, true) then
        out[#out + 1] = { path = p, line = i, text = l:gsub("^%s+", "") }
        if #out >= (limit or 200) then return out end
      end
    end
  end
  return out
end

return tools
