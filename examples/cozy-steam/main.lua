-- welcome to kotatsu!
-- press f5 (or the play button) to run your game, esc to stop.

function _init()
  t = 0
  steam = {}
end

function _update()
  t += 1
  -- a new puff of steam every few frames
  if t % 6 == 0 then
    add(steam, { x = 236 + rnd(8), y = 150, life = 60 })
  end
  for s in all(steam) do
    s.y -= 0.6
    s.x += sin(s.life / 40) * 0.3
    s.life -= 1
    if s.life <= 0 then del(steam, s) end
  end
end

function _draw()
  cls(17)
  -- the mug
  rectfill(220, 160, 260, 200, 15)
  rectfill(224, 164, 256, 168, 4)
  circ(266, 178, 8, 15)
  -- steam
  for s in all(steam) do
    circfill(s.x, s.y, s.life / 20, 6)
  end
  print("hello, kotatsu!", 203, 100 + sin(t / 120) * 3, 7)
  print("edit main.lua and press f5", 175, 230, 13)
end
