-- Tests for the preprocessor and token counter.
-- Run with:  love . --test     (or any Lua 5.1+ with the repo on package.path)
local pre = require("runtime.preprocess")

local cases = {
  { "x += 1", "x = x + (1)" },
  { "x+=1", "x=x + (1)" },
  { "p.x -= 2 * dt", "p.x = p.x - (2 * dt)" },
  { "t[i].hp -= dmg + 1", "t[i].hp = t[i].hp - (dmg + 1)" },
  { "s ..= \"!\"", "s = s .. (\"!\")" },
  { "if btn(0) then px -= 1.5 end", "if btn(0) then px = px - (1.5) end" },
  { "b.x += b.dx b.y += b.dy", "b.x = b.x + (b.dx) b.y = b.y + (b.dy)" },
  { "e.x += (px+12 > e.x) and 1.8 or -1.8", "e.x = e.x + ((px+12 > e.x) and 1.8 or -1.8)" },
  { "score += 100*level\nlevel += 1", "score = score + (100*level)\nlevel = level + (1)" },
  { "x *= f(a, b)", "x = x * (f(a, b))" },
  { "obj:get().n += 1", "obj:get().n = obj:get().n + (1)" },
  { "if a != b then end", "if a ~= b then end" },
  { "-- x += 1 stays a comment", "-- x += 1 stays a comment" },
  { "s = \"a += b\"", "s = \"a += b\"" },
  { "v += -1", "v = v + (-1)" },
  { "n %= #list", "n = n % (#list)" },
  { "x += y\n  return", "x = x + (y)\n  return" },
}

local passed, failed = 0, 0
for _, c in ipairs(cases) do
  local got = pre.process(c[1])
  if got == c[2] then
    passed = passed + 1
  else
    failed = failed + 1
    print(("FAIL  %q\n   got      %q\n   expected %q"):format(c[1], got, c[2]))
  end
end

-- line numbers must be preserved
local src = "a = 1\nb += 2\nc += 3 +\n 4\nd = 5"
local out = pre.process(src)
local function count_lines(s) local n = 1 for _ in s:gmatch("\n") do n = n + 1 end return n end
if count_lines(out) == count_lines(src) then passed = passed + 1
else failed = failed + 1; print("FAIL line count changed:\n" .. out) end

-- token counting (PICO-8 style)
local tc = {
  { "x = 1", 3 },
  { "print(\"hi\")", 3 },          -- print ( "hi"   -- closing ) is free
  { "local a, b = 1, 2", 5 },       -- local and commas are free
  { "if x then y() end", 5 },       -- if x then y (    -- ) and end free
}
for _, c in ipairs(tc) do
  local got = pre.count_tokens(c[1])
  if got == c[2] then passed = passed + 1
  else failed = failed + 1; print(("FAIL tokens %q got %d expected %d"):format(c[1], got, c[2])) end
end

return passed, failed
