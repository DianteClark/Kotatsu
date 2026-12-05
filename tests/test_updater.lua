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
return passed, failed
