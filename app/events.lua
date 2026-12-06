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
  { id = "hazard", label = "player touches hazard" },
  { id = "cleared", label = "none left of", arg = "text", default = "coin" },
  { id = "hit", label = "bullet hits", arg = "text", default = "alien" },
  { id = "var", label = "variable reaches", arg = "text", default = "keys", arg2 = "number", default2 = 3, min2 = -99, max2 = 999 },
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
  { id = "spawn", label = "make a", arg = "text", default = "alien" },
  { id = "addvar", label = "add to variable", arg = "text", default = "keys", arg2 = "number", default2 = 1, min2 = -99, max2 = 99 },
  { id = "teleport", label = "move player to", arg = "text", default = "door" },
  { id = "scene", label = "go to scene", arg = "text", default = "cave" },
}

-- how things in the map can move (the Events tab's "moves" button)
events.MOVES = {
  { id = "still", label = "stays still" },
  { id = "patrol", label = "walks back and forth" },
  { id = "chase", label = "chases the player" },
  { id = "fall", label = "flies down" },
  { id = "float", label = "bobs up and down" },
}

function events.find(list, id)
  for i, e in ipairs(list) do if e.id == id then return e, i end end
  return list[1], 1
end

function events.default()
  return {
    player = { look = 1, move = "platformer", speed = 2, jump = 6, camera = true, lives = 3, shoot = false },
    moves = {},     -- object type -> { move = "patrol", speed = 1 }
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
  e.moves = e.moves or {}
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
  local scenes = #require("runtime.assets").scenes(dir) > 1
  love.filesystem.write(dir .. "/main.lua", events.generate(e, sprite_size(dir), scenes))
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
    elseif d == "spawn" then
      out[#out + 1] = ("spawn(%q)  -- a new one appears at the top of the screen"):format(tostring(arg or "alien"))
    elseif d == "addvar" then
      out[#out + 1] = ("vars[%q] = (vars[%q] or 0) + %d"):format(tostring(arg or "keys"), tostring(arg or "keys"), a.arg2 or 1)
    elseif d == "teleport" then
      out[#out + 1] = ("teleport(%q)"):format(tostring(arg or "door"))
    elseif d == "scene" then
      out[#out + 1] = ("go_scene(%q)"):format(tostring(arg or "cave"))
      if in_touch then out[#out + 1] = "break   -- (the old scene's things are gone now)" end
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

-- scenes: true when the project has more than one scene (then doors and "go to scene" are written in)
function events.generate(e, size, scenes)
  local p = e.player
  -- numbers for the player's box, worked out from the sprite size (shown here for 16x16 sprites)
  local S = size or 16
  local XL = math.max(1, math.floor(S / 8))         -- 2: left edge, a little in from the side
  local XR = S - 1 - math.floor(S * 3 / 16)         -- 13: right edge
  local YT = math.floor(S / 4)                      -- 4: top edge (top-down)
  local F1, F2 = math.floor(S * 3 / 16), S - math.floor(S / 4)   -- 3, 12: where the feet are
  local has_lives, has_shake = uses(e, "lives"), uses(e, "shake")
  local has_teleport = uses(e, "teleport")
  local shoots = p.shoot
  -- named variables used anywhere (shown on screen under the score)
  local var_names, seen_var = {}, {}
  for _, r in ipairs(e.rules) do
    local function note(name) if name and not seen_var[name] then seen_var[name] = true; var_names[#var_names + 1] = name end end
    if r.when == "var" then note(tostring(r.arg)) end
    for _, a in ipairs(r.actions) do if a["do"] == "addvar" then note(tostring(a.arg)) end end
  end
  table.sort(var_names)
  local moves = e.moves or {}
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
  if #var_names > 0 then add("  vars = {}   -- your named variables (Events: \"add to variable\")") end
  if shoots then add("  bullets, reload = {}, 0") end
  add("  -- the player starts where you put the \"player\" object in the map")
  add("  start = objects(\"player\")[1] or { x = 32, y = 32 }")
  add("  p = { x = start.x, y = start.y, dx = 0, dy = 0, face = 1, ground = false }")
  add("  load_things()")
  for _, r in ipairs(e.rules) do
    if r.when == "start" then
      add("  -- WHEN game starts")
      add(action_lines(r.actions, "  ", "start"))
    end
  end
  add("end")
  add("")
  add("-- every object in the map (except the player) becomes a \"thing\" the rules can use")
  add("function load_things()")
  add("  things = {}")
  add("  for o in all(objects()) do")
  add("    if o.type != \"player\" then o.y0 = o.y; add(things, o) end")
  add("  end")
  add("end")
  add("")
  if scenes or uses(e, "scene") then
    add("-- going to another scene (a map made in the Map tab): you arrive at the door that leads back,")
    add("-- or where that scene's player object is")
    add("function go_scene(name)")
    add("  local from = scene()")
    add("  scene(name)")
    add("  load_things()")
    add("  local arrive")
    add("  for o in all(objects()) do if o.to == from then arrive = o end end")
    add("  arrive = arrive or objects(\"player\")[1]")
    add("  if arrive then p.x, p.y = arrive.x, arrive.y end")
    add("  p.dx, p.dy, p.door_lock = 0, 0, true")
    add("  start = { x = p.x, y = p.y }")
    add("end")
    add("")
  end
  add("-- walls: painted with Collision in the Map tab (or, if none is painted, sprites with flag 0)")
  add("function solid(x, y)")
  add("  return is_solid(x, y)")
  add("end")
  add("")
  add("-- landing: on a wall, or on top of a one-way platform you were above")
  add("function lands_on(x, y, old_bottom)")
  add("  if solid(x, y) then return true end")
  add(("  return collision(x, y) == \"platform\" and old_bottom <= flr(y / %d) * %d"):format(S, S))
  add("end")
  add("")
  add("function say(text)")
  add("  msg, msg_t = text, 150")
  add("end")
  add("")
  if uses(e, "spawn") then
    add("-- a new thing of this type, somewhere along the top of the screen")
    add("function spawn(kind)")
    add(("  add(things, { type = kind, x = flr(rnd(screen_width - %d)), y = -%d, y0 = -%d })"):format(S, S, S))
    add("end")
    add("")
  end
  if has_teleport then
    add("-- move the player onto the first thing of this type (doors!)")
    add("function teleport(kind)")
    add("  for o in all(things) do")
    add("    if o.type == kind then")
    add("      p.x, p.y, p.dx, p.dy = o.x, o.y, 0, 0")
    add("      p.cool = 30   -- half a second before touching works again (so doors don't bounce you back)")
    add("      return")
    add("    end")
    add("  end")
    add("end")
    add("")
  end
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
  if p.move == "shooter" then
    add("  -- shooter movement: arrows move anywhere on the screen (no walls)")
    add("  if btn(0) then p.x -= move_speed end")
    add("  if btn(1) then p.x += move_speed end")
    add("  if btn(2) then p.y -= move_speed end")
    add("  if btn(3) then p.y += move_speed end")
    add(("  p.x = mid(0, p.x, screen_width - %d)"):format(S))
    add(("  p.y = mid(0, p.y, screen_height - %d)"):format(S))
  elseif p.move == "topdown" then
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
    add("  -- ladders (painted with Collision): up and down climb, and there's no falling while you hold on")
    add(("  local on_ladder = touching({ x = p.x + %d, y = p.y, w = %d, h = %d }, \"ladder\")"):format(XL, XR - XL, S))
    add("  if on_ladder and (btn(2) or btn(3)) then p.climbing = true end")
    add("  if not on_ladder or btnp(4) then p.climbing = false end")
    add("  if p.climbing then")
    add("    p.dy = 0")
    add("    if btn(2) then p.dy = -move_speed end")
    add("    if btn(3) then p.dy = move_speed end")
    add("  else")
    add("    p.dy = min(p.dy + 0.35, 6)")
    add("  end")
    add("  p.x += p.dx")
    add(("  if solid(p.x + %d, p.y + %d) or solid(p.x + %d, p.y + %d) then p.x -= p.dx end"):format(XL, S / 2, XR, S / 2))
    add("  p.y += p.dy")
    add("  p.ground = false")
    add(("  if p.dy > 0 and (lands_on(p.x + %d, p.y + %d, p.y - p.dy + %d) or lands_on(p.x + %d, p.y + %d, p.y - p.dy + %d)) then")
      :format(F1, S, S, F2, S, S))
    add(("    p.y = flr((p.y + %d) / %d) * %d - %d"):format(S, S, S, S))
    add("    p.dy = 0")
    add("    p.ground = true")
    add("  end")
    add(("  if p.dy < 0 and (solid(p.x + %d, p.y) or solid(p.x + %d, p.y)) then p.dy = 0 end"):format(F1, F2))
  end
  if scenes then
    add("")
    add("  -- doors (objects with \"goes to\" in the Map tab) take you to another scene")
    add("  if use_door(p) then")
    add("    load_things()")
    add("    start = { x = p.x, y = p.y }")
    add("    p.dx, p.dy = 0, 0")
    add("  end")
  end
  -- things that move by themselves
  local moving_types = {}
  for t, m in pairs(moves) do if m.move and m.move ~= "still" then moving_types[#moving_types + 1] = t end end
  table.sort(moving_types)
  if #moving_types > 0 then
    add("")
    add("  -- things that move by themselves")
    add("  for o in all(things) do")
    for i, t in ipairs(moving_types) do
      local m, sp = moves[t].move, moves[t].speed or 1
      add(("    %sif o.type == %q then"):format(i == 1 and "" or "else", t))
      if m == "patrol" then
        add(("      -- walks back and forth, turning at walls%s"):format(p.move == "platformer" and " and edges" or ""))
        add("      o.dir = o.dir or 1")
        add(("      o.x += o.dir * %s"):format(sp))
        local edge = p.move == "platformer" and (" or not solid(o.x + (o.dir > 0 and %d or 0), o.y + %d)"):format(S - 1, S) or ""
        add(("      if solid(o.x + (o.dir > 0 and %d or 0), o.y + %d)%s then o.dir = -o.dir end"):format(S - 1, S / 2, edge))
      elseif m == "chase" then
        add("      -- heads towards the player")
        add(("      if o.x < p.x then o.x += %s elseif o.x > p.x then o.x -= %s end"):format(sp, sp))
        if p.move ~= "platformer" then
          add(("      if o.y < p.y then o.y += %s elseif o.y > p.y then o.y -= %s end"):format(sp, sp))
        end
      elseif m == "fall" then
        add("      -- flies down the screen, and is gone when it reaches the bottom")
        add(("      o.y += %s"):format(sp))
        add("      if o.y > screen_height + 16 then del(things, o) end")
      elseif m == "float" then
        add("      -- bobs gently up and down around where it started")
        add(("      o.y = (o.y0 or o.y) + sin(ticks / %d) * 6"):format(math.max(20, math.floor(120 / sp))))
      end
    end
    add("    end")
    add("  end")
  end
  if shoots then
    add("")
    local up = p.move == "shooter"
    add(up and "  -- X shoots upwards" or "  -- X shoots the way you're facing")
    add("  reload = max(0, reload - 1)")
    add("  if btn(5) and reload == 0 then")
    if up then
      add(("    add(bullets, { x = p.x + %d, y = p.y, dx = 0, dy = -6 })"):format(S / 2 - 1))
    else
      add(("    add(bullets, { x = p.x + %d, y = p.y + %d, dx = p.face * 6, dy = 0 })"):format(S / 2 - 1, S / 2 - 1))
    end
    add("    reload = 10")
    add("  end")
    add("  for b in all(bullets) do")
    add("    b.x += b.dx")
    add("    b.y += b.dy")
    add("    -- gone when it leaves the screen (or hits a wall)")
    add("    local sx, sy = b.x - (cam_x or 0), b.y - (cam_y or 0)")
    add("    if sx < -8 or sx > screen_width + 8 or sy < -8 or sy > screen_height + 8 or solid(b.x, b.y) then")
    add("      del(bullets, b)")
    add("    end")
    local hits = {}
    for _, r in ipairs(e.rules) do if r.when == "hit" then hits[#hits + 1] = r end end
    if #hits > 0 then
      add("    for o in all(things) do")
      add(("      if b.x > o.x - 2 and b.x < o.x + %d and b.y > o.y - 4 and b.y < o.y + %d then"):format(S + 1, S + 1))
      for _, r in ipairs(hits) do
        add(("        -- WHEN a bullet hits %q"):format(tostring(r.arg)))
        add(("        if o.type == %q then"):format(tostring(r.arg)))
        add("          del(bullets, b)")
        add(action_lines(r.actions, "          ", "touch"))
        add("        end")
      end
      add("      end")
      add("    end")
    end
    add("  end")
  end
  if has_teleport then add("  if (p.cool or 0) > 0 then p.cool -= 1 end") end

  -- touch rules
  local touch = {}
  for _, r in ipairs(e.rules) do if r.when == "touch" then touch[#touch + 1] = r end end
  if #touch > 0 then
    add("")
    add("  -- touching things")
    add(has_teleport and "  for o in all(things) do if (p.cool or 0) == 0 then" or "  for o in all(things) do")
    add(("    if abs(o.x - p.x) < %d and abs(o.y - p.y) < %d then"):format(math.floor(S * 3 / 4), S + 1))
    for _, r in ipairs(touch) do
      add(("      -- WHEN player touches %q"):format(tostring(r.arg)))
      add(("      if o.type == %q then"):format(tostring(r.arg)))
      add(action_lines(r.actions, "        ", "touch"))
      add("      end")
    end
    add("    end")
    add(has_teleport and "  end end" or "  end")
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
    elseif r.when == "hazard" then
      local box = ("{ x = p.x + %d, y = p.y + %d, w = %d, h = %d }"):format(XL, YT, XR - XL, S - YT)
      add("")
      add("  -- WHEN the player touches a hazard (painted with Collision in the Map tab)")
      add(("  if touching(%s, \"hazard\") then"):format(box))
      add(action_lines(r.actions, "    "))
      add("    -- still on it? back to the start, so this doesn't happen every frame")
      add(("    if touching(%s, \"hazard\") then p.x, p.y, p.dy = start.x, start.y, 0 end"):format(box))
      add("  end")
    elseif r.when == "var" then
      local name, n = tostring(r.arg or "keys"), r.arg2 or 3
      add("")
      add(("  -- WHEN variable %s reaches %d (only once)"):format(name, n))
      add(("  if not reached[%q] and (vars[%q] or 0) >= %d then"):format("var:" .. name .. ":" .. n, name, n))
      add(("    reached[%q] = true"):format("var:" .. name .. ":" .. n))
      add(action_lines(r.actions, "    "))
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
    add("  cam_x, cam_y = max(0, p.x - screen_width / 2), max(0, p.y - screen_height / 2)")
    add(("  camera(cam_x%s, cam_y%s)"):format(shake_add, shake_add))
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
  if shoots then
    add("  for b in all(bullets) do rectfill(b.x, b.y, b.x + 2, b.y + 4, 10) end")
  end
  add("  -- the player, flipped when facing left")
  add(("  local look = %s"):format(look_expr(p.look)))
  if type(p.look) ~= "number" then
    add("  if p.dx == 0 and p.dy == 0 then look = " .. look_expr(p.look):gsub("%)$", ", 0)") .. " end")
  end
  add("  spr(look, p.x, p.y, 1, 1, p.face < 0)")
  add("  camera()")
  add("  print(\"score: \" .. score, 8, 8, 7)")
  for i, name in ipairs(var_names) do
    add(("  print(%q .. (vars[%q] or 0), 8, %d, 7)"):format(name .. ": ", name, 8 + i * 12))
  end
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
