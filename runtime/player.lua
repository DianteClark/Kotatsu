-- Runs a Kotatsu project: loads main.lua, steps it at a fixed 60 frames a second,
-- draws it to its own screen (canvas) and catches errors so the editor never crashes.

local pre = require("runtime.preprocess")
local api = require("runtime.api")
local Input = require("runtime.input")
local font = require("runtime.font")
local assets = require("runtime.assets")
local audio = require("runtime.audio")
local music = require("runtime.music")
local json = require("lib.json")

local Player = {}
Player.__index = Player

local STEP = 1 / 60

-- recolours sprites for pal() / palt(): finds each pixel's palette colour and swaps or hides it
local PAL_SHADER = [[
extern vec3 pal_from[32];
extern vec3 pal_to[32];
extern float pal_hide[32];
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 px = Texel(tex, tc);
  if (px.a < 0.5) discard;
  for (int i = 0; i < 32; i++) {
    if (distance(px.rgb, pal_from[i]) < 0.02) {
      if (pal_hide[i] > 0.5) discard;
      return vec4(pal_to[i], 1.0) * color;
    }
  }
  return px * color;
}
]]
-- fading: a 4x4 pattern of thresholds; where the fade amount is higher, that pixel is covered.
-- (this gives the classic pixel-art "dissolve" instead of a see-through blend)
local FADE_SHADER = [[
extern float amount;
extern vec3 col;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  if (Texel(tex, tc).r >= amount) discard;
  return vec4(col, 1.0);
}
]]
-- lighting: darkness everywhere except where lights are, dithered in one palette colour like the fade
-- (so the game keeps its own colours). The mask is white where it's lit.
local LIGHT_SHADER = [[
extern float amount;
extern vec3 col;
extern Image pattern;
vec4 effect(vec4 color, Image mask, vec2 tc, vec2 sc) {
  float dark = amount * (1.0 - Texel(mask, tc).r);
  if (Texel(pattern, sc / 4.0).r >= dark) discard;
  return vec4(col, 1.0);
}
]]
local light_blob          -- a soft round light, shared by every game
local function soft_light()
  if light_blob then return light_blob end
  local n = 64
  local d = love.image.newImageData(n, n)
  for y = 0, n - 1 do
    for x = 0, n - 1 do
      local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
      local k = math.max(0, 1 - math.sqrt(dx * dx + dy * dy))
      k = math.min(1, k * 1.6)                    -- (a bright middle that fades out at the edge)
      d:setPixel(x, y, k, k, k, 1)
    end
  end
  light_blob = love.graphics.newImage(d)
  return light_blob
end

-- the old-TV look: every game pixel row gets a darker line under it, and the corners dim a little
local CRT_SHADER = [[
extern float rows;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 px = Texel(tex, tc);
  float within = fract(tc.y * rows);
  float line = within > 0.7 ? 0.72 : 1.0;
  vec2 d = tc - vec2(0.5);
  float vignette = 1.0 - dot(d, d) * 0.55;
  return vec4(px.rgb * line * vignette, 1.0) * color;
}
]]
local shared_font

-- opts (all optional): replay = a tape from an earlier run (its buttons and mouse are played back, then
-- you take over), pause_at = a frame to pause on (to step into a bug one frame at a time)
function Player.new(project, opts)
  opts = opts or {}
  local self = setmetatable({}, Player)
  self.project = project
  -- every run is recorded (the random seed, then each frame's buttons and mouse), so it can be watched again:
  -- with the same seed and the same presses, the game does exactly the same thing
  self.seed = opts.replay and opts.replay.seed or (math.floor(love.timer.getTime() * 1000) % 2147483647)
  math.randomseed(self.seed)
  self.tape = { seed = self.seed, b = {}, mx = {}, my = {}, mb = {} }
  self.replaying, self.pause_at = opts.replay, opts.pause_at
  self.W = project.data.width or 480
  self.H = project.data.height or 270
  self.sprite_size = project.data.sprite_size or 16
  self.canvas = love.graphics.newCanvas(self.W, self.H)
  self.canvas:setFilter("nearest", "nearest")
  shared_font = shared_font or { default = font.build_default(), small = font.build_small() }
  self.fonts = shared_font
  self.font_name = "default"
  self.input = Input.new()
  self.frame, self.acc = 0, 0
  self.logs = {}
  self.quads = {}
  self.view = { x = 0, y = 0, scale = 1 }
  self.focused = true
  self.dirty = true

  -- sprite sheet, sprite flags and map (all optional)
  self.sheet = love.graphics.newImage(assets.load_sheet_data(project.dir, assets.sheet_size_for(self.sprite_size)))
  self.sheet:setFilter("nearest", "nearest")
  self.flags, self.anims, self.sizes = assets.load_sprite_info(project.dir)
  self.map = assets.load_map(project.dir)
  self.scene, self.maps = "main", { main = self.map }      -- (other scenes load when the game goes there)
  self.names = assets.load_names(project.dir)          -- spr("hero"), sfx("jump"), music("theme")
  self.sfx_bank = audio.load_bank(project.dir, json)
  self.sfx_cache = {}
  self.music_data = music.load(project.dir, json)
  self.playing = {}

  -- start with a clean black screen
  love.graphics.push("all")
  love.graphics.setCanvas(self.canvas)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.pop()

  self.pal_shader = love.graphics.newShader(PAL_SHADER)
  self.fade_shader = love.graphics.newShader(FADE_SHADER)
  self.crt = project.data.crt and love.graphics.newShader(CRT_SHADER) or nil
  local bayer = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
  local pat = love.image.newImageData(4, 4)
  for i = 0, 15 do pat:setPixel(i % 4, math.floor(i / 4), (bayer[i + 1] + 0.5) / 16, 0, 0, 1) end
  self.fade_pattern = love.graphics.newImage(pat)
  self.fade_pattern:setWrap("repeat", "repeat")
  self.fade_pattern:setFilter("nearest", "nearest")
  self.fade_quad = love.graphics.newQuad(0, 0, self.W, self.H, 4, 4)
  -- a project can have its own colours (Settings / double-click a colour in the Sprites tab)
  require("runtime.palette").apply(project.data.colors)
  self.env = api.new(self)
  -- remember Kotatsu's own names, so the variable list only shows the game's own variables
  self.builtin = {}
  for k in pairs(self.env) do self.builtin[k] = true end
  self.cpu = 0
  self.scripts = {}        -- every script that has been loaded, so errors can name the right file
  self.including = {}      -- scripts being loaded right now (to catch a script including itself)
  local fn = self:load_script("main.lua")
  if not fn then return self end
  if self:call(fn) and self.env._init then self:call(self.env._init) end
  return self
end

-- turn a script file into a function that runs in the game's world (nil if it has a typo)
function Player:load_script(path)
  local full = self.project.dir .. "/" .. path
  local src = love.filesystem.getInfo(full) and love.filesystem.read(full)
  if not src then
    self:fail(("%s: can't find this script"):format(path))
    return nil
  end
  self.scripts[path] = true
  local fn, err = loadstring(pre.process(src), "=game/" .. path)
  if not fn then
    self:fail(err)
    return nil
  end
  setfenv(fn, self.env)
  return fn
end

-- include("enemies/slime") runs enemies/slime.lua, like Picotron. Whatever it returns is passed back.
function Player:include(name)
  local path = tostring(name):gsub("\\", "/"):gsub("^/+", "")
  if not path:match("%.lua$") then path = path .. ".lua" end
  if not love.filesystem.getInfo(self.project.dir .. "/" .. path) then
    error(("include: there's no script called %s"):format(path), 3)
  end
  if self.including[path] then error(("include: %s includes itself (in a loop)"):format(path), 3) end
  self.scripts[path] = true
  local full = self.project.dir .. "/" .. path
  local src = love.filesystem.getInfo(full) and love.filesystem.read(full)
  local fn, err = loadstring(pre.process(src), "=game/" .. path)
  if not fn then error(err, 0) end
  setfenv(fn, self.env)
  -- (called directly, not in a pcall, so an error inside it keeps its full "called from" trail)
  self.including[path] = true
  local results = { fn() }
  self.including[path] = nil
  return unpack(results)
end

function Player:log(msg)
  self.logs[#self.logs + 1] = msg
  print("[game] " .. msg)
end

-- turn a raw Lua error into something friendly, with the line number if we have one
function Player:fail(err, trace)
  local msg = tostring(err)
  -- "enemies/slime.lua:12: oops" -> file "enemies/slime.lua", line 12
  -- (game scripts are loaded with names starting "game/", so they're never mixed up with Kotatsu's own files)
  local file, line = msg:match("^game/([^:]+%.lua):(%d+):")
  line = tonumber(line)
  if file then msg = msg:sub(#file + #tostring(line) + 9) end
  local where = {}
  for l in (trace or ""):gmatch("[^\n]+") do
    local f, ln, rest = l:match("game/([^%s:]+%.lua):(%d+): in (.*)")
    local fname = rest and rest:match("^function '?<?([^'>]*)") or ""
    if fname:find("%.lua:") then fname = "" end  -- an unnamed function: just give the line
    if f then
      local at = (f == "main.lua" and "" or (f .. " ")) .. "line " .. ln
      where[#where + 1] = at .. (fname ~= "" and (" (" .. fname .. ")") or "")
    end
  end
  self.error = { message = msg, line = line, file = file or (line and "main.lua"), where = where }
end

-- the speed report: while it's on, Kotatsu peeks at which line of your code is running every 1000 steps or
-- so, and counts. Lines that come up most are where the time goes. (LuaJIT's compiler is paused meanwhile,
-- because it hides the steps; the game runs a little slower while you measure.)
function Player:set_profiling(on)
  if on and not self.profile then
    self.profile = { lines = {}, total = 0 }
    if jit then jit.off(); jit.flush() end
  elseif not on and self.profile then
    self.profile = nil
    if jit then jit.on() end
  end
end

local function profile_hook(prof)
  return function()
    -- the nearest line of the game's own code (time spent inside spr, map... counts for the line that called it)
    for level = 2, 12 do
      local info = debug.getinfo(level, "Sl")
      if not info then break end
      if info.short_src:sub(1, 5) == "game/" and info.currentline > 0 then
        local k = info.short_src:sub(6) .. ":" .. info.currentline
        prof.lines[k] = (prof.lines[k] or 0) + 1
        break
      end
    end
    prof.total = prof.total + 1
  end
end

function Player:call(f, ...)
  local trace
  local prof = self.profile
  if prof then debug.sethook(profile_hook(prof), "", 1000) end
  local ok, err = xpcall(f, function(e)
    trace = debug.traceback("", 2)
    return e
  end, ...)
  if prof then debug.sethook() end
  if not ok then
    self:fail(err, trace)
    return false
  end
  return true
end

-- one game frame (60 of these a second)
function Player:tick()
  local t0 = love.timer.getTime()
  self.frame = self.frame + 1
  local src, f = self.replaying, self.frame
  if src and src.b[f] then
    local bits, fake = src.b[f], {}
    for i = 0, 5 do fake[i] = math.floor(bits / 2 ^ i) % 2 == 1 end
    self.input.fake = fake
  elseif src then
    self.replaying, self.input.fake, self.replay_done = nil, nil, true      -- (the tape is over: you take over)
  end
  self.input:update(self.focused)
  local tape = self.tape
  if f <= 108000 then        -- (the first 30 minutes of a run are kept for replays)
    tape.b[f] = self.input:btn()
    tape.mx[f], tape.my[f], tape.mb[f] = self:mouse_state()
  end
  if self.run_jobs and not self:call(self.run_jobs) then return false end
  if self.kit_update and not self:call(self.kit_update) then return false end
  local update = self.env._update60 or self.env._update
  if update and not self:call(update) then return false end
  self.dirty = true
  self.update_time = love.timer.getTime() - t0
  return true
end

function Player:update(dt)
  if self.error then return end
  self:update_music()
  if self.paused then self.acc = 0; return end
  self.acc = math.min(self.acc + dt, 0.25)
  while self.acc >= STEP do
    self.acc = self.acc - STEP
    if not self:tick() then return end
    if self.pause_at and self.frame >= self.pause_at then
      self.pause_at, self.paused, self.acc = nil, true, 0
      return
    end
  end
end

-- pause / step one frame at a time (for finding bugs)
function Player:set_paused(on) self.paused = on; self.acc = 0 end
function Player:step()
  if self.error then return end
  self.paused = true
  self:tick()
end

-- run the scripts again without restarting: functions change, variables keep their values.
-- (so you can tweak code while the game keeps going)
function Player:reload_code()
  if self.error then return false end
  local fn = self:load_script("main.lua")
  if not fn then return false end
  local saved_init = self.env._init
  local ok = self:call(fn)
  self.env._init = saved_init or self.env._init
  return ok
end

-- the game's own variables (not functions, not Kotatsu's), as { name, text } sorted by name
local function show(v, depth)
  local t = type(v)
  if t == "number" then
    if v == math.floor(v) then return tostring(v) end
    return ("%.2f"):format(v)
  elseif t == "string" then
    return #v > 30 and ('"' .. v:sub(1, 28) .. '…"') or ('"' .. v .. '"')
  elseif t == "table" then
    if depth > 0 then return "{…}" end
    local n, parts = 0, {}
    for _ in pairs(v) do n = n + 1 end
    if #v > 0 and #v == n then return ("{%d item%s}"):format(n, n == 1 and "" or "s") end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
    table.sort(keys)
    for i, k in ipairs(keys) do
      if i > 4 then parts[#parts + 1] = "…"; break end
      if type(v[k]) ~= "function" then parts[#parts + 1] = k .. "=" .. show(v[k], depth + 1) end
    end
    return "{" .. table.concat(parts, ", ") .. "}"
  end
  return tostring(v)
end

function Player:variables()
  local out = {}
  for k, v in pairs(self.env) do
    if type(k) == "string" and not self.builtin[k] and type(v) ~= "function" then
      out[#out + 1] = { name = k, text = show(v, 0) }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- the screen as palette colour numbers (one byte per pixel), for recording GIFs
function Player:capture_indices()
  local ffi = require("ffi")
  local palette = require("runtime.palette")
  if not self.lut then
    self.lut = {}
    self.pal255 = {}
    for i = 0, palette.size - 1 do
      local c = palette.rgb[i]
      local r, g, b = math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)
      self.pal255[i + 1] = { r, g, b }
      self.lut[r * 65536 + g * 256 + b] = i
    end
  end
  local data = self.canvas:newImageData()
  local n = self.W * self.H
  local src = ffi.cast("uint8_t*", data:getFFIPointer())
  local dst = ffi.new("uint8_t[?]", n)
  local lut, pal = self.lut, self.pal255
  for i = 0, n - 1 do
    local r, g, b = src[i * 4], src[i * 4 + 1], src[i * 4 + 2]
    local key = r * 65536 + g * 256 + b
    local idx = lut[key]
    if not idx then
      -- a colour that isn't in the palette (blending): use the nearest one
      local best, bd = 0, math.huge
      for j, c in ipairs(pal) do
        local d = (c[1] - r) ^ 2 + (c[2] - g) ^ 2 + (c[3] - b) ^ 2
        if d < bd then best, bd = j - 1, d end
      end
      lut[key] = best
      idx = best
    end
    dst[i] = idx
  end
  data:release()
  return ffi.string(dst, n), self.pal255
end

-- save the screen as a .png (each game pixel becomes scale x scale)
function Player:screenshot(path, scale)
  scale = scale or 3
  local big = love.graphics.newCanvas(self.W * scale, self.H * scale)
  love.graphics.push("all")
  love.graphics.setCanvas(big)
  love.graphics.origin()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.canvas, 0, 0, 0, scale, scale)
  love.graphics.pop()
  local data = big:newImageData()
  data:encode("png", path)
  big:release()
end

-- draw the game into its own screen
function Player:render()
  if self.error or not self.dirty then return end
  self.dirty = false
  local draw = self.env._draw
  if not draw then return end
  local t0 = love.timer.getTime()
  love.graphics.push("all")
  love.graphics.setCanvas(self.canvas)
  love.graphics.origin()
  -- start clean: no clipping or shader left over from whatever was drawing before (an editor panel, say)
  love.graphics.setScissor()
  love.graphics.setShader()
  love.graphics.setFont(self.fonts[self.font_name] or self.fonts.default)
  love.graphics.setLineStyle("rough")
  love.graphics.setPointSize(1)
  self.lights = {}
  self:call(draw)
  -- darkness and lights (darkness() and light() in the game)
  local dk = self.dark
  if dk and dk.amount > 0 and not self.error then
    self.light_mask = self.light_mask or love.graphics.newCanvas(self.W, self.H)
    self.light_shader = self.light_shader or love.graphics.newShader(LIGHT_SHADER)
    love.graphics.push("all")
    love.graphics.setCanvas(self.light_mask)
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader()
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setBlendMode("lighten", "premultiplied")
    local blob = soft_light()
    for _, l in ipairs(self.lights) do
      local k = math.max(0, math.min(1, l.k))
      love.graphics.setColor(k, k, k, 1)
      love.graphics.draw(blob, l.x - l.r, l.y - l.r, 0, l.r * 2 / 64, l.r * 2 / 64)
    end
    love.graphics.pop()
    love.graphics.setCanvas(self.canvas)
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader(self.light_shader)
    self.light_shader:send("amount", math.min(1, dk.amount))
    local c = require("runtime.palette").color(dk.colour)
    self.light_shader:send("col", { c[1], c[2], c[3] })
    self.light_shader:send("pattern", self.fade_pattern)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.light_mask, 0, 0)
    love.graphics.setShader()
  end
  -- dialogue boxes (say / ask), over the game and not moved by its camera
  if self.kit_draw and not self.error then
    local ox, oy = self.env.camera()
    love.graphics.setScissor()
    self:call(self.kit_draw)
    self.env.camera(ox, oy)
  end
  -- the fade, over everything the game drew
  local f = self.fade
  if f and f.amount > 0 then
    love.graphics.origin()
    love.graphics.setScissor()
    love.graphics.setShader(self.fade_shader)
    self.fade_shader:send("amount", f.amount)
    local c = require("runtime.palette").color(f.colour)
    self.fade_shader:send("col", { c[1], c[2], c[3] })
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.fade_pattern, self.fade_quad, 0, 0)
    love.graphics.setShader()
  end
  love.graphics.pop()
  -- how busy is the game? (share of one 1/60 s frame spent updating and drawing, smoothed)
  self.draw_time = love.timer.getTime() - t0
  local used = ((self.update_time or 0) + self.draw_time) / STEP
  self.cpu = self.cpu * 0.9 + used * 0.1
  -- the last 2 seconds of frame times, for the speed report
  self.times = self.times or {}
  self.times[(self.frame % 120) + 1] = (self.update_time or 0) + self.draw_time
end

-- show the game screen inside a rectangle of the editor, scaled up in whole steps
function Player:present(x, y, w, h)
  -- work in real screen pixels (the editor may be drawing everything bigger or smaller), so every game
  -- pixel becomes a whole number of screen pixels
  local x0, y0 = love.graphics.transformPoint(x, y)
  local x1, y1 = love.graphics.transformPoint(x + w, y + h)
  w, h = x1 - x0, y1 - y0
  local fit = math.min(w / self.W, h / self.H)
  local scale = fit >= 1 and math.floor(fit) or fit
  local dw, dh = self.W * scale, self.H * scale
  local dx, dy = math.floor(x0 + (w - dw) / 2), math.floor(y0 + (h - dh) / 2)
  self.view = { x = dx, y = dy, scale = scale }
  love.graphics.push()
  love.graphics.origin()
  love.graphics.setColor(1, 1, 1, 1)
  if self.crt and scale >= 2 then
    love.graphics.setShader(self.crt)
    self.crt:send("rows", self.H)
  end
  love.graphics.draw(self.canvas, dx, dy, 0, scale, scale)
  love.graphics.setShader()
  love.graphics.pop()
  return dx, dy, dw, dh
end

-- the debug view (Kotatsu's play toolbar): painted collision, and a box around every table in the game
-- that has an x and a y (the player, enemies in a list...), with its name. Drawn over the game picture.
local DEBUG_COLL = { { 0.9, 0.3, 0.3 }, { 1, 0.65, 0.3 }, { 0.4, 0.85, 0.5 }, { 0.5, 0.6, 1 } }
function Player:draw_debug()
  local v = self.view
  if not v then return end
  local s = v.scale
  local cx, cy = 0, 0
  if self.camera_pos then cx, cy = self.camera_pos() end
  local ts = self.sprite_size
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.setScissor(v.x, v.y, self.W * s, self.H * s)
  love.graphics.setLineWidth(1)
  -- collision cells on screen
  local m = self.map
  if m and m.collision then
    local x0, y0 = math.max(0, math.floor(cx / ts)), math.max(0, math.floor(cy / ts))
    local x1 = math.min(m.width - 1, math.floor((cx + self.W) / ts))
    local y1 = math.min(m.height - 1, math.floor((cy + self.H) / ts))
    for ty = y0, y1 do
      for tx = x0, x1 do
        local k = m.collision[ty * m.width + tx + 1]
        local c = DEBUG_COLL[k]
        if c then
          local sx, sy = v.x + (tx * ts - cx) * s, v.y + (ty * ts - cy) * s
          love.graphics.setColor(c[1], c[2], c[3], 0.25)
          love.graphics.rectangle("fill", sx, sy, ts * s, ts * s)
          love.graphics.setColor(c[1], c[2], c[3], 0.8)
          love.graphics.rectangle("line", sx + 0.5, sy + 0.5, ts * s - 1, ts * s - 1)
        end
      end
    end
  end
  -- things with x and y: global tables, and tables inside global lists
  local lf = love.graphics.getFont()
  local shown = 0
  local function box(t, name)
    if shown > 300 or type(t.x) ~= "number" or type(t.y) ~= "number" then return end
    shown = shown + 1
    local w = type(t.w) == "number" and t.w or ts
    local h = type(t.h) == "number" and t.h or ts
    local sx, sy = v.x + (t.x - cx) * s, v.y + (t.y - cy) * s
    love.graphics.setColor(0.3, 1, 0.9, 0.9)
    love.graphics.rectangle("line", sx + 0.5, sy + 0.5, w * s - 1, h * s - 1)
    love.graphics.setColor(0, 0, 0, 0.6)
    love.graphics.rectangle("fill", sx, sy - 14, lf:getWidth(name) + 6, 14)
    love.graphics.setColor(0.3, 1, 0.9, 1)
    love.graphics.print(name, sx + 3, sy - 14)
  end
  local names = {}
  for k, val in pairs(self.env) do
    if not self.builtin[k] and type(k) == "string" and type(val) == "table" then names[#names + 1] = k end
  end
  table.sort(names)
  for _, k in ipairs(names) do
    local t = self.env[k]
    if type(t.x) == "number" and type(t.y) == "number" then
      box(t, k)
    else
      for i, item in ipairs(t) do
        if type(item) == "table" then box(item, k .. "[" .. i .. "]") end
        if i > 100 then break end
      end
    end
  end
  love.graphics.pop()
end

-- sound effects ------------------------------------------------------------------
function Player:play_sfx(n)
  if n == -1 then self:stop_audio(); return end
  local def = self.sfx_bank[n]
  if not def or audio.length(def) == 0 then return end
  local src = self.sfx_cache[n]
  if not src then
    src = love.audio.newSource(audio.render(def), "static")
    self.sfx_cache[n] = src
  end
  local s = src:clone()
  s:play()
  self.playing[#self.playing + 1] = s
  -- forget finished sounds
  for i = #self.playing, 1, -1 do
    if not self.playing[i]:isPlaying() and self.playing[i] ~= s then table.remove(self.playing, i) end
  end
end

function Player:stop_audio()
  for _, s in ipairs(self.playing) do s:stop() end
  self.playing = {}
  if self.music_src then self.music_src:stop(); self.music_src = nil end
  if self.music_intro then self.music_intro:stop(); self.music_intro = nil end
  self.music_after_intro = nil
end

-- music(n): play the song starting at pattern n, looping. music(-1) stops.
function Player:play_music(n)
  if self.music_src then self.music_src:stop(); self.music_src = nil end
  if self.music_intro then self.music_intro:stop(); self.music_intro = nil end
  self.music_after_intro = nil
  if n == nil or n < 0 then return end
  -- an intro (if the song has a loop marker) plays once, then the rest loops
  local intro, loop = music.parts(self.music_data, n)
  local src = love.audio.newSource(music.render(self.music_data, loop), "static")
  src:setLooping(true)
  if intro then
    self.music_intro = love.audio.newSource(music.render(self.music_data, intro), "static")
    self.music_intro:play()
    self.music_after_intro = src
  else
    src:play()
  end
  self.music_src = src
end

-- (called every frame) start the looping part when the intro has finished
function Player:update_music()
  if self.music_intro and not self.music_intro:isPlaying() then
    self.music_intro = nil
    if self.music_after_intro then self.music_after_intro:play(); self.music_after_intro = nil end
  end
end

-- the mouse right now: x, y and buttons (1 left, 2 right, 4 middle, added up); taped while replaying
function Player:mouse_state()
  local src, f = self.replaying, self.frame
  if src and src.mx and src.mx[f] then return src.mx[f], src.my[f], src.mb[f] end
  local mx, my = self:mouse_pos()
  local b = 0
  if love.mouse.isDown(1) then b = b + 1 end
  if love.mouse.isDown(2) then b = b + 2 end
  if love.mouse.isDown(3) then b = b + 4 end
  return mx, my, b
end

function Player:mouse_pos()
  local mx, my = love.mouse.getPosition()
  local v = self.view
  return math.floor((mx - v.x) / v.scale), math.floor((my - v.y) / v.scale)
end

function Player:quad(sx, sy, sw, sh)
  local key = sx .. "," .. sy .. "," .. sw .. "," .. sh
  local q = self.quads[key]
  if not q then
    q = love.graphics.newQuad(sx, sy, sw, sh, self.sheet:getWidth(), self.sheet:getHeight())
    self.quads[key] = q
  end
  return q
end

return Player
