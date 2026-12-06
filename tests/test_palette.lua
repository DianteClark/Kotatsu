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

-- presets: screen sizes and colour sets
do
  local colours = require("runtime.palette")      -- (the colours, not the command palette above)
  local projects = require("app.projects")
  local Player = require("runtime.player")
  local gb = colours.preset("gameboy")
  local distinct = {}
  for _, h in ipairs(gb) do distinct[h] = true end
  local n = 0
  for _ in pairs(distinct) do n = n + 1 end
  check("Game Boy: 32 colour numbers, 4 shades", #gb == 32 and n == 4)
  check("dark stays dark", gb[1] == "0f380f" and gb[8] == "9bbc0f")
  check("Kotatsu preset is the default", colours.preset("kotatsu") == nil)
  local p = projects.create("Tiny", 8, { width = 128, height = 128, colors = gb })
  check("made at PICO-8 size", p.data.width == 128 and p.data.colors[1] == "0f380f")
  -- the starter fits any screen: run it and look for its writing (in the usual colours, where white is only 7)
  local tiny = projects.create("Tiny plain", 8, { width = 128, height = 128 })
  local g = Player.new(tiny)
  for _ = 1, 10 do g:tick() end
  g:render()
  check("starter runs at 128x128", not g.error)
  local idx = g:capture_indices()
  local lit = 0
  for i = 1, #idx do if idx:byte(i) == 7 then lit = lit + 1 end end
  check("starter's hello is on screen", lit > 20)
  projects.delete(tiny.id)
  colours.apply(p.data.colors)
  -- switching colours keeps colour numbers: a red (8) pixel becomes the new colour 8
  colours.apply(nil)
  local ed = require("app.editors.sprite").new(p)
  ed.current = 1
  ed:set(2, 2, 8)
  ed:apply_colors(colours.preset("mono"))
  local pr, pg, pb = ed:get(2, 2)
  local want = colours.color(8)
  check("pixel shows the new colour 8", math.abs(pr - want[1]) < 0.01 and math.abs(pg - want[2]) < 0.01 and math.abs(pb - want[3]) < 0.01)
  check("project remembers its colours", p.data.colors == colours.preset("mono"))
  colours.apply(nil)
  projects.delete(p.id)
end
return passed, failed
