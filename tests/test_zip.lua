local zip = require("lib.zip")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
check("crc32 of 'hello'", zip.crc32("hello") == 0x3610a686)
check("crc32 of empty", zip.crc32("") == 0)
local blob = zip.build({ { name = "a.txt", data = "hi" }, { name = "dir/b.txt", data = "there" } })
-- LÖVE can mount our zip and read the files back
local fd = love.filesystem.newFileData(blob, "test.zip")
check("mount our zip", love.filesystem.mount(fd, "ziptest"))
check("read file back", love.filesystem.read("ziptest/dir/b.txt") == "there")
return passed, failed
