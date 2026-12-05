-- Code-free mode: a game described by settings and WHEN -> DO rules, turned into real Lua.
--
-- events.json:
-- { "player": { "look": "walk", "move": "platformer", "speed": 2, "jump": 6, "camera": true },
--   "looks": { "coin": "coin" },                     -- object type -> animation name or sprite number
--   "background": 12,
--   "rules": [ { "when": "touch", "arg": "coin",
--                "actions": [ { "do": "remove" }, { "do": "score", "arg": 1 }, { "do": "sfx", "arg": 0 } ] } ] }

local json = require("lib.json")
local events = {}

events.WHEN = {
  { id = "start", label = "game starts" },
  { id = "touch", label = "player touches", arg = "text", default = "coin" },
  { id = "button", label = "button pressed", arg = "number", default = 5, min = 0, max = 5 },
  { id = "score", label = "score reaches", arg = "number", default = 10, min = 1, max = 999 },
  { id = "timer", label = "every N seconds", arg = "number", default = 3, min = 1, max = 60 },
  { id = "fall", label = "player falls off" },
  { id = "cleared", label = "none left of", arg = "text", default = "coin" },
}
events.DO = {
  { id = "score", label = "add to score", arg = "number", default = 1, min = -99, max = 99 },
  { id = "remove", label = "remove it" },
  { id = "sfx", label = "play sound", arg = "number", default = 0, min = 0, max = 63 },
  { id = "music", label = "play music", arg = "number", default = 0, min = -1, max = 15 },
  { id = "say", label = "say", arg = "text", default = "hello!" },
  { id = "bounce", label = "bounce up" },
  { id = "restart", label = "restart game" },
  { id = "respawn", label = "back to start" },
  { id = "lives", label = "add to lives", arg = "number", default = -1, min = -9, max = 9 },
  { id = "shake", label = "shake screen" },
}

function events.find(list, id)
  for i, e in ipairs(list) do if e.id == id then return e, i end end
  return list[1], 1
end

function events.default()
  return {
    player = { look = 1, move = "platformer", speed = 2, jump = 6, camera = true, lives = 3 },
    looks = {},
    background = 12,
    rules = {
      { when = "touch", arg = "coin", actions = { { ["do"] = "remove" }, { ["do"] = "score", arg = 1 } } },
    },
  }
end

function events.load(dir)
  local raw = love.filesystem.read(dir .. "/events.json")
  local e = raw and json.decode(raw)
  if not e then return events.default() end
  local d = events.default()
  for k, v in pairs(d) do if e[k] == nil then e[k] = v end end
  for k, v in pairs(d.player) do if e.player[k] == nil then e.player[k] = v end end
  return e
end

-- the project's sprite size (8, 16 or 32), so the code it writes fits the sprites
local function sprite_size(dir)
  local raw = love.filesystem.read(dir .. "/project.json")
  local d = raw and json.decode(raw)
  return d and d.sprite_size or 16
end

function events.save(dir, e)
  love.filesystem.write(dir .. "/events.json", json.encode(e, true))
  love.filesystem.write(dir .. "/main.lua", events.generate(e, sprite_size(dir)))
end

-- how to draw a look: an animation name or a sprite number
local function look_expr(look)
  if type(look) == "number" then return tostring(look) end
  return ("anim(%q)"):format(tostring(look))
end

-- where: "touch" (inside the touching loop), "start" (inside _init) or nil
local function action_lines(actions, indent, where)
  local in_touch, in_start = where == "touch", where == "start"
  local out = {}
  for _, a in ipairs(actions) do
    local d, arg = a["do"], a.arg
    if d == "score" then out[#out + 1] = ("score += %d"):format(arg or 1)
    elseif d == "remove" then
      if in_touch then out[#out + 1] = "del(things, o)" else out[#out + 1] = "-- (remove it only works with \"player touches\")" end
    elseif d == "sfx" then out[#out + 1] = ("sfx(%d)"):format(arg or 0)
    elseif d == "music" then out[#out + 1] = ("music(%d)"):format(arg or 0)
    elseif d == "say" then out[#out + 1] = ("say(%q)"):format(tostring(arg or ""))
    elseif d == "bounce" then out[#out + 1] = "p.dy = -jump_power * 0.8"
    elseif d == "restart" then
      if in_start then out[#out + 1] = "-- (restart game does nothing when the game is just starting)"
      else out[#out + 1] = "_init()"; out[#out + 1] = "do return end -- stop here: the game starts over" end
    elseif d == "respawn" then out[#out + 1] = "p.x, p.y, p.dx, p.dy = start.x, start.y, 0, 0"
    elseif d == "lives" then
      out[#out + 1] = ("lives += %d"):format(arg or -1)
      if not in_start then out[#out + 1] = "if lives <= 0 then _init() return end -- out of lives: start over" end
    elseif d == "shake" then out[#out + 1] = "shake = 12"
    end
  end
  if #out == 0 then out[1] = "-- (no actions yet)" end
  for i, l in ipairs(out) do out[i] = indent .. l end
  return table.concat(out, "\n")
end

-- does any rule use this action?
local function uses(e, what)
  for _, r in ipairs(e.rules) do
    for _, a in ipairs(r.actions) do if a["do"] == what then return true end end
  end
  return false
end

function events.generate(e, size)
  local p = e.player
  -- numbers for the player's box, worked out from the sprite size (shown here for 16x16 sprites)
  local S = size or 16
  local XL = math.max(1, math.floor(S / 8))         -- 2: left edge, a little in from the side
  local XR = S - 1 - math.floor(S * 3 / 16)         -- 13: right edge
  local YT = math.floor(S / 4)                      -- 4: top edge (top-down)
  local F1, F2 = math.floor(S * 3 / 16), S - math.floor(S / 4)   -- 3, 12: where the feet are
  local has_lives, has_shake = uses(e, "lives"), uses(e, "shake")
  local L = {}
  local function add(s) L[#L + 1] = s end
  add("-- made in the Events tab (code-free mode).")
  add("-- every block you set up there becomes a few lines below. read along to learn how it works!")
  add("-- (changes here get replaced the next time the Events tab saves, unless you switch to code.)")
  add("")
  add(("move_speed = %s"):format(p.speed))
  add(("jump_power = %s"):format(p.jump))
  add("")
  add("function _init()")
  add("  score = 0")
  add("  msg, msg_t = \"\", 0")
  add("  reached = {}")
  add("  ticks = 0")
  if has_lives then add(("  lives = %d"):format(p.lives or 3)) end
  if has_shake then add("  shake = 0") end
  add("  -- the player starts where you put the \"player\" object in the map")
  add("  start = objects(\"player\")[1] or { x = 32, y = 32 }")
  add("  p = { x = start.x, y = start.y, dx = 0, dy = 0, face = 1, ground = false }")
  add("  -- every other object from the map")
  add("  things = {}")
  add("  for o in all(objects()) do")
  add("    if o.type != \"player\" then add(things, o) end")
  add("  end")
  for _, r in ipairs(e.rules) do
    if r.when == "start" then
      add("  -- WHEN game starts")
      add(action_lines(r.actions, "  ", "start"))
    end
  end
  add("end")
  add("")
  add("-- solid tiles are sprites with flag 0 turned on")
  add("function solid(x, y)")
  add(("  return fget(mget(flr(x / %d), flr(y / %d)), 0)"):format(S, S))
  add("end")
  add("")
  add("function say(text)")
  add("  msg, msg_t = text, 150")
  add("end")
  add("")
  add("-- how many things of one type are left?")
  add("function count_type(kind)")
  add("  local n = 0")
  add("  for o in all(things) do")
  add("    if o.type == kind then n += 1 end")
  add("  end")
  add("  return n")
  add("end")
  add("")
  add("function _update()")
  add("  ticks += 1")
  if p.move == "topdown" then
    add("  -- top-down movement: arrows move in four directions, walls stop you")
    add("  p.dx, p.dy = 0, 0")
    add("  if btn(0) then p.dx = -move_speed; p.face = -1 end")
    add("  if btn(1) then p.dx = move_speed; p.face = 1 end")
    add("  if btn(2) then p.dy = -move_speed end")
    add("  if btn(3) then p.dy = move_speed end")
    add("  p.x += p.dx")
    add(("  if solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) then p.x -= p.dx end")
      :format(XL, YT, XR, YT, XL, S - 1, XR, S - 1))
    add("  p.y += p.dy")
    add(("  if solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) then p.y -= p.dy end")
      :format(XL, YT, XR, YT, XL, S - 1, XR, S - 1))
  else
    add("  -- platformer movement: arrows walk, Z jumps, gravity pulls you down")
    add("  p.dx = 0")
    add("  if btn(0) then p.dx = -move_speed; p.face = -1 end")
    add("  if btn(1) then p.dx = move_speed; p.face = 1 end")
    add("  if p.ground and btnp(4) then p.dy = -jump_power end")
    add("  p.dy = min(p.dy + 0.35, 6)")
    add("  p.x += p.dx")
    add(("  if solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) then p.x -= p.dx end"):format(XL, S / 2, XR, S / 2))
    add("  p.y += p.dy")
    add("  p.ground = false")
    add(("  if p.dy > 0 and (solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d)) then"):format(F1, S, F2, S))
    add(("    p.y = flr((p.y + %d) / %d) * %d - %d"):format(S, S, S, S))
    add("    p.dy = 0")
    add("    p.ground = true")
    add("  end")
    add(("  if p.dy < 0 and (solid(p.x + %d, p.y) or solid(p.x + %d, p.y)) then p.dy = 0 end"):format(F1, F2))
  end
  -- touch rules
  local touch = {}
  for _, r in ipairs(e.rules) do if r.when == "touch" then touch[#touch + 1] = r end end
  if #touch > 0 then
    add("")
    add("  -- touching things")
    add("  for o in all(things) do")
    add(("    if abs(o.x - p.x) < %d and abs(o.y - p.y) < %d then"):format(math.floor(S * 3 / 4), S + 1))
    for _, r in ipairs(touch) do
      add(("      -- WHEN player touches %q"):format(tostring(r.arg)))
      add(("      if o.type == %q then"):format(tostring(r.arg)))
      add(action_lines(r.actions, "        ", "touch"))
      add("      end")
    end
    add("    end")
    add("  end")
  end
  for _, r in ipairs(e.rules) do
    if r.when == "button" then
      add("")
      add(("  -- WHEN button %d is pressed"):format(r.arg or 5))
      add(("  if btnp(%d) then"):format(r.arg or 5))
      add(action_lines(r.actions, "    "))
      add("  end")
    elseif r.when == "score" then
      add("")
      add(("  -- WHEN score reaches %d (only once)"):format(r.arg or 10))
      add(("  if score >= %d and not reached[%d] then"):format(r.arg or 10, r.arg or 10))
      add(("    reached[%d] = true"):format(r.arg or 10))
      add(action_lines(r.actions, "    "))
      add("  end")
    elseif r.when == "timer" then
      local n = r.arg or 3
      add("")
      add(("  -- WHEN every %d second(s): the game runs 60 ticks a second"):format(n))
      add(("  if ticks %% %d == 0 then"):format(n * 60))
      add(action_lines(r.actions, "    "))
      add("  end")
    elseif r.when == "fall" then
      add("")
      add("  -- WHEN the player falls off the bottom of the map")
      add(("  if p.y > map_height * %d then"):format(S))
      add(action_lines(r.actions, "    "))
      add("    -- still down there? put them back at the start so this doesn't repeat forever")
      add(("    if p.y > map_height * %d then p.x, p.y, p.dy = start.x, start.y, 0 end"):format(S))
      add("  end")
    elseif r.when == "cleared" then
      local kind = tostring(r.arg or "coin")
      add("")
      add(("  -- WHEN there are no %q things left (only once)"):format(kind))
      add(("  if not reached[%q] and count_type(%q) == 0 then"):format("none:" .. kind, kind))
      add(("    reached[%q] = true"):format("none:" .. kind))
      add(action_lines(r.actions, "    "))
      add("  end")
    end
  end
  add("")
  add("  if msg_t > 0 then msg_t -= 1 end")
  if has_shake then add("  if shake > 0 then shake -= 1 end") end
  add("end")
  add("")
  add("function _draw()")
  add(("  cls(%d)"):format(e.background or 12))
  local shake_add = has_shake and " + rnd(shake) - shake / 2" or ""
  if p.camera then
    add("  -- the camera follows the player")
    add(("  camera(max(0, p.x - screen_width / 2)%s, max(0, p.y - screen_height / 2)%s)"):format(shake_add, shake_add))
  elseif has_shake then
    add("  -- a little wobble when the screen shakes")
    add("  camera(rnd(shake) - shake / 2, rnd(shake) - shake / 2)")
  end
  add("  map()")
  add("  for o in all(things) do")
  local first = true
  local types = {}
  for t in pairs(e.looks) do types[#types + 1] = t end
  table.sort(types)
  for _, t in ipairs(types) do
    add(("    %sif o.type == %q then spr(%s, o.x, o.y) end"):format(first and "" or "", t, look_expr(e.looks[t])))
    first = false
  end
  if #types == 0 then add("    -- (pick looks for your objects in the Events tab)") end
  add("  end")
  add("  -- the player, flipped when facing left")
  add(("  local look = %s"):format(look_expr(p.look)))
  if type(p.look) ~= "number" then
    add("  if p.dx == 0 and p.dy == 0 then look = " .. look_expr(p.look):gsub("%)$", ", 0)") .. " end")
  end
  add("  spr(look, p.x, p.y, 1, 1, p.face < 0)")
  add("  camera()")
  add("  print(\"score: \" .. score, 8, 8, 7)")
  if has_lives then
    add("  -- one little heart per life")
    add("  for i = 1, lives do circfill(screen_width - 12 * i, 12, 4, 8) end")
  end
  add("  if msg_t > 0 then")
  add("    local w = text_width(msg) + 16")
  add("    rectfill(240 - w / 2, 220, 240 + w / 2, 240, 1)")
  add("    print(msg, 248 - w / 2, 226, 7)")
  add("  end")
  add("end")
  return table.concat(L, "\n") .. "\n"
end

return events
