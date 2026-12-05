-- Kotatsu preprocessor: "Lua with PICO-8 comforts".
--
--   x += 1        ->  x = x + (1)        (also -= *= /= %= ^= ..=)
--   a != b        ->  a ~= b
--
-- Everything else is plain Lua (LuaJIT / Lua 5.1). Line numbers never change,
-- so error messages still point at the right line of the user's code.

local lexer = require("runtime.lexer")
local pre = {}

local COMPOUND = { ["+="] = "+", ["-="] = "-", ["*="] = "*", ["/="] = "/",
                   ["%="] = "%", ["^="] = "^", ["..="] = ".." }
local BINARY = { ["+"] = 1, ["-"] = 1, ["*"] = 1, ["/"] = 1, ["%"] = 1, ["^"] = 1,
                 [".."] = 1, ["=="] = 1, ["~="] = 1, ["!="] = 1, ["<"] = 1, [">"] = 1,
                 ["<="] = 1, [">="] = 1, ["and"] = 1, ["or"] = 1 }
local UNARY = { ["-"] = 1, ["not"] = 1, ["#"] = 1 }
local OPEN = { ["("] = ")", ["["] = "]", ["{"] = "}" }

-- indices of tokens that aren't whitespace/comments
local function significant(tokens)
  local list = {}
  for i, t in ipairs(tokens) do
    if t.type ~= "ws" and t.type ~= "comment" then list[#list + 1] = i end
  end
  return list
end

-- from significant position p (an opening bracket) find the matching closer
local function match_forward(tokens, sig, p)
  local open = tokens[sig[p]].text
  local close = OPEN[open]
  local depth = 0
  for q = p, #sig do
    local t = tokens[sig[q]].text
    if t == open then depth = depth + 1
    elseif t == close then
      depth = depth - 1
      if depth == 0 then return q end
    end
  end
  return #sig
end

local function match_backward(tokens, sig, p)
  local close = tokens[sig[p]].text
  local open = close == ")" and "(" or close == "]" and "[" or "{"
  local depth = 0
  for q = p, 1, -1 do
    local t = tokens[sig[q]].text
    if t == close then depth = depth + 1
    elseif t == open then
      depth = depth - 1
      if depth == 0 then return q end
    end
  end
  return 1
end

-- start (significant index) of the assignment target that ends at p
local function lhs_start(tokens, sig, p)
  local k = p
  while k >= 1 do
    local t = tokens[sig[k]]
    if t.text == "]" then
      k = match_backward(tokens, sig, k) - 1          -- skip [index], continue with prefix
    elseif t.text == ")" then
      local o = match_backward(tokens, sig, k)
      local before = o > 1 and tokens[sig[o - 1]] or nil
      if before and (before.type == "name" or before.text == "]" or before.text == ")") then
        k = o - 1                                      -- call: f(x).y
      else
        return o                                       -- parenthesised prefix: (t).y
      end
    elseif t.type == "name" then
      local prev = k > 1 and tokens[sig[k - 1]] or nil
      if prev and (prev.text == "." or prev.text == ":") then
        k = k - 2
      else
        return k
      end
    else
      return k + 1
    end
  end
  return 1
end

-- last significant index of the expression starting at p
local function rhs_end(tokens, sig, p)
  local expect_operand = true
  local q = p
  local last = p - 1
  while q <= #sig do
    local t = tokens[sig[q]]
    if t.type == "eof" then break end
    if expect_operand then
      if UNARY[t.text] then
        q = q + 1
      elseif t.type == "name" or t.type == "number" or t.type == "string"
          or t.text == "nil" or t.text == "true" or t.text == "false" or t.text == "..." then
        last = q; q = q + 1; expect_operand = false
      elseif OPEN[t.text] then
        q = match_forward(tokens, sig, q); last = q; q = q + 1; expect_operand = false
      else
        break
      end
    else
      if BINARY[t.text] then
        q = q + 1; expect_operand = true
      elseif t.text == "(" or t.text == "[" or t.text == "{" then
        q = match_forward(tokens, sig, q); last = q; q = q + 1
      elseif t.type == "string" then
        last = q; q = q + 1
      elseif t.text == "." or t.text == ":" then
        q = q + 1                                     -- the name after it is consumed next loop
        if tokens[sig[q]] and tokens[sig[q]].type == "name" then last = q; q = q + 1 end
      else
        break
      end
    end
  end
  return last
end

local function text_between(tokens, a, b)
  local out = {}
  for i = a, b do out[#out + 1] = tokens[i].text end
  return table.concat(out)
end

function pre.process(src)
  local tokens = lexer.tokenize(src)
  for _, t in ipairs(tokens) do
    if t.text == "!=" then t.text = "~=" end
  end
  -- rewrite compound assignments, last one first so indices stay valid
  local changed = true
  while changed do
    changed = false
    local sig = significant(tokens)
    for p = #sig, 1, -1 do
      local tok = tokens[sig[p]]
      local op = COMPOUND[tok.text]
      if op then
        local ls = lhs_start(tokens, sig, p - 1)
        local re = rhs_end(tokens, sig, p + 1)
        local a, b = sig[ls], sig[p - 1]
        local lhs = text_between(tokens, a, b)
        local mid_ws = text_between(tokens, b + 1, sig[p] - 1)
        local rhs = re >= p + 1 and text_between(tokens, sig[p + 1], sig[re]) or "nil"
        local lead = text_between(tokens, sig[p] + 1, (sig[p + 1] or sig[p] + 1) - 1)
        local new = lhs .. mid_ws .. "=" .. lead .. lhs .. " " .. op .. " (" .. rhs .. ")"
        local stop = re >= p + 1 and sig[re] or sig[p]
        for i = stop, a + 1, -1 do table.remove(tokens, i) end
        tokens[a] = { type = "name", text = new, line = tokens[a].line }
        changed = true
        break
      end
    end
  end
  local out = {}
  for _, t in ipairs(tokens) do out[#out + 1] = t.text end
  return table.concat(out)
end

-- PICO-8 style token count: brackets close for free, as do , . : ; end local
local FREE = { [","] = 1, ["."] = 1, [":"] = 1, [";"] = 1, ["::"] = 1,
               [")"] = 1, ["]"] = 1, ["}"] = 1, ["end"] = 1, ["local"] = 1 }
function pre.count_tokens(src)
  local n = 0
  for _, t in ipairs(lexer.tokenize(src)) do
    if t.type ~= "ws" and t.type ~= "comment" and t.type ~= "eof" and not FREE[t.text] then
      n = n + 1
    end
  end
  return n
end

return pre
