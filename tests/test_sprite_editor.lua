-- sprite editor: layers, selection (move / flip / turn), brush size, mirror, dither, adding frames, sprite sizes
local projects = require("app.projects")
local Sprite = require("app.editors.sprite")
local events = require("app.events")
local tools = require("app.code_tools")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end
local function colour_at(ed, x, y)      -- the flattened sheet, at a pixel of the current sprite
  local ox, oy = ed:origin()
  local r, g, b, a = ed.data:getPixel(ox + x, oy + y)
  return a > 0.5 and ed:index_at_rgb(r, g, b) or nil
end

local p = projects.create("Sprite Test")
local ed = Sprite.new(p)
function ed:index_at_rgb(r, g, b)
  local palette = require("runtime.palette")
  for i = 0, palette.size - 1 do
    local c = palette.rgb[i]
    if math.abs(c[1] - r) < 0.01 and math.abs(c[2] - g) < 0.01 and math.abs(c[3] - b) < 0.01 then return i end
  end
end
ed.current = 1

-- layers: paint red on layer 1, blue on layer 2 over part of it
ed:set(0, 0, 8); ed:set(1, 0, 8); ed:refresh()
ed:add_layer()
check("two layers", #ed.layers == 2 and ed.layer == 2)
ed:set(1, 0, 12); ed:refresh()
check("top layer wins", colour_at(ed, 1, 0) == 12 and colour_at(ed, 0, 0) == 8)
ed.layers[2].visible = false; ed:compose(); ed:refresh_image()
check("hidden layer doesn't show", colour_at(ed, 1, 0) == 8)
ed.layers[2].visible = true; ed:compose()
ed.dirty = true; ed:save()
local again = Sprite.new(p)
check("layers saved and loaded", #again.layers == 2)
again.current = 1
local ox, oy = again:origin()
local _, _, b = again.data:getPixel(ox + 1, oy)
check("loaded flattened pixel", b > 0.9)
ed:merge_layers()
check("merge", #ed.layers == 1 and colour_at(ed, 1, 0) == 12)

-- selection: lift a 2x1 box, move it down 3, flip it, put it down
ed.tool = "select"
ed.sel = { x0 = 0, y0 = 0, x1 = 1, y1 = 0 }
ed:lift()
check("lift clears the spot", colour_at(ed, 0, 0) == nil)
ed.float.y = 3
ed:flip_float(true)
ed:drop()
check("moved and flipped", colour_at(ed, 0, 3) == 12 and colour_at(ed, 1, 3) == 8)
ed.sel = { x0 = 0, y0 = 3, x1 = 1, y1 = 3 }
ed:lift(); ed:turn_float(); ed:drop()
check("turned a quarter (clockwise: the left end goes to the top)", colour_at(ed, 0, 3) == 12 and colour_at(ed, 0, 4) == 8)

-- brush size 3 with mirror
ed.tool, ed.brush, ed.mirror = "pencil", 3, true
ed:dab(4, 8, 10)
local s = ed.size
check("3x3 brush", colour_at(ed, 3, 7) == 10 and colour_at(ed, 5, 9) == 10)
check("mirrored", colour_at(ed, s - 1 - 3, 7) == 10 and colour_at(ed, s - 1 - 5, 9) == 10)
ed.brush, ed.mirror = 1, false

-- dither fill only paints a checkerboard
ed.current = 2
ed.dither = true
ed:flood(0, 0, 11); ed:refresh()
check("dither fill", colour_at(ed, 0, 0) == 11 and colour_at(ed, 1, 0) == nil and colour_at(ed, 1, 1) == 11)
ed.dither = false

-- adding a frame copies the last one
ed.anims.test = { start = 2, frames = 1, speed = 8 }
ed:add_frame(ed.anims.test)
check("frame added", ed.anims.test.frames == 2 and ed.current == 3 and colour_at(ed, 0, 0) == 11)

-- changing a palette colour changes the pixels painted with it, and is remembered by the project
ed.current = 5
ed:set(0, 0, 9); ed:refresh()
ed:set_colour(9, 1, 2, 3)
local ox9, oy9 = ed:origin(5)
local r9, g9, b9 = ed.data:getPixel(ox9, oy9)
check("pixels follow the new colour", math.abs(r9 * 255 - 1) < 0.6 and math.abs(b9 * 255 - 3) < 0.6 and g9 < 0.02)
check("project keeps its colours", p.data.colors and p.data.colors[10] == "010203")
require("runtime.palette").apply(nil)

-- an 8x8 project: smaller sheet, and code-free code that fits 8-pixel sprites
local p8 = projects.create("Tiny", 8)
local ed8 = Sprite.new(p8)
check("8x8 sheet is 128 wide (256 sprites)", ed8.data:getWidth() == 128 and ed8:count() == 256)
local src = events.generate(events.default(), 8)
check("8x8 code-free code compiles", tools.check(src, "main.lua") == nil)
check("8x8 code uses 8", src:find("flr(y / 8) * 8", 1, true) ~= nil)
return passed, failed
