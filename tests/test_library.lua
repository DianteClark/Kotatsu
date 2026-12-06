-- the Library: names for things, where they're used, safe rename and delete, asset packs and templates
local projects = require("app.projects")
local assets = require("runtime.assets")
local library = require("app.library")
local history = require("app.history")
local Player = require("runtime.player")
local json = require("lib.json")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
local function painted(pl) local idx = pl:capture_indices(); return #idx - select(2, idx:gsub("%z", "")) end
local function find(list, n) for _, it in ipairs(list) do if it.n == n then return it end end end

-- a little project: sprite 1, sprite 2 (only on the map), a 2x2 sprite at 4, one sound
local p = projects.create("Library test", 16)
local sheet = assets.load_sheet_data(p.dir, assets.sheet_size_for(16))
local cols = sheet:getWidth() / 16
local function fill(n, w, h, r)
  local x0, y0 = (n % cols) * 16, math.floor(n / cols) * 16
  for y = y0, y0 + h * 16 - 1 do for x = x0, x0 + w * 16 - 1 do sheet:setPixel(x, y, r, 0, 0, 1) end end
end
fill(1, 1, 1, 1); fill(2, 1, 1, 0.5); fill(4, 2, 2, 0.8)
assets.save_sheet_data(p.dir, sheet)
assets.save_sprite_info(p.dir, { [1] = 3 }, {}, nil, { [4] = { 2, 2 } })
local m = assets.new_map(10, 10)
m.layers[1].tiles[1], m.layers[1].tiles[2] = 2, 2
assets.save_map(p.dir, m)
love.filesystem.write(p.dir .. "/sfx.json", json.encode({ sfx = { ["3"] = { speed = 8, notes = { { 30, 3, 5, 0 }, { 32, 3, 5, 0 } } } } }))
love.filesystem.createDirectory(p.dir .. "/lib")
love.filesystem.write(p.dir .. "/lib/extra.lua", "function boom() sfx(3) end\n")
love.filesystem.write(p.dir .. "/main.lua", table.concat({
  "function _draw()",
  "  cls()",
  "  spr(1, 10, 10)",
  "  -- spr(2, 0, 0)",
  '  spr("sprite_4", 20, 20)',
  "end",
}, "\n"))

local items = library.items(p)
check("items: the sprites that have pixels", find(items.sprites, 1) and find(items.sprites, 2) and find(items.sprites, 4)
  and not find(items.sprites, 5) and not find(items.sprites, 3))
check("items: a big sprite is one thing", find(items.sprites, 4).w == 2 and not find(items.sprites, 4 + cols))
check("items: automatic names", find(items.sprites, 1).name == "sprite_1" and not find(items.sprites, 1).named)
check("items: sounds", find(items.sfx, 3) and #items.sfx == 1)
check("scripts: folders too", #library.scripts(p.dir) == 2)

local function texts(list) local t = {} for _, u in ipairs(list) do t[#t + 1] = u.text end return table.concat(t, "|") end
check("used by: code", texts(library.used_by(p, "sprites", 1)) == "main.lua line 3")
check("used by: map, not comments", texts(library.used_by(p, "sprites", 2)) == "map: 2 tiles")
check("used by: automatic name in code", texts(library.used_by(p, "sprites", 4)) == "main.lua line 5")
check("used by: sounds in other scripts", texts(library.used_by(p, "sfx", 3)) == "lib/extra.lua line 1")

-- taking a sprite off the map
local m2 = assets.new_map(10, 10)
m2.layers[1].tiles[5] = 1
assets.save_map(p.dir, m2, "cave")
check("clear from map: every scene", library.clear_from_map(p, 2) == 2 and library.clear_from_map(p, 1) == 1
  and texts(library.used_by(p, "sprites", 2)) == "" and find(library.items(p).sprites, 2))
m = assets.new_map(10, 10)
m.layers[1].tiles[1], m.layers[1].tiles[2] = 2, 2
assets.save_map(p.dir, m)

-- names
check("name: letters only", not library.check_name(p, "sprites", 4, "2bad"))
check("name: not another's automatic name", not library.check_name(p, "sprites", 4, "sprite_9"))
local ok, changed = library.rename(p, "sprites", 4, "door")
check("rename: code follows", ok and changed == 1 and love.filesystem.read(p.dir .. "/main.lua"):find('spr("door", 20, 20)', 1, true))
check("rename: saved", assets.load_names(p.dir).sprites.door == 4)
check("name: taken", not library.check_name(p, "sprites", 1, "door"))
library.rename(p, "sprites", 4, "gate")
check("rename again: code follows", love.filesystem.read(p.dir .. "/main.lua"):find('spr("gate", 20, 20)', 1, true)
  and assets.load_names(p.dir).sprites.door == nil)
check("used by: own name", texts(library.used_by(p, "sprites", 4)) == "main.lua line 5")
library.rename(p, "sfx", 3, "boom")

-- the game sees the names
love.filesystem.write(p.dir .. "/main.lua", 'function _draw()\n  cls()\n  spr("gate", 20, 20)\n  sfx("boom")\n  x = fget("sprite_1")\nend\n')
local pl = Player.new(p)
pl:tick(); pl:render()
check("game: spr and sfx by name", not pl.error and pl.env.x == 3)
check("game: a big sprite drawn by name", painted(pl) > 32 * 32 - 10)
pl:stop_audio()
love.filesystem.write(p.dir .. "/main.lua", 'function _draw()\n  spr("nope", 0, 0)\nend\n')
local bad = Player.new(p)
bad:tick(); bad:render()
check("game: an unknown name is a friendly error", bad.error and bad.error.message:find("no sprite called", 1, true))

-- delete (a copy goes in the time machine first)
local before = #history.list(p)
library.delete(p, "sprites", 2)
check("delete: gone", not find(library.items(p).sprites, 2) and #history.list(p) > before)
library.delete(p, "sprites", 4)
local _, _, sizes = assets.load_sprite_info(p.dir)
check("delete: a big sprite, all of it", not sizes[4] and not find(library.items(p).sprites, 4 + 1)
  and assets.load_names(p.dir).sprites.gate == nil)
fill(4, 2, 2, 0.8)
assets.save_sheet_data(p.dir, sheet)
assets.save_sprite_info(p.dir, { [1] = 3 }, {}, nil, { [4] = { 2, 2 } })
library.rename(p, "sprites", 4, "gate")

-- packs
local path = library.save_pack(p, { sprites = { 1, 4 }, sfx = { 3 } }, "Forest Bits")
check("pack: saved", love.filesystem.getInfo(path) and path == "packs/forest-bits.kpack")
local listed = false
for _, n in ipairs(library.pack_list()) do if n == "forest-bits" then listed = true end end
check("pack: listed", listed)
local q = projects.create("Pack target", 8)
love.filesystem.write(q.dir .. "/sfx.json", json.encode({ sfx = { ["0"] = { speed = 8, notes = { { 30, 3, 5, 0 } } } } }))
local sum = library.add_pack(q, path)
check("pack: added", sum and sum.sprites == 2 and sum.sfx == 1)
local qn = assets.load_names(q.dir)
check("pack: names come along", qn.sprites.gate and qn.sfx.boom == 1 and qn.sprites.forest_bits_1)
local _, _, qsizes = assets.load_sprite_info(q.dir)
check("pack: 16px sprites become 2x2 in an 8px project", qsizes[qn.sprites.forest_bits_1] and qsizes[qn.sprites.forest_bits_1][1] == 2
  and qsizes[qn.sprites.gate][1] == 4)
check("pack: sprite 0 stays empty", qn.sprites.forest_bits_1 ~= 0)
love.filesystem.write(q.dir .. "/main.lua", 'function _draw()\n  cls()\n  spr("gate", 0, 0)\nend\n')
local qp = Player.new(q)
qp:tick(); qp:render()
check("pack: the game draws it by name", not qp.error and painted(qp) > 32 * 32 - 10)
qp:stop_audio()
local sum2 = library.add_pack(q, path)
check("pack: added twice gets new names", sum2 and assets.load_names(q.dir).sprites.gate_2)
check("pack: not a pack", not library.add_pack(q, "nothing-here.kpack"))
love.filesystem.remove(path)

-- templates
local id = library.save_template(p, "My Platformer")
local found
for _, t in ipairs(library.templates()) do if t.id == id then found = t end end
check("template: saved", found and found.name == "My Platformer")
local np = library.from_template(id, "From a template")
check("template: new project from it", np.data.name == "From a template" and np.id ~= p.id
  and love.filesystem.read(np.dir .. "/main.lua") == love.filesystem.read(p.dir .. "/main.lua")
  and assets.load_names(np.dir).sprites.gate == 4)
library.delete_template(id)
found = nil
for _, t in ipairs(library.templates()) do if t.id == id then found = t end end
check("template: deleted", not found)

for _, x in ipairs({ p, q, np }) do projects.delete(x.id) end
return passed, failed
