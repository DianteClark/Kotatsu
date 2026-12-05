-- The Kotatsu game API: every function a game can call.
-- Built fresh for each run, so games are sandboxed from the editor.

local palette = require("runtime.palette")
local json = require("lib.json")

local api = {}

local floor, ceil, sqrt, abs = math.floor, math.ceil, math.sqrt, math.abs
local TAU = math.pi * 2

function api.new(player)
  local g = love.graphics
  local st = { color = 7, camx = 0, camy = 0, curx = 0, cury = 0 }
  local env = {}

  local function setc(c)
    if c ~= nil then st.color = c end
    g.setColor(palette.color(st.color))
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
    if y == nil then            -- print(s) or print(s, colour): use the text cursor
      c = x
      x, y = st.curx, st.cury
      st.cury = st.cury + 6
    end
    setc(c)
    g.print(s, px(x), py(y))
    return x + #s * 4
  end

  -- sprites -------------------------------------------------------------------
  function env.spr(n, x, y, w, h, fx, fy)
    local sheet = player.sheet
    if not sheet then return end
    local size = player.sprite_size
    local cols = floor(sheet:getWidth() / size)
    w, h = w or 1, h or 1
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
    g.draw(sheet, q, px(dx), py(dy), 0, scx, scy, ox, oy)
  end

  -- input ---------------------------------------------------------------------
  function env.btn(i) return player.input:btn(i) end
  function env.btnp(i) return player.input:btnp(i) end
  function env.key(k) return player.focused and love.keyboard.isDown(k) end
  function env.mouse()
    local mx, my = player:mouse_pos()
    local b = 0
    if love.mouse.isDown(1) then b = b + 1 end
    if love.mouse.isDown(2) then b = b + 2 end
    if love.mouse.isDown(3) then b = b + 4 end
    return mx, my, b
  end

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

  -- sound (coming in Milestone 3) and debug ------------------------------------
  function env.sfx() end
  function env.music() end
  function env.printh(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
    player:log(table.concat(parts, " "))
  end

  return env
end

return api
