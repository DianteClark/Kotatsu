-- command palette: fuzzy matching and the function list
local palette = require("app.palette")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

check("letters in order match", palette.match("exp lov", "Export .love file") ~= nil)
check("letters out of order don't", palette.match("lovexp", "Export .love file") == nil)
check("empty query matches all", palette.match("", "Anything") == 0)
local cmds = { { label = "Sprite tool: Pencil" }, { label = "Save everything" }, { label = "Go to Sprites" } }
local r = palette.filter(cmds, "save")
check("filter finds save", r[1] and r[1].label == "Save everything")
check("filter drops misses", #palette.filter(cmds, "zzz") == 0)
local fns = palette.functions({ "function _init()", "  x = 1", "end", "local function boom(a)", "player.hit = function(p)" })
check("finds 3 functions", #fns == 3)
check("function line numbers", fns[2].name == "boom" and fns[2].line == 4)
return passed, failed
