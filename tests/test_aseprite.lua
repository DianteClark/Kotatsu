-- Aseprite files: reading layers/frames/tags, and importing them into the sprite sheet
local aseprite = require("lib.aseprite")
local palette = require("runtime.palette")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
local function is_red(r, g, b, a) return a > 0.9 and r > 0.9 and g < 0.1 and math.abs(b - 77 / 255) < 0.02 end

local hero = aseprite.read(love.filesystem.read("tests/fixtures/hero.aseprite"))
check("size", hero.width == 16 and hero.height == 16)
check("3 frames", #hero.frames == 3)
check("durations", hero.frames[1].duration == 100 and hero.frames[2].duration == 200)
check("walk tag", hero.tags[1] and hero.tags[1].name == "walk" and hero.tags[1].from == 1 and hero.tags[1].to == 3)
check("frame 1 red square", is_red(hero.frames[1].image:getPixel(2, 2)))
check("hidden layer + hidden group stay hidden", select(4, hero.frames[1].image:getPixel(10, 10)) == 0)
check("frame 2 (compressed) moved right", is_red(hero.frames[2].image:getPixel(6, 2))
      and select(4, hero.frames[2].image:getPixel(2, 2)) == 0)
check("frame 3 (linked) = frame 1", is_red(hero.frames[3].image:getPixel(2, 2)))

local big = aseprite.read(love.filesystem.read("tests/fixtures/big.aseprite"))
local r, g, b = big.frames[1].image:getPixel(0, 0)
check("indexed colours", big.width == 32 and math.abs(b - 1) < 0.01 and math.abs(g - 173 / 255) < 0.01)
check("indexed see-through", select(4, big.frames[1].image:getPixel(0, 12)) == 0)
check("not an aseprite file", not pcall(aseprite.read, "hello there, definitely not a picture"))

-- importing into a project's sprite sheet
local projects = require("app.projects")
local Sprite = require("app.editors.sprite")
local ed = Sprite.new(projects.from_example("cozy-steam"))
local msg = ed:import_art(love.filesystem.read("tests/fixtures/hero.aseprite"), "hero.aseprite", { at = 40 })
check("import message", msg and msg:find("3 frame") ~= nil)
local a = ed.anims.walk
check("tag became an animation", a and a.start == 40 and a.frames == 3 and a.speed == 8)
local ox, oy = ed:origin(41)
local c8 = palette.rgb[8]
local pr, pg, pb = ed.data:getPixel(ox + 3, oy + 2)
check("pixels landed in sprite 41 as palette red", math.abs(pr - c8[1]) < 0.01 and math.abs(pg - c8[2]) < 0.01)

local msg2, info = ed:import_art(love.filesystem.read("tests/fixtures/big.aseprite"), "big.aseprite", { at = 50 })
check("32x16 = 2x1 cells", info and info.w == 2 and info.h == 1)
check("message says how to draw it", msg2 and msg2:find("spr(50, x, y, 2, 1)", 1, true) ~= nil)
local cols = ed:cols()
local nope, err = ed:import_art(love.filesystem.read("tests/fixtures/big.aseprite"), "big.aseprite", { at = cols - 1 })
check("too far right is refused kindly", nope == nil and err:find("further left") ~= nil)

-- no spot given and the selected sprite is already drawn on: it finds empty space instead of painting over it
local ed2 = Sprite.new(projects.from_example("meadow"))
ed2.current = 1
local before = ed2.empty_cells(ed2)
local _, info3 = ed2:import_art(love.filesystem.read("tests/fixtures/big.aseprite"), "big.aseprite")
check("doesn't paint over sprite 1", info3 and info3.at ~= 1 and before[info3.at] and before[info3.at + 1])

-- a 2x2-cell animation steps 2 cells per frame
local four = { width = 32, height = 32, tags = { { name = "spin", from = 1, to = 2 } }, frames = {} }
for i = 1, 2 do four.frames[i] = { image = love.image.newImageData(32, 32), duration = 100 } end
local old = Sprite.read_art
Sprite.read_art = function() return four end
ed:import_art("", "spin.aseprite", { at = 64 })
Sprite.read_art = old
check("big animation steps by width", ed.anims.spin and ed.anims.spin.step == 2 and ed.anims.spin.w == 2)
-- drop a file on the workspace, then "save it again in Aseprite" and watch it update
local Workspace = require("app.workspace")
local proj = projects.from_example("cozy-steam")
local ws = Workspace.new({ go_home = function() end }, proj)
local tmp = love.filesystem.getSaveDirectory() .. "/dropped-hero.aseprite"
local function write_real(path, data) local f = io.open(path, "wb"); f:write(data); f:close() end
write_real(tmp, love.filesystem.read("tests/fixtures/hero.aseprite"))
local fake = { getFilename = function() return tmp end, open = function() end, close = function() end,
               read = function() return love.filesystem.read("tests/fixtures/hero.aseprite") end }
ws.sprites.current = 20
ws:filedropped(fake)
check("drop switches to sprites", ws.tab == "sprites")
check("drop links the file", proj.data.art_links and proj.data.art_links[1].at == 20)
check("drop made the animation", ws.sprites.anims.walk and ws.sprites.anims.walk.start == 20)
-- now the file changes on disk: the indexed picture instead
write_real(tmp, love.filesystem.read("tests/fixtures/big.aseprite"))
ws:check_art_links()
local bx, by = ws.sprites:origin(20)
local _, _, bb, ba = ws.sprites.data:getPixel(bx + 1, by + 1)
check("changed file re-imported at the same spot", ba == 1 and bb > 0.9)
check("toast says so", ws.toast and ws.toast:find("Updated from") ~= nil)
ws.toast = nil
ws:check_art_links()
check("unchanged file is left alone", ws.toast == nil)
local fake_txt = { getFilename = function() return "/x/notes.txt" end }
ws:filedropped(fake_txt)
check("other files are refused kindly", ws.toast and ws.toast:find("can import") ~= nil)
return passed, failed
