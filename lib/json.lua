-- Small JSON encoder/decoder for Kotatsu project files (pretty-printed, stable key order).
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
                  ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return true, n
end

local function encode(v, indent, depth)
  local t = type(v)
  if t == "nil" then return "null"
  elseif t == "boolean" then return tostring(v)
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v % 1 == 0 and math.abs(v) < 1e15 then return string.format("%d", v) end
    return string.format("%.14g", v)
  elseif t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      return escapes[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif t == "table" then
    local pad = indent and ("\n" .. string.rep(indent, depth + 1)) or ""
    local close = indent and ("\n" .. string.rep(indent, depth)) or ""
    local arr, n = is_array(v)
    local parts = {}
    if arr then
      if n == 0 then return "[]" end
      -- short arrays of plain numbers stay on one line
      local flat = true
      for i = 1, n do if type(v[i]) == "table" then flat = false end end
      for i = 1, n do parts[i] = encode(v[i], indent, depth + 1) end
      if flat then return "[" .. table.concat(parts, ", ") .. "]" end
      return "[" .. pad .. table.concat(parts, "," .. pad) .. close .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    if #keys == 0 then return "{}" end
    for i, k in ipairs(keys) do
      local val = v[k]
      if val == nil then val = v[tonumber(k)] end
      parts[i] = encode(k) .. (indent and ": " or ":") .. encode(val, indent, depth + 1)
    end
    return "{" .. pad .. table.concat(parts, "," .. pad) .. close .. "}"
  end
  error("can't encode " .. t)
end

function json.encode(v, pretty)
  return encode(v, pretty and "  " or nil, 0)
end

-- decoder ------------------------------------------------------------------
local function decode_error(str, i, msg)
  error(("json: %s at character %d"):format(msg, i), 0)
end

local parse

local function skip(str, i)
  return str:find("[^ \t\r\n]", i) or #str + 1
end

local function parse_string(str, i)
  local out, j = {}, i + 1
  while true do
    local c = str:sub(j, j)
    if c == "" then decode_error(str, j, "unterminated string") end
    if c == '"' then return table.concat(out), j + 1 end
    if c == "\\" then
      local e = str:sub(j + 1, j + 1)
      local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
      if e == "u" then
        local code = tonumber(str:sub(j + 2, j + 5), 16) or 63
        if code < 128 then out[#out + 1] = string.char(code)
        else out[#out + 1] = "?" end
        j = j + 6
      else
        out[#out + 1] = map[e] or e; j = j + 2
      end
    else
      out[#out + 1] = c; j = j + 1
    end
  end
end

parse = function(str, i)
  i = skip(str, i)
  local c = str:sub(i, i)
  if c == "{" then
    local obj = {}
    i = skip(str, i + 1)
    if str:sub(i, i) == "}" then return obj, i + 1 end
    while true do
      local key; key, i = parse_string(str, skip(str, i))
      i = skip(str, i)
      if str:sub(i, i) ~= ":" then decode_error(str, i, "expected ':'") end
      obj[key], i = parse(str, i + 1)
      i = skip(str, i)
      local d = str:sub(i, i)
      if d == "}" then return obj, i + 1 end
      if d ~= "," then decode_error(str, i, "expected ',' or '}'") end
      i = i + 1
    end
  elseif c == "[" then
    local arr = {}
    i = skip(str, i + 1)
    if str:sub(i, i) == "]" then return arr, i + 1 end
    while true do
      arr[#arr + 1], i = parse(str, i)
      i = skip(str, i)
      local d = str:sub(i, i)
      if d == "]" then return arr, i + 1 end
      if d ~= "," then decode_error(str, i, "expected ',' or ']'") end
      i = i + 1
    end
  elseif c == '"' then
    return parse_string(str, i)
  elseif str:sub(i, i + 3) == "true" then return true, i + 4
  elseif str:sub(i, i + 4) == "false" then return false, i + 5
  elseif str:sub(i, i + 3) == "null" then return nil, i + 4
  else
    local num = str:match("^-?%d+%.?%d*[eE]?[%+%-]?%d*", i)
    if num and #num > 0 then return tonumber(num), i + #num end
    decode_error(str, i, "unexpected character")
  end
end

function json.decode(str)
  local ok, v = pcall(parse, str, 1)
  if ok then return v end
  return nil, v
end

return json
