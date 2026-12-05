-- The recipe drawer: small, commented pieces of code you can drop into a script (command palette:
-- "Recipe: ..."). Each one is a helper you call from your own _update / _draw, so it never replaces
-- what you've written. They only use Kotatsu's own commands, and the tests run every one.

return {
  { name = "Move in 4 directions", about = "Arrows move a thing. Call move4(p, 2) in _update.", code = [[
-- move a thing with the arrow keys. p needs x and y. speed: pixels per frame
function move4(p, speed)
  if btn(0) then p.x -= speed end
  if btn(1) then p.x += speed end
  if btn(2) then p.y -= speed end
  if btn(3) then p.y += speed end
  -- stay on the screen
  p.x = mid(0, p.x, screen_width - 16)
  p.y = mid(0, p.y, screen_height - 16)
end
]] },
  { name = "Gravity and jumping", about = "Falling and jumping with Z. Call fall_and_jump(p, floor_y).", code = [[
-- gravity pulls p down; Z jumps when standing. p needs x, y and dy (speed up/down)
function fall_and_jump(p, floor_y)
  p.dy = (p.dy or 0) + 0.35          -- gravity: fall a little faster every frame
  p.dy = min(p.dy, 6)                -- but not too fast
  p.y += p.dy
  p.on_ground = false
  if p.y >= floor_y then             -- landed
    p.y, p.dy, p.on_ground = floor_y, 0, true
  end
  if p.on_ground and btnp(4) then p.dy = -6 end   -- jump!
end
]] },
  { name = "Solid tiles (walls)", about = "Is there a wall here? Sprites with flag 0 on are solid.", code = [[
-- true when the map tile under pixel (x, y) is solid (its sprite has flag 0 turned on)
function solid(x, y)
  return fget(mget(flr(x / tile_size), flr(y / tile_size)), 0)
end

-- move p by dx, dy, stopping at walls. p is a 16x16 box at p.x, p.y
function move_with_walls(p, dx, dy)
  p.x += dx
  if solid(p.x + 2, p.y + 2) or solid(p.x + 13, p.y + 2) or solid(p.x + 2, p.y + 15) or solid(p.x + 13, p.y + 15) then
    p.x -= dx
  end
  p.y += dy
  if solid(p.x + 2, p.y + 2) or solid(p.x + 13, p.y + 2) or solid(p.x + 2, p.y + 15) or solid(p.x + 13, p.y + 15) then
    p.y -= dy
  end
end
]] },
  { name = "Shooting", about = "X shoots bullets. Call shoot_update(p) and shoot_draw().", code = [[
bullets = {}

-- X fires a bullet from p (a short wait between shots)
function shoot_update(p)
  p.reload = max(0, (p.reload or 0) - 1)
  if btn(5) and p.reload == 0 then
    add(bullets, { x = p.x + 6, y = p.y, dy = -5 })
    p.reload = 8
  end
  for b in all(bullets) do
    b.y += b.dy
    if b.y < -8 then del(bullets, b) end   -- gone off the top
  end
end

function shoot_draw()
  for b in all(bullets) do rectfill(b.x, b.y, b.x + 2, b.y + 5, 10) end
end
]] },
  { name = "Hitting things (boxes)", about = "Do two boxes touch? hits(a, b) with x, y, w, h.", code = [[
-- true when box a touches box b. Each needs x, y and w, h (width, height; 16 if missing)
function hits(a, b)
  local aw, ah, bw, bh = a.w or 16, a.h or 16, b.w or 16, b.h or 16
  return a.x < b.x + bw and b.x < a.x + aw and a.y < b.y + bh and b.y < a.y + ah
end
]] },
  { name = "Enemy that follows you", about = "Call chase(e, p, 1) to move e towards p.", code = [[
-- move e a little towards target, speed pixels per frame
function chase(e, target, speed)
  local dx, dy = target.x - e.x, target.y - e.y
  local dist = sqrt(dx * dx + dy * dy)
  if dist > 1 then
    e.x += dx / dist * speed
    e.y += dy / dist * speed
  end
end
]] },
  { name = "Camera that follows", about = "Keeps the player in the middle. Call follow_camera(p) at the top of _draw.", code = [[
-- point the camera at p (call before drawing the map), and camera() again before drawing the score
function follow_camera(p)
  camera(max(0, p.x - screen_width / 2), max(0, p.y - screen_height / 2))
end
]] },
  { name = "Particles (sparkles)", about = "puff(x, y, colour) makes sparkles. Call particles_update/draw.", code = [[
particles = {}

-- a little burst of sparkles at x, y
function puff(x, y, c)
  for i = 1, 12 do
    add(particles, { x = x, y = y, dx = rnd(4) - 2, dy = rnd(4) - 3, life = 20 + rnd(15), c = c or 10 })
  end
end

function particles_update()
  for p in all(particles) do
    p.x += p.dx
    p.y += p.dy
    p.dy += 0.15                      -- fall a little
    p.life -= 1
    if p.life <= 0 then del(particles, p) end
  end
end

function particles_draw()
  for p in all(particles) do pset(p.x, p.y, p.c) end
end
]] },
  { name = "Screen shake", about = "shake(8) wobbles the screen. Call shake_camera() at the top of _draw.", code = [[
shaking = 0

function shake(amount) shaking = amount end

-- call at the top of _draw (instead of camera())
function shake_camera()
  camera(rnd(shaking) - shaking / 2, rnd(shaking) - shaking / 2)
  shaking = max(0, shaking - 0.5)
end
]] },
  { name = "Talking (dialogue box)", about = "talk(\"hi!\") shows a box. Call talk_update/talk_draw.", code = [[
talking = nil

-- show some text in a box at the bottom; Z closes it
function talk(text) talking = { text = text, shown = 0 } end

function talk_update()
  if not talking then return false end
  talking.shown = min(#talking.text, talking.shown + 0.5)    -- letters appear one by one
  if btnp(4) then
    if talking.shown < #talking.text then talking.shown = #talking.text else talking = nil end
  end
  return true    -- (true while talking, so you can pause the game)
end

function talk_draw()
  if not talking then return end
  rectfill(16, screen_height - 64, screen_width - 16, screen_height - 16, 1)
  rect(16, screen_height - 64, screen_width - 16, screen_height - 16, 7)
  print(sub(talking.text, 1, flr(talking.shown)), 28, screen_height - 52, 7)
end
]] },
  { name = "Scenes (title, play, game over)", about = "go(title) switches scenes. Each scene has update and draw.", code = [[
-- each scene is a table with update() and draw() (and start() if it needs to set things up)
title = {}
function title.update() if btnp(4) then go(play) end end
function title.draw() cls(1) print("my game", screen_width / 2 - 24, 100, 7) print("press z", screen_width / 2 - 24, 130, 6) end

play = {}
function play.start() score = 0 end
function play.update() if btnp(5) then go(title) end end
function play.draw() cls(0) print("score: " .. score, 8, 8, 7) end

function go(scene)
  current = scene
  if scene.start then scene.start() end
end
-- then use: function _init() go(title) end, _update: current.update(), _draw: current.draw()
]] },
  { name = "Save a high score", about = "Keeps the best score even after the game closes.", code = [[
-- call when the game ends: remembers the best score ever
function save_best(score)
  local best = fetch("best") or 0
  if score > best then store("best", score) end
end

function best_score() return fetch("best") or 0 end
]] },
  { name = "Timer (do it later)", about = "later(60, fn) runs fn in one second. Call timers_update() in _update.", code = [[
timers = {}

-- run fn after some frames (60 frames = 1 second)
function later(frames, fn) add(timers, { t = frames, fn = fn }) end

function timers_update()
  for t in all(timers) do
    t.t -= 1
    if t.t <= 0 then del(timers, t) t.fn() end
  end
end
]] },
  { name = "Blink (flash when hurt)", about = "blink(p) makes p flash for a moment. Draw p only when visible(p).", code = [[
-- start flashing p (e.g. when it gets hurt)
function blink(p) p.blink = 60 end

-- true when p should be drawn this frame (it flickers while blinking)
function visible(p)
  if (p.blink or 0) > 0 then
    p.blink -= 1
    return p.blink % 8 < 4
  end
  return true
end
]] },
}
