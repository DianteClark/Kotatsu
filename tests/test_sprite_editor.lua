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

-- big sprites: 2x2 and 4x4 blocks on the same sheet as 1x1 ones
do
  local projects = require("app.projects")
  local assets = require("runtime.assets")
  local Player = require("runtime.player")
  local bp = projects.create("Big sprites")
  local ed = require("app.editors.sprite").new(bp)
  ed.current = 18                       -- (row 1, column 2 on a 16-wide sheet)
  check("make it 2x2", ed:set_block(2, 2) and ed:ew() == 32 and ed:eh() == 32)
  ed:set(31, 31, 8)                    -- the bottom-right pixel of the block (in cell 35)
  local ox, oy = ed:origin(35)
  local _, _, _, a = ed:ldata():getPixel(ox + 15, oy + 15)
  check("drawing reaches the whole block", a == 1)
  check("clicking inside the block picks the block", ed:owner(35) == 18 and ed:owner(19) == 18 and ed:owner(20) == 20)
  ed.current = 17
  check("can't overlap a block", ed:set_block(2, 2) == false)
  ed.current = 15
  check("can't run off the sheet", ed:set_block(2, 2) == false)
  ed.current = 18
  ed:step_sprite(1)
  check("next skips over the block", ed.current == 20)
  ed:step_sprite(-1)
  check("previous lands on the block", ed.current == 18)
  ed.current = 64
  check("4x4", ed:set_block(4, 4) and ed:ew() == 64)
  ed.dirty = true
  ed:save()
  local _, _, sizes = assets.load_sprite_info(bp.dir)
  check("sizes saved", sizes[18] and sizes[18][1] == 2 and sizes[64][2] == 4)
  -- a game draws the whole block with spr(n, x, y)
  love.filesystem.write(bp.dir .. "/main.lua", "function _draw() cls(0) spr(18, 0, 0) end")
  local g = Player.new(bp)
  g:tick(); g:render()
  local idx = g:capture_indices()
  check("spr draws the whole big sprite", idx:byte(31 * 480 + 31 + 1) == 8)
  ed.current = 18
  check("back to 1x1", ed:set_block(1, 1) and ed.sizes[18] == nil and ed:ew() == 16)
  projects.delete(bp.id)
end
return passed, failed
