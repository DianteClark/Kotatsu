-- the in-app guide (reading GUIDE.md), jam ideas, and lessons (every answer passes, every starter doesn't)
local guide = require("app.guide")
local lessons = require("app.lessons")
local projects = require("app.projects")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

-- reading the guide
local chapters = guide.chapters()
check("guide has many chapters", #chapters > 40)
check("first chapter is the welcome", chapters[1].title == "Welcome")
local loop
for _, c in ipairs(chapters) do if c.title:find("The loop", 1, true) then loop = c end end
check("finds chapter 1", loop and loop.part == "Part 1: Lua from zero")
local kinds = {}
for _, c in ipairs(chapters) do for _, b in ipairs(c.blocks) do kinds[b.kind] = true end end
check("code, lists, tables, headings", kinds.code and kinds.li and kinds.table and kinds.p)
local no_emoji = true
for _, c in ipairs(chapters) do
  for _, b in ipairs(c.blocks) do
    if b.text and b.text:find("[\240-\244]") then no_emoji = false end
  end
end
check("no emoji left (the fonts can't draw them)", no_emoji)
local small = guide.parse("# Kotatsu\n\nhi there\n\n# Part 1: A\n\n## One\n\n- a\n  more\n- b\n\n```lua\nx = 1\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n## Two\n> note\n> more\n")
check("parse: chapters", #small == 3 and small[2].title == "One" and small[2].part == "Part 1: A")
check("parse: list carries on", small[2].blocks[1].text == "a more")
check("parse: code", small[2].blocks[3].kind == "code" and small[2].blocks[3].text == "x = 1" and small[2].blocks[3].lang == "lua")
check("parse: table", small[2].blocks[4].kind == "table" and #small[2].blocks[4].rows == 2 and small[2].blocks[4].rows[2][2] == "2")
check("parse: quote", small[3].blocks[1].kind == "quote" and small[3].blocks[1].text == "note more")
local runs = guide.runs("press **Play** or `F5`, see [docs](http://x) *now*")
check("runs", #runs == 8 and runs[2][2] == "bold" and runs[4][1] == "F5" and runs[6][2] == "link" and runs[6][3] == "http://x" and runs[8][2] == "soft")

-- searching
local found = guide.search("gravity")
check("search finds gravity first", found[1] and found[1].title:lower():find("gravity") ~= nil)
check("search for nonsense", #guide.search("zzqqxx") == 0)
check("empty search lists all", #guide.search("") == #chapters)

-- jam ideas
local seq = { 1, 1, 1, 2, 2, 2 }
local k = 0
local function rand(n) k = k + 1; return math.min(n, seq[k] or 1) end
local a = guide.jam_idea(nil, nil, rand)
check("jam idea has 3 parts", a.theme and a.twist and a.limit)
local b = guide.jam_idea(a, { theme = true })
check("keeps the locked part", b.theme == a.theme)
check("jam text", guide.jam_text(a):find("Twist:", 1, true) ~= nil)

-- comments are ignored by checks
check("strip comments", lessons.strip_comments('x = 1 -- hi\ns = "a -- b" -- c\n--[[ long\n]] y') == 'x = 1 \ns = "a -- b" \n y')

-- every lesson: the starter doesn't pass step 1; each answer passes its step and all the steps before it
for _, l in ipairs(lessons.LIST) do
  local p = lessons.start(l.id)
  check(l.id .. ": project made", p.data.lesson.id == l.id and love.filesystem.read(p.dir .. "/main.lua") == l.starter)
  local ok = lessons.check(l.steps[1], p)
  check(l.id .. ": starter isn't done yet", not ok)
  for n, step in ipairs(l.steps) do
    love.filesystem.write(p.dir .. "/main.lua", step.answer)
    for m = 1, n do
      local pass, hint = lessons.check(l.steps[m], p)
      check(("%s: answer %d passes step %d %s"):format(l.id, n, m, hint or ""), pass)
    end
  end
  projects.delete(p.id)
end

-- a broken game gives a friendly message, not a crash
local p = lessons.start("moving")
love.filesystem.write(p.dir .. "/main.lua", "function _init() x = 20 end\nfunction _update() x += nil end\n")
local ok, hint = lessons.check(lessons.LIST[3].steps[1], p)
check("error becomes a hint", not ok and hint:find("line 2", 1, true) ~= nil)
love.filesystem.write(p.dir .. "/main.lua", "function _init( x = 20 end")
ok, hint = lessons.check(lessons.LIST[3].steps[1], p)
check("typo becomes a hint", not ok and hint ~= nil)
projects.delete(p.id)

-- checks work even while an editor panel is clipping the drawing (the guide checks from inside its panel)
p = lessons.start("hello")
love.filesystem.write(p.dir .. "/main.lua", lessons.LIST[1].steps[1].answer)
love.graphics.setScissor(0, 0, 10, 10)
ok = lessons.check(lessons.LIST[1].steps[1], p)
love.graphics.setScissor()
check("check ignores the panel's clipping", ok)
projects.delete(p.id)

-- starting a jam project: the idea goes at the top of main.lua, and the timer is set
local Panel = require("app.guide_panel")
local opened
local here = projects.create("jam test")
local fake_ws = { project = here, save_all = function() end, app = { open_project = function(_, np) opened = np end } }
local panel = Panel.new(fake_ws)
panel.idea = { theme = "a lighthouse", twist = "one button only", limit = "only 4 colours" }
panel.jam_minutes = 30
panel:start_jam()
check("jam project opened", opened and opened.data.name == "Lighthouse")
check("jam idea in the code", opened and love.filesystem.read(opened.dir .. "/main.lua"):find("twist: one button only", 1, true) ~= nil)
check("jam timer set", opened and math.abs(opened.data.jam.ends - os.time() - 1800) < 5)
projects.delete(here.id)
if opened then projects.delete(opened.id) end

lessons.mark_done("hello")
check("progress kept", lessons.done().hello == true)
return passed, failed
