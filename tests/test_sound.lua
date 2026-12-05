-- sound upgrades: new effects, keyboard notes, chords, selections, mix volumes, song loops
local audio = require("runtime.audio")
local music = require("runtime.music")
local ui = require("ui.ui")
local projects = require("app.projects")
local Music = require("app.editors.music")
local Sfx = require("app.editors.sfx")
local json = require("lib.json")
local passed, failed = 0, 0
local function check(name, ok)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end
end

-- echo makes the sound longer (it rings on); arpeggio changes the pitch while the note plays
local def = audio.empty()
def.notes[1] = { 24, 0, 7, 0 }
local plain = audio.render(def):getSampleCount()
def.notes[1][4] = 7
local echo = audio.render(def)
check("echo rings on", echo:getSampleCount() > plain)
local tail = 0
for i = plain + 10, echo:getSampleCount() - 1 do tail = math.max(tail, math.abs(echo:getSample(i))) end
check("echo is heard after the note", tail > 0.01)
def.notes[1][4] = 6
check("arpeggio renders", audio.render(def):getSampleCount() == plain)

-- music editor: keyboard recording, chords, selections, mix
local p = projects.from_example("meadow")
local m = Music.new(p)
m.pattern = 5
m.recording = true
m.preview = function() end         -- (no sound needed in tests)
m.cursor = 0
m:keypressed("a"); m:keypressed("d"); m:keypressed("g")
local notes = m.m.patterns[5]
check("recorded 3 notes", #notes == 3 and notes[1].p == 24 and notes[2].p == 28 and notes[3].p == 31)
check("cursor moved on", m.cursor == 6 and notes[2].s == 2)
m:keypressed("x")
m:keypressed("a")
check("octave up", notes[4].p == 36)
m.cursor = 16
m.chord = Music.chord
local real_new = love.audio.newSource
love.audio.newSource = function() return { play = function() end } end
m:chord(Music.CHORDS[5])       -- G
love.audio.newSource = real_new
local g_notes = 0
for _, n in ipairs(notes) do if n.s == 16 then g_notes = g_notes + 1 end end
check("chord has 3 notes", g_notes == 3)
m.selected = { [notes[1]] = true }
ui.mods = { lshift = true }
m:keypressed("up")
ui.mods = {}
check("move selected up an octave", notes[1].p == 36)
m:keypressed("delete")
check("delete selected", #notes == 6)
m.m.mix[1] = 0.5
m.m.loop = 2
m.m.song = { 5, 0, 1 }
m.dirty = true
m:save()
local again = music.load(p.dir, json)
check("mix and loop saved", again.mix and again.mix[1] == 0.5 and again.loop == 2)
local intro, rest = music.parts(again, again.song[1])
check("song parts", intro and #intro == 1 and intro[1] == 5 and #rest == 2)
local none = music.parts({ song = { 1, 2 } }, 1)
check("no loop marker = no intro", none == nil)

-- sfx: typing notes fills columns
local sx = Sfx.new(p)
local real_new2 = love.audio.newSource
love.audio.newSource = function() return { play = function() end } end
sx.slot = 9
sx:keypressed("a"); sx:keypressed("k")
love.audio.newSource = real_new2
local d = sx:def()
check("typed sfx notes", d.notes[1][1] == 24 and d.notes[2][1] == 36 and sx.col == 3)
-- a sound file: make a tiny .wav, drop it on the workspace, play it in a game
local Workspace = require("app.workspace")
local Player = require("runtime.player")
local sd = love.sound.newSoundData(2205, 22050, 16, 1)
for i = 0, 2204 do sd:setSample(i, math.sin(i / 10) * 0.3) end
-- write a WAV file by hand (header + samples)
local function u32(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256) end
local function u16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local pcm = {}
for i = 0, 2204 do local v = math.floor(sd:getSample(i) * 32767) % 65536; pcm[#pcm + 1] = u16(v) end
pcm = table.concat(pcm)
local wav = "RIFF" .. u32(36 + #pcm) .. "WAVEfmt " .. u32(16) .. u16(1) .. u16(1) .. u32(22050) .. u32(44100) .. u16(2) .. u16(16)
  .. "data" .. u32(#pcm) .. pcm
local ws = Workspace.new({ go_home = function() end }, p)
ws:filedropped({ getFilename = function() return "/tmp/My Splash.wav" end, open = function() end, close = function() end,
                 read = function() return wav end })
check("sound file copied", love.filesystem.getInfo(p.dir .. "/sounds/My_Splash.wav") ~= nil)
check("toast tells the name", ws.toast and ws.toast:find('sound("My_Splash")', 1, true))
love.filesystem.write(p.dir .. "/main.lua", 'function _init() sound("My_Splash") end')
local pl = Player.new(p)
check("sound() plays it", pl.error == nil and #pl.playing > 0)
pl:stop_audio()
love.filesystem.write(p.dir .. "/main.lua", 'function _init() sound("nope") end')
pl = Player.new(p)
check("missing sound explained", pl.error and pl.error.message:find("no sound file called", 1, true))
return passed, failed
