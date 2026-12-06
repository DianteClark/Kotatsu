-- the code editor itself: edit all copies (Ctrl+D), folding, replace, typo check
local ui = require("ui.ui")
local Code = require("app.editors.code")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
love.filesystem.write("editor-test.lua", "coins = 1\nprint(coins, coins)\nfunction f()\n  x = coins\nend\n")
local ed = Code.new("editor-test.lua")
local function press(key, ctrl)
  ui.mods = ctrl and { lctrl = true } or {}
  ed:keypressed(key)
  ui.mods = {}
end

-- select "coins" on line 1, then Ctrl+D three times picks the other three copies
ed.ay, ed.ax, ed.cy, ed.cx = 1, 0, 1, 5
press("d", true); press("d", true); press("d", true)
check("three more copies", ed.multi and #ed.multi == 3)
ed:textinput("g"); ed:textinput("e"); ed:textinput("m")
check("all copies changed", ed.lines[1] == "gem = 1" and ed.lines[2] == "print(gem, gem)" and ed.lines[4] == "  x = gem")
press("backspace")
check("backspace in every copy", ed.lines[2] == "print(ge, ge)" and ed.lines[4] == "  x = ge")
press("escape")
check("escape stops", ed.multi == nil)
press("z", true)
check("undo brings it back in one step", ed.lines[2] == "print(gem, gem)")

-- folding hides the function body
ed:toggle_fold(3)
local rows = ed:visible_rows()
check("fold hides the body", #rows == #ed.lines - 1 and not ed.row_of[4])
ed:toggle_fold(3)
check("unfold shows it", #ed:visible_rows() == #ed.lines)

-- replace all
ed.find = { text = "GEM", replace = { text = "coin" } }
check("replace all counts", ed:replace_all() == 4 and ed.lines[2] == "print(coin, coin)")

-- Ctrl+D without a selection still duplicates the line
ed.ay, ed.ax, ed.cy, ed.cx = nil, nil, 1, 0
local n = #ed.lines
press("d", true)
check("duplicate line", #ed.lines == n + 1 and ed.lines[2] == ed.lines[1])
-- matching brackets: the one by the cursor and its partner, across lines too
ed.lines = { "x = max(a, (b + 1))", "t = {", "  1, 2", "}", "y = (1" }
ed.ay, ed.ax = nil, nil
ed.cy, ed.cx = 1, 7          -- cursor just before "(" after max
local a, b = ed:bracket_pair()
check("finds the partner", a and b and a[2] == 8 and b[1] == 1 and b[2] == 19)
ed.cy, ed.cx = 1, 17         -- just before the inner ")"
a, b = ed:bracket_pair()
check("from a closing bracket", a and b and a[2] == 18 and b[2] == 12)
ed.cy, ed.cx = 4, 1          -- just after "}"
a, b = ed:bracket_pair()
check("across lines", a and b and b[1] == 2 and b[2] == 5)
ed.cy, ed.cx = 5, 4
a, b = ed:bracket_pair()
check("missing partner", a and b == nil)
ed.cy, ed.cx = 3, 0
check("no bracket by the cursor", ed:bracket_pair() == nil)

-- My snippets: saved for every project; typing a name and Tab puts it in (indented like the line)
local snippets = require("app.snippets")
check("clean names", snippets.clean_name("screen shake!") == "screen_shake" and snippets.clean_name("  ") == nil)
for _, sn in ipairs(snippets.list()) do if sn.name:match("^test_") then snippets.delete(sn.name) end end
check("save", snippets.save("test_shake", "-- shake the screen\nshake = 4\nfor i = 1, 3 do\n  x = i\nend") == "test_shake")
check("no doubles", snippets.save("test_shake", "x = 1") == nil)
check("no empty code", snippets.save("test_empty", "  \n") == nil)
local found
for _, sn in ipairs(snippets.list()) do if sn.name == "test_shake" then found = sn end end
check("listed with its first comment", found and found.about == "shake the screen")
ed.lines = { "function _update()", "  test_shake", "end" }
ed.ay, ed.ax, ed.cy, ed.cx = nil, nil, 2, #"  test_shake"
ed.readonly = false
press("tab")
check("tab puts the snippet in", ed.lines[2] == "  -- shake the screen" and ed.lines[3] == "  shake = 4" and ed.lines[5] == "    x = i"
  and ed.lines[6] == "  end" and ed.lines[7] == "end")
ed.lines = { "  test_sh" }
ed.cy, ed.cx = 1, #"  test_sh"
ed:update_complete()
local offered
for _, it in ipairs(ed.complete and ed.complete.list or {}) do if it.word == "test_shake" and it.kind == "snippet" then offered = true end end
check("autocomplete offers it", offered)
check("rename", snippets.rename("test_shake", "test wobble") == "test_wobble" and snippets.get("test_shake") == nil)
snippets.delete("test_wobble")
check("deleted", snippets.get("test_wobble") == nil)
return passed, failed
