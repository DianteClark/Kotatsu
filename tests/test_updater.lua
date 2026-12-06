-- updates: version comparing and checking a download really is Kotatsu
local updater = require("app.updater")
local zip = require("lib.zip")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

check("0.11.0 > 0.10.0", updater.newer("0.11.0", "0.10.0"))
check("0.10.0 > 0.9.9 (numbers, not letters)", updater.newer("0.10.0", "0.9.9"))
check("v1.0 > 0.99.9", updater.newer("v1.0", "0.99.9"))
check("same is not newer", not updater.newer("0.10.0", "0.10.0"))
check("older is not newer", not updater.newer("0.9.0", "0.10.0"))

love.filesystem.createDirectory("test-updates")
local good = zip.build({ { name = "main.lua", data = "-- hi" },
                         { name = "app/projects.lua", data = 'projects.VERSION = "1.2.3"' } })
love.filesystem.write("test-updates/good.love", good)
check("a real Kotatsu download passes", updater.verify("test-updates/good.love", "1.2.3"))
check("wrong version fails", not updater.verify("test-updates/good.love", "1.2.4"))
love.filesystem.write("test-updates/html.love", "<html>rate limited</html>")
check("a web page instead of a .love fails", not updater.verify("test-updates/html.love", "1.2.3"))
local nomain = zip.build({ { name = "app/projects.lua", data = 'projects.VERSION = "1.2.3"' } })
love.filesystem.write("test-updates/nomain.love", nomain)
check("no main.lua fails", not updater.verify("test-updates/nomain.love", "1.2.3"))
check("running from source never self-updates", not updater.can_update())

-- Windows: building a fresh Kotatsu.exe (base exe + kotatsu.love) next to the old one, and the swap helper
local dir = love.filesystem.getSaveDirectory() .. "/test-updates"
local exe = dir .. "/Kotatsu.exe"
local fh = io.open(exe, "wb"); fh:write("MZ-old"); fh:close()
local base = "MZ" .. string.rep("b", 20000)
local good_love = zip.build({ { name = "main.lua", data = "-- hi" } })
local newp = updater.write_new_exe(exe, base, good_love)
local got = newp and io.open(newp, "rb")
local bytes = got and got:read("*a")
if got then got:close() end
check("new exe = base + love", bytes == base .. good_love)
check("not an exe refused", updater.write_new_exe(exe, "hello", good_love) == nil)
check("not a love refused", updater.write_new_exe(exe, base, "nope") == nil)
check("unwritable folder refused", updater.write_new_exe("/no/such/folder/Kotatsu.exe", base, good_love) == nil)
local bat = updater.swap_script("C:\\My Games\\Kotatsu.exe.new", "C:\\My Games\\Kotatsu.exe")
check("swap script moves the new exe in", bat:find('move /y "C:\\My Games\\Kotatsu.exe.new" "C:\\My Games\\Kotatsu.exe"', 1, true) ~= nil)
check("swap script gives up and tidies itself", bat:find("geq 90", 1, true) and bat:find('del "%~f0"', 1, true) and bat:find("\r\n", 1, true))
local launched
check("helper starts when a new exe waits", updater.on_quit(function(p) launched = p end, exe) and launched ~= nil
  and launched:match("swap%-exe%.cmd$") and love.filesystem.read("updates/swap-exe.cmd"):find(exe, 1, true))
os.remove(newp)
launched = nil
check("no helper when nothing waits", not updater.on_quit(function(p) launched = p end, exe) and launched == nil)
os.remove(exe)
check("not on Windows: nothing to refresh", updater.exe_path() == nil and not updater.refresh_exe("9.9.9", "x"))

-- the finished base-exe download is handled without errors (no exe here, so nothing is written)
local ch = love.thread.newChannel()
ch:push("offline")
updater.state.exe_job = { job = { channel = ch, thread = { getError = function() end } }, exe = exe, version = "9.9.9", love_file = "x" }
local okc = pcall(updater.update)
check("update() handles the exe job", okc and updater.state.exe_job == nil)
return passed, failed
