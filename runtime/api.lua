-- The Kotatsu game API: every function a game can call.
-- Built fresh for each run, so games are sandboxed from the editor.

local palette = require("runtime.palette")
local fontinfo = require("runtime.font").info
local json = require("lib.json")
local assets = require("runtime.assets")

local api = {}

local floor, ceil, sqrt, abs = math.floor, math.ceil, math.sqrt, math.abs
local TAU = math.pi * 2

function api.new(player)
  local g = love.graphics
  local st = { color = 7, camx = 0, camy = 0, curx = 0, cury = 0 }
  -- (the debug view in the editor asks where the camera is)
  player.camera_pos = function() return st.camx, st.camy end
  local env = {}

  -- palette swaps: drawpal[c] = the colour actually used when you ask for c; hidden[c] = see-through in sprites
  local drawpal, hidden, pal_active, pal_sent = {}, {}, false, false
  local function reset_pal()
    for i = 0, palette.size - 1 do drawpal[i] = i end
    pal_active, pal_sent = false, false
  end
  local function reset_palt()
    for i = 0, palette.size - 1 do hidden[i] = false end
    pal_sent = false
  end
  reset_pal()
  reset_palt()
  local function update_active()
    pal_active = false
    for i = 0, palette.size - 1 do
      if drawpal[i] ~= i or hidden[i] then pal_active = true end
    end
    pal_sent = false
  end

  local function setc(c)
    if c ~= nil then st.color = c end
    local idx = math.floor(tonumber(st.color) or 0) % palette.size
    g.setColor(palette.color(drawpal[idx]))
  end

  -- pal(a, b): draw colour a as colour b.  pal(): reset everything.
  function env.pal(a, b)
    if a == nil then reset_pal(); return end
    a = math.floor(a) % palette.size
    drawpal[a] = math.floor(b or a) % palette.size
    update_active()
  end

  -- palt(c, true): colour c becomes see-through in sprites.  palt(): reset.
  function env.palt(c, see_through)
    if c == nil then reset_palt(); update_active(); return end
    if see_through == nil then see_through = true end
    hidden[math.floor(c) % palette.size] = see_through and true or false
    update_active()
  end

  local function sprite_shader_on()
    if not pal_active then return false end
    local sh = player.pal_shader
    if not pal_sent then
      local from, to, hide = {}, {}, {}
      for i = 0, palette.size - 1 do
        from[#from + 1] = palette.rgb[i]
        to[#to + 1] = palette.rgb[drawpal[i]]
        hide[#hide + 1] = hidden[i] and 1 or 0
      end
      sh:send("pal_from", unpack(from))
      sh:send("pal_to", unpack(to))
      sh:send("pal_hide", unpack(hide))
      pal_sent = true
    end
    g.setShader(sh)
    return true
  end
  local function px(x) return floor(x - st.camx) end
  local function py(y) return floor(y - st.camy) end

  -- standard Lua that games are allowed to use ------------------------------
  for _, name in ipairs({ "pairs", "ipairs", "next", "type", "tostring", "tonumber", "select",
                          "unpack", "pcall", "xpcall", "error", "assert", "setmetatable",
                          "getmetatable", "rawget", "rawset", "rawequal" }) do
    env[name] = _G[name]
  end
  env.math, env.string, env.table, env.coroutine = math, string, table, coroutine
  env.cocreate, env.coresume, env.costatus, env.yield =
    coroutine.create, coroutine.resume, coroutine.status, coroutine.yield

  -- screen ----------------------------------------------------------------------
  env.screen_width, env.screen_height = player.W, player.H
  -- how big one sprite / map tile is, in pixels (8, 16 or 32: picked when the project was made)
  env.tile_size = player.sprite_size
  -- the map's size in tiles (like screen_width, but for the map)
  env.map_width, env.map_height = player.map and player.map.width or 0, player.map and player.map.height or 0

  function env.cls(c)
    g.clear(palette.color(c or 0))
    st.curx, st.cury = 0, 0
  end

  function env.color(c) st.color = c or 7 end

  function env.camera(x, y)
    local ox, oy = st.camx, st.camy
    st.camx, st.camy = x or 0, y or 0
    return ox, oy
  end

  -- lighting: darkness(0.8) makes everything dark (0 = off, 1 = pitch black), light(x, y, r) lets light
  -- through in a soft circle (call it in _draw every frame, once per light). colour: what the dark is made of
  function env.darkness(amount, colour)
    player.dark = { amount = math.max(0, amount or 0), colour = colour or 0 }
  end
  function env.light(x, y, r, strength)
    local list = player.lights
    if list then list[#list + 1] = { x = px(x), y = py(y), r = math.max(1, r or 32), k = strength or 1 } end
  end

  function env.clip(x, y, w, h)
    if x then g.setScissor(floor(x), floor(y), floor(w), floor(h)) else g.setScissor() end
  end

  function env.pset(x, y, c)
    setc(c)
    g.rectangle("fill", px(x), py(y), 1, 1)
  end

  function env.line(x0, y0, x1, y1, c)
    setc(c)
    x0, y0, x1, y1 = px(x0), py(y0), px(x1), py(y1)
    local dx, dy = abs(x1 - x0), -abs(y1 - y0)
    local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
    local err, pts = dx + dy, {}
    while true do
      pts[#pts + 1] = x0 + 0.5; pts[#pts + 1] = y0 + 0.5
      if x0 == x1 and y0 == y1 then break end
      local e2 = 2 * err
      if e2 >= dy then err = err + dy; x0 = x0 + sx end
      if e2 <= dx then err = err + dx; y0 = y0 + sy end
      if #pts > 20000 then break end
    end
    g.points(pts)
  end

  local function norm(x0, y0, x1, y1)
    x0, y0, x1, y1 = px(x0), py(y0), px(x1), py(y1)
    if x0 > x1 then x0, x1 = x1, x0 end
    if y0 > y1 then y0, y1 = y1, y0 end
    return x0, y0, x1, y1
  end

  function env.rectfill(x0, y0, x1, y1, c)
    setc(c)
    x0, y0, x1, y1 = norm(x0, y0, x1, y1)
    g.rectangle("fill", x0, y0, x1 - x0 + 1, y1 - y0 + 1)
  end

  function env.rect(x0, y0, x1, y1, c)
    setc(c)
    x0, y0, x1, y1 = norm(x0, y0, x1, y1)
    g.rectangle("fill", x0, y0, x1 - x0 + 1, 1)
    g.rectangle("fill", x0, y1, x1 - x0 + 1, 1)
    g.rectangle("fill", x0, y0, 1, y1 - y0 + 1)
    g.rectangle("fill", x1, y0, 1, y1 - y0 + 1)
  end

  -- circles drawn as pixel spans so they look crisp, like PICO-8
  function env.circfill(x, y, r, c)
    setc(c)
    x, y, r = px(x), py(y), floor(r or 4)
    if r < 0 then return end
    for dy = -r, r do
      local dx = floor(sqrt(r * r - dy * dy) + 0.5)
      g.rectangle("fill", x - dx, y + dy, dx * 2 + 1, 1)
    end
  end

  function env.circ(x, y, r, c)
    setc(c)
    x, y, r = px(x), py(y), floor(r or 4)
    local pts, last = {}, nil
    for dy = -r, r do
      local dx = floor(sqrt(r * r - dy * dy) + 0.5)
      local prev = last or dx
      local lo, hi = math.min(dx, prev), math.max(dx, prev)
      for k = lo, hi do
        pts[#pts + 1] = x - k + 0.5; pts[#pts + 1] = y + dy + 0.5
        pts[#pts + 1] = x + k + 0.5; pts[#pts + 1] = y + dy + 0.5
      end
      last = dx
    end
    g.points(pts)
  end

  function env.print(s, x, y, c)
    s = tostring(s)
    local fi = fontinfo[player.font_name] or fontinfo.default
    local lines = 1
    for _ in s:gmatch("\n") do lines = lines + 1 end
    if y == nil then            -- print(s) or print(s, colour): use the text cursor
      c = x
      x, y = st.curx, st.cury
      st.cury = st.cury + fi.h * lines
    end
    setc(c)
    g.print(s, px(x), py(y))
    return x + #s * fi.w
  end

  -- switch the text font: "default" (Monogram: clean, 6px per letter) or "small" (3x5, tiny)
  function env.font(name)
    name = name or "default"
    if not fontinfo[name] then error("unknown font '" .. tostring(name) .. "' (use \"default\" or \"small\")", 2) end
    player.font_name = name
    g.setFont(player.fonts[name])
  end

  -- how wide a piece of text is in pixels, with the current font
  function env.text_width(s)
    local fi = fontinfo[player.font_name] or fontinfo.default
    return #tostring(s) * fi.w
  end

  -- sprites -------------------------------------------------------------------
  -- names made in the Library: spr("hero") is the same as spr(1) if sprite 1 is called hero
  local function named(kind, v, what)
    if type(v) ~= "string" then return v end
    local n = assets.resolve(player.names, kind, v)
    if not n then error(("there's no %s called \"%s\" (names are made in the Library)"):format(what, v), 3) end
    return n
  end

  function env.spr(n, x, y, w, h, fx, fy)
    n = named("sprites", n, "sprite")
    local sheet = player.sheet
    if not sheet then return end
    local size = player.sprite_size
    local cols = floor(sheet:getWidth() / size)
    -- a big sprite (made 2x2 or 4x4 in the Sprites tab) is drawn whole unless you say otherwise
    local big = player.sizes and player.sizes[n]
    w, h = w or (big and big[1]) or 1, h or (big and big[2]) or 1
    local sx, sy = (n % cols) * size, floor(n / cols) * size
    env.sspr(sx, sy, w * size, h * size, x, y, nil, nil, fx, fy)
  end

  function env.sspr(sx, sy, sw, sh, dx, dy, dw, dh, fx, fy)
    local sheet = player.sheet
    if not sheet then return end
    dw, dh = dw or sw, dh or sh
    local q = player:quad(sx, sy, sw, sh)
    g.setColor(1, 1, 1, 1)
    local scx, scy = dw / sw, dh / sh
    local ox, oy = 0, 0
    if fx then scx = -scx; ox = sw end
    if fy then scy = -scy; oy = sh end
    local shaded = sprite_shader_on()
    g.draw(sheet, q, px(dx), py(dy), 0, scx, scy, ox, oy)
    if shaded then g.setShader() end
  end

  -- sprite flags: 8 on/off switches per sprite (set them in the sprite editor) -----
  function env.fget(n, f)
    n = named("sprites", n, "sprite")
    local bits = player.flags[n] or 0
    if f == nil then return bits end
    return math.floor(bits / 2 ^ f) % 2 == 1
  end

  function env.fset(n, f, v)
    n = named("sprites", n, "sprite")
    if v == nil then player.flags[n] = f; return end       -- fset(n, all_bits)
    local bits = player.flags[n] or 0
    local on = math.floor(bits / 2 ^ f) % 2 == 1
    if v and not on then bits = bits + 2 ^ f elseif (not v) and on then bits = bits - 2 ^ f end
    player.flags[n] = bits
  end

  -- map ---------------------------------------------------------------------------
  local function layer_of(l)
    local m = player.map
    if type(l) == "string" then
      for _, layer in ipairs(m.layers) do if layer.name == l then return layer end end
    end
    return m.layers[l or 1] or m.layers[1]
  end

  function env.mget(x, y, layer)
    local m = player.map
    x, y = floor(x), floor(y)
    if x < 0 or y < 0 or x >= m.width or y >= m.height then return 0 end
    return layer_of(layer).tiles[y * m.width + x + 1] or 0
  end

  function env.mset(x, y, v, layer)
    local m = player.map
    x, y = floor(x), floor(y)
    if x < 0 or y < 0 or x >= m.width or y >= m.height then return end
    layer_of(layer).tiles[y * m.width + x + 1] = named("sprites", v, "sprite")
  end

  -- map(tile_x, tile_y, screen_x, screen_y, tiles_wide, tiles_high, [flag], [layer])
  -- like PICO-8: draws part of the map; with [flag], only tiles whose sprite has that flag
  function env.map(cx, cy, sx, sy, cw, ch, flag, layer)
    local m = player.map
    cx, cy, sx, sy = floor(cx or 0), floor(cy or 0), sx or 0, sy or 0
    cw, ch = cw or m.width, ch or m.height
    local size = player.sprite_size
    local tiles = layer_of(layer).tiles
    -- tiles that are the first frame of a "plays on the map" animation show its current frame
    local moving = {}
    for _, a in pairs(player.anims or {}) do
      if a.map then moving[a.start] = a.start + (math.floor(player.frame / a.speed) % a.frames) * (a.step or 1) end
    end
    -- only draw what can be on screen
    local x0 = math.max(0, floor((st.camx - sx) / size))
    local y0 = math.max(0, floor((st.camy - sy) / size))
    local x1 = math.min(cw - 1, x0 + ceil(player.W / size) + 1)
    local y1 = math.min(ch - 1, y0 + ceil(player.H / size) + 1)
    for ty = y0, y1 do
      local my = cy + ty
      if my >= 0 and my < m.height then
        for tx = x0, x1 do
          local mx = cx + tx
          if mx >= 0 and mx < m.width then
            local n = tiles[my * m.width + mx + 1] or 0
            if n ~= 0 and (flag == nil or env.fget(n, flag)) then
              env.spr(moving[n] or n, sx + tx * size, sy + ty * size)
            end
          end
        end
      end
    end
  end

  -- animations: set them up in the sprite editor, then spr(anim("walk"), x, y) ---
  function env.anim(name, frame)
    local a = player.anims[name]
    if not a then error("no animation called '" .. tostring(name) .. "' (make one in the Sprites tab)", 2) end
    frame = frame or player.frame
    return a.start + (math.floor(frame / a.speed) % a.frames) * (a.step or 1)
  end

  -- objects placed in the map editor (spawn points, coins, doors...) -------------
  -- objects() gives all of them, objects("coin") only that type. Each is a copy:
  -- { x = pixels, y = pixels, type = "coin" }
  function env.objects(kind)
    local out = {}
    for _, o in ipairs(player.map.objects or {}) do
      if kind == nil or o.type == kind then
        local c = {}
        for k, v in pairs(o) do c[k] = v end      -- (a copy: x, y, type, and "to" for doors)
        out[#out + 1] = c
      end
    end
    return out
  end

  -- scenes: other maps in the same project (made in the Map tab). scene() says which one you're in.
  function env.scene(name)
    if name == nil then return player.scene end
    if not player.maps[name] then
      if not love.filesystem.getInfo(assets.scene_path(player.project.dir, name)) then
        error(("there's no scene called %q (scenes: %s)"):format(name, table.concat(assets.scenes(player.project.dir), ", ")), 2)
      end
      player.maps[name] = assets.load_map(player.project.dir, name)
    end
    player.scene, player.map = name, player.maps[name]
    env.map_width, env.map_height = player.map.width, player.map.height
    return name
  end

  -- doors: objects with "goes to" set in the Map tab. If t touches one, go to that scene and arrive at the
  -- door there that leads back (or the scene's "player" object). Returns true when it went through a door.
  function env.use_door(t)
    local on_door = false
    for _, o in ipairs(player.map.objects or {}) do
      if o.to and env.overlap(t, o) then on_door = true end
    end
    -- (just arrived through a door: it works again once you've stepped off it)
    if t.door_lock then
      if not on_door then t.door_lock = nil end
      return false
    end
    for _, o in ipairs(player.map.objects or {}) do
      if o.to and env.overlap(t, o) then
        local from = player.scene
        env.scene(o.to)
        local arrive
        for _, d in ipairs(player.map.objects or {}) do
          if d.to == from then arrive = d; break end
        end
        arrive = arrive or env.objects("player")[1]
        if arrive then
          t.x, t.y = arrive.x, arrive.y
          t.door_lock = true
        end
        return true
      end
    end
    return false
  end

  -- input ---------------------------------------------------------------------
  function env.btn(i) return player.input:btn(i) end
  function env.btnp(i) return player.input:btnp(i) end
  function env.key(k) return player.focused and love.keyboard.isDown(k) end
  function env.mouse() return player:mouse_state() end

  -- time ----------------------------------------------------------------------
  function env.time() return player.frame / 60 end
  env.t = env.time

  -- math (PICO-8 style: angles in turns, 0..1) ------------------------------------
  env.flr, env.ceil, env.abs, env.sqrt = floor, ceil, abs, sqrt
  env.min, env.max = math.min, math.max
  function env.mid(a, b, c)
    if a > b then a, b = b, a end
    return math.max(a, math.min(b, c))
  end
  function env.sgn(x) return x < 0 and -1 or 1 end
  function env.sin(x) return -math.sin(x * TAU) end
  function env.cos(x) return math.cos(x * TAU) end
  function env.atan2(dx, dy) return (math.atan2(-dy, dx) / TAU) % 1 end
  function env.rnd(x)
    if type(x) == "table" then return x[math.random(#x)] end
    return math.random() * (x or 1)
  end
  function env.srand(n) math.randomseed(n) end

  -- tables --------------------------------------------------------------------
  function env.add(t, v, i)
    if i then table.insert(t, i, v) else t[#t + 1] = v end
    return v
  end
  function env.del(t, v)
    for i = 1, #t do
      if t[i] == v then table.remove(t, i); return v end
    end
  end
  function env.deli(t, i) return table.remove(t, i or #t) end
  function env.count(t, v)
    if v == nil then return #t end
    local n = 0
    for i = 1, #t do if t[i] == v then n = n + 1 end end
    return n
  end
  -- safe to del() while looping, like PICO-8
  function env.all(t)
    local copy = {}
    for i = 1, #t do copy[i] = t[i] end
    local i = 0
    return function()
      i = i + 1
      return copy[i]
    end
  end
  function env.foreach(t, f) for v in env.all(t) do f(v) end end

  -- strings -------------------------------------------------------------------
  env.sub, env.tostr, env.tonum = string.sub, tostring, tonumber
  function env.chr(...) return string.char(...) end
  function env.ord(s, i) return s:byte(i or 1) end
  function env.split(s, sep, nums)
    sep = sep or ","
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
      out[#out + 1] = (nums ~= false and tonumber(part)) or part
    end
    return out
  end

  -- saving --------------------------------------------------------------------
  local savedir = "savedata/" .. player.project.id
  -- accepts plain names ("hiscore") and Picotron-style paths ("/appdata/hiscore.pod")
  local function save_path(name)
    local key = tostring(name):gsub("^/appdata/", ""):gsub("%.pod$", ""):gsub("[^%w_%-]", "_")
    return savedir .. "/" .. key .. ".json"
  end
  function env.store(name, value)
    love.filesystem.createDirectory(savedir)
    love.filesystem.write(save_path(name), json.encode(value, true))
  end
  function env.fetch(name)
    local path = save_path(name)
    if not love.filesystem.getInfo(path) then return nil end
    return (json.decode(love.filesystem.read(path)))
  end

  -- sound -------------------------------------------------------------------------
  -- sfx(n) plays sound effect n (made in the SFX tab). sfx(-1) stops all sounds.
  function env.sfx(n) player:play_sfx(named("sfx", n, "sound")) end
  -- music(n) plays your song from pattern n (made in the Music tab), looping. music(-1) stops.
  function env.music(n) player:play_music(named("music", n or 0, "song")) end

  -- debug -------------------------------------------------------------------------
  -- sound files you dropped into the project (sounds/ folder): sound("splash"), sound("theme", true) loops
  local sound_cache = {}
  function env.sound(name, loop)
    local src = sound_cache[name]
    if not src then
      local dir = player.project.dir .. "/sounds/"
      for _, ext in ipairs({ ".ogg", ".wav", ".mp3", ".flac" }) do
        if love.filesystem.getInfo(dir .. name .. ext) then
          src = love.audio.newSource(dir .. name .. ext, loop and "stream" or "static")
          break
        end
      end
      if not src then error("no sound file called '" .. tostring(name) .. "' (drop one on the window)", 2) end
      sound_cache[name] = src
    end
    local s = loop and src or src:clone()
    s:setLooping(loop and true or false)
    s:stop()
    s:play()
    player.playing[#player.playing + 1] = s
  end
  function env.stop_sound(name)
    if name and sound_cache[name] then sound_cache[name]:stop() return end
    if not name then for _, s in pairs(sound_cache) do s:stop() end end
  end

  -- include("enemies/slime") runs another script from your project (see Player:include)
  function env.include(name)
    local results = { player:include(name) } -- (not "return player:include()": that would hide the line number)
    return unpack(results)
  end

  function env.printh(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    player:log(table.concat(parts, " "))
  end

  -- timers, tweens, fades, overlap, tile_at, flag_at (see runtime/helpers.lua)
  player.run_jobs = require("runtime.helpers").install(env, player)
  -- dialogue, menus, state machines, path(), save slots, controllers, t() (see runtime/kit.lua)
  local k = require("runtime.kit").install(env, player)
  player.kit_update, player.kit_draw = k.update, k.draw
  return env
end

return api
