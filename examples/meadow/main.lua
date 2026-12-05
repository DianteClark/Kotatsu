-- meadow: animations, map layers, auto-tiled grass and objects
-- arrows to walk, z to jump. collect every coin!

function _init()
  local spawn = objects("player")[1]
  p = { x = spawn.x, y = spawn.y, dx = 0, dy = 0, face = 1, ground = false }
  coins = objects("coin")
  score = 0
  music(0)   -- the song from the music tab
end

-- is there a solid tile (flag 0) at this pixel?
function solid(x, y)
  return fget(mget(flr(x / 16), flr(y / 16)), 0)
end

function _update()
  p.dx = 0
  if btn(0) then p.dx = -2; p.face = -1 end
  if btn(1) then p.dx = 2; p.face = 1 end
  if p.ground and btnp(4) then p.dy = -6.5 end
  p.dy = min(p.dy + 0.35, 6)

  -- move sideways, stop at walls
  p.x += p.dx
  if solid(p.x + 2, p.y + 8) or solid(p.x + 13, p.y + 8) then p.x -= p.dx end

  -- fall or jump, then land on the ground
  p.y += p.dy
  p.ground = false
  if p.dy > 0 and (solid(p.x + 3, p.y + 16) or solid(p.x + 12, p.y + 16)) then
    p.y = flr((p.y + 16) / 16) * 16 - 16
    p.dy = 0
    p.ground = true
  end
  if p.dy < 0 and (solid(p.x + 3, p.y) or solid(p.x + 12, p.y)) then p.dy = 0 end

  for c in all(coins) do
    if abs(c.x - p.x) < 12 and abs(c.y - p.y) < 14 then
      del(coins, c)
      score += 1
    end
  end
end

function _draw()
  cls(12)
  map(0, 0, 0, 0, 30, 17, nil, "deco")
  map(0, 0, 0, 0, 30, 17, nil, "main")
  for c in all(coins) do spr(anim("coin"), c.x, c.y) end
  local frame = 1
  if p.dx != 0 then frame = anim("walk") end
  spr(frame, p.x, p.y, 1, 1, p.face < 0)
  print("coins: " .. score .. " / 11", 8, 8, 7)
  print("arrows to walk, z to jump", 8, 18, 1)
  if score == 11 then print("you got them all!", 198, 120, 10) end
end
