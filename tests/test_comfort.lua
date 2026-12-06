-- comfort settings: changeable shortcuts, readable text, thumbnails on the home screen
local keys = require("app.keys")
local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local Workspace = require("app.workspace")
local lessons = require("app.lessons")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

keys.reset()
local function press(mods)
  ui.mods = {}
  for _, m in ipairs(mods or {}) do ui.mods[m] = true end
end

-- combos and the usual keys
press({ "lctrl", "lshift" })
check("combo", keys.combo("p") == "ctrl+shift+p")
check("palette is ctrl+shift+p", keys.is("palette", "p"))
check("a modifier alone isn't a combo", keys.combo("lshift") == nil)
press()
check("f5 plays", keys.is("play", "f5") and not keys.is("play_beside", "f5"))
press({ "lshift" })
check("shift+f5 plays beside", keys.is("play_beside", "f5") and not keys.is("play", "f5"))
press({ "lctrl" })
check("ctrl+r plays too", keys.is("play", "r"))
check("labels", keys.label("ctrl+shift+f5") == "Ctrl+Shift+F5" and keys.label_for("save") == "Ctrl+S")

-- changing them
check("f11 for play", keys.set("play", "f11"))
press()
check("f11 plays now", keys.is("play", "f11") and not keys.is("play", "f5"))
check("changed", keys.changed("play"))
local ok, why = keys.set("save", "f11")
check("can't take another action's key", not ok and why:find("Play the game", 1, true))
ok, why = keys.set("save", "ctrl+z")
check("can't take undo", not ok and why:find("Undo", 1, true))
ok, why = keys.set("save", "q")
check("can't use a typing key", not ok and why:find("Ctrl or Alt", 1, true))
check("shift+letter types too", not keys.set("save", "shift+q"))
check("alt+letter is fine", keys.set("guide", "alt+g"))
check("same as usual = not changed", keys.set("save", "ctrl+s") and not keys.changed("save"))
keys.reset()
check("reset", keys.is("play", "f5") and not keys.changed("play"))

-- the workspace follows the keys
local p = projects.from_example("cozy-steam")
local ws = Workspace.new({ go_home = function() end, open_project = function() end }, p)
keys.set("guide", "f2")
press()
local before = ws.show_guide
ws:keypressed("f1")
check("old guide key does nothing", ws.show_guide == before)
ws:keypressed("f2")
check("new guide key works", ws.show_guide ~= before)
keys.reset()

-- thumbnails: stopping a game that ran keeps a picture of it, but not when it stopped with an error
ws:play("full")
for _ = 1, 40 do ws.player:tick() end
ws.player:render()
ws:stop()
check("thumb.png saved", love.filesystem.getInfo(p.dir .. "/thumb.png") ~= nil)
local img = love.image.newImageData(p.dir .. "/thumb.png")
check("thumb is the game's size", img:getWidth() == 480 and img:getHeight() == 270)
love.filesystem.remove(p.dir .. "/thumb.png")
ws:play("full")
ws:stop()
check("no thumb for a game that didn't run", love.filesystem.getInfo(p.dir .. "/thumb.png") == nil)
-- sounds as .wav files
local wav = require("lib.wav")
local audio = require("runtime.audio")
ws.sfx.bank[ws.sfx.slot] = audio.PRESETS[1][2]()
local wpath = ws:save_wav("sfx")
local back = wpath and love.sound.newSoundData(love.filesystem.newFileData(wpath))
local orig = audio.render(ws.sfx.bank[ws.sfx.slot])
check("sfx .wav reads back", back and back:getSampleCount() == orig:getSampleCount() and back:getSampleRate() == orig:getSampleRate())
check("same sound inside", back and math.abs(back:getSample(100) - orig:getSample(100)) < 0.001)
local eight = love.sound.newSoundData(10, 22050, 8, 1)
eight:setSample(3, 0.5)
local e = love.sound.newSoundData(love.filesystem.newFileData(wav.encode(eight), "eight.wav"))
check("8-bit sound becomes 16-bit wav", e:getBitDepth() == 16 and math.abs(e:getSample(3) - 0.5) < 0.01)
love.filesystem.remove(wpath)

local exp = require("app.export")
local _, love_path = pcall(exp.love_file, p)
check("export still works", love_path ~= nil)
projects.delete(p.id)

-- every example has a picture for its card
for _, ex in ipairs(projects.examples()) do
  check("example thumb: " .. ex.id, love.filesystem.getInfo("examples/" .. ex.id .. "/thumb.png") ~= nil)
end

-- readable text: Atkinson Hyperlegible, with DejaVu for symbols it doesn't have
theme.readable = true
local f = theme.font("sans", 14)
check("readable font made", f ~= nil and f:getWidth("Hello") > 0)
check("symbols still there", f:hasGlyphs("▸✓◆") )
check("mono too", theme.font("mono", 13):getWidth("x = 1") > 0)
theme.readable = false
check("back to normal", theme.font("sans", 14) ~= f)

-- "carry on learning" opens the lesson you're in the middle of
local l = lessons.start("moving")
local found = lessons.continue(projects.list())
check("continue finds the lesson in progress", found.id == l.id)
projects.delete(l.id)

-- "what's new" collects every version you skipped
local Home = require("app.home")
local function has(lines, word)
  for _, line in ipairs(lines or {}) do if line:find(word, 1, true) then return true end end
  return false
end
local from11 = Home.news_since("0.11.0")
check("0.11 -> now shows several versions' notes (at most 6 lines)", from11 and #from11 == 6)
local from120 = Home.news_since("0.12.0")
check("0.12.0 -> now includes 0.12.1's font note", has(from120, "Monogram"))
local from121 = Home.news_since("0.12.1")
check("0.12.1 -> now leaves the font note out", not has(from121, "Monogram"))
check("nothing new when up to date", Home.news_since(projects.VERSION) == nil)

press()
-- keyboard navigation: Tab moves between buttons, Enter presses the one with the ring
do
  local ui = require("ui.ui")
  local was_on, was_focus = ui.nav.on, ui.focus
  ui.nav.on, ui.nav.index, ui.focus = true, 0, nil
  local function frame()
    ui.begin_frame()
    local hits = {}
    for i = 1, 3 do if ui.button("b" .. i, 10, 10 + i * 40, 80, 30) then hits[#hits + 1] = i end end
    if ui.icon_button("play", 10, 200, 30, 30) then hits[#hits + 1] = 4 end
    return hits
  end
  frame()
  check("nav: counts buttons", ui.nav.count == 4)
  ui.nav_key("tab"); ui.nav_key("tab")
  check("nav: tab moves", ui.nav.index == 2)
  ui.nav_key("return")
  local hits = frame()
  check("nav: enter presses the ringed one", #hits == 1 and hits[1] == 2)
  check("nav: only once", #frame() == 0)
  for _ = 1, 3 do ui.nav_key("tab") end
  check("nav: wraps round", ui.nav.index == 1)
  ui.wants_tab = true
  check("nav: tab is left alone where it means indent", not ui.nav_key("tab"))
  ui.wants_tab = false
  ui.nav.on = false
  check("nav: off means tab does nothing", not ui.nav_key("tab"))
  ui.nav.on, ui.nav.index, ui.focus = was_on, 0, was_focus
end

return passed, failed
