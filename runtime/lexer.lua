-- Kotatsu lexer: splits Lua source into tokens WITHOUT losing anything.
-- Concatenating every token's .text gives back the exact original source,
-- so the preprocessor can rewrite a few tokens and keep line numbers intact.
--
-- Token types: "ws" (spaces/newlines), "comment", "name", "keyword",
-- "number", "string", "op", "eof"

local lexer = {}

local KEYWORDS = {}
for w in ([[and break do else elseif end false for function goto if in
local nil not or repeat return then true until while]]):gmatch("%a+") do
  KEYWORDS[w] = true
end
lexer.KEYWORDS = KEYWORDS

-- longest operators first
local OPS = {
  "...", "..=", "==", "~=", "!=", "<=", ">=", "..", "::", "//",
  "+=", "-=", "*=", "/=", "%=", "^=",
  "+", "-", "*", "/", "%", "^", "#", "&", "~", "|", "<", ">", "=",
  "(", ")", "{", "}", "[", "]", ";", ":", ",", ".",
}

-- returns the index just past a long bracket starting at i ("[[", "[=[", ...), or nil
local function long_bracket(src, i)
  local eqs = src:match("^%[(=*)%[", i)
  if not eqs then return nil end
  local close = "]" .. eqs .. "]"
  local _, e = src:find(close, i + #eqs + 2, true)
  return (e or #src) + 1
end

function lexer.tokenize(src)
  local tokens = {}
  local i, n = 1, #src
  local line = 1
  local function push(type, text)
    tokens[#tokens + 1] = { type = type, text = text, line = line }
    for _ in text:gmatch("\n") do line = line + 1 end
  end

  while i <= n do
    local c = src:sub(i, i)
    -- whitespace
    local ws = src:match("^%s+", i)
    if ws then
      push("ws", ws); i = i + #ws
    -- comments
    elseif src:sub(i, i + 1) == "--" then
      local stop = long_bracket(src, i + 2)
      if stop then
        push("comment", src:sub(i, stop - 1)); i = stop
      else
        local e = src:find("\n", i, true) or (n + 1)
        push("comment", src:sub(i, e - 1)); i = e
      end
    -- long strings
    elseif c == "[" and long_bracket(src, i) then
      local stop = long_bracket(src, i)
      push("string", src:sub(i, stop - 1)); i = stop
    -- quoted strings
    elseif c == '"' or c == "'" then
      local j = i + 1
      while j <= n do
        local d = src:sub(j, j)
        if d == "\\" then j = j + 2
        elseif d == c or d == "\n" then break
        else j = j + 1 end
      end
      push("string", src:sub(i, math.min(j, n))); i = j + 1
    -- numbers (hex, decimals, exponents)
    elseif c:match("%d") or (c == "." and src:sub(i + 1, i + 1):match("%d")) then
      local num = src:match("^0[xX][%x%.]+[pP][%+%-]?%d+", i)
        or src:match("^0[xX][%x%.]+", i)
        or src:match("^%d*%.?%d*[eE][%+%-]?%d+", i)
        or src:match("^%d*%.?%d*", i)
      push("number", num); i = i + #num
    -- names and keywords
    elseif c:match("[%a_]") then
      local name = src:match("^[%w_]+", i)
      push(KEYWORDS[name] and "keyword" or "name", name); i = i + #name
    else
      local matched
      for _, op in ipairs(OPS) do
        if src:sub(i, i + #op - 1) == op then matched = op; break end
      end
      matched = matched or c   -- unknown character: pass it through
      push("op", matched); i = i + #matched
    end
  end
  push("eof", "")
  return tokens
end

return lexer
