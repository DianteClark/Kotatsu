local json = require("lib.json")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

local data = { name = "My \"Game\"", width = 480, ratio = 0.5, list = { 1, 2, 3 },
               nested = { a = true, b = false }, empty = {} }
local back = json.decode(json.encode(data, true))
check("round trip name", back.name == data.name)
check("round trip number", back.width == 480 and back.ratio == 0.5)
check("round trip list", #back.list == 3 and back.list[3] == 3)
check("round trip nested", back.nested.a == true and back.nested.b == false)
check("decode error is reported", select(2, json.decode("{bad")) ~= nil)

return passed, failed
