-- pixel pal: walk with left/right
function _init()
  x = 100
end

function _update()
  if btn(0) then x -= 2 end
  if btn(1) then x += 2 end
end

function _draw()
  cls(12)
  map(0, 0, 0, 0)
  spr(1, x, 208)
  print("hello! this is the new font :)", 165, 30, 7)
  print("arrows to walk", 205, 44, 1)
end
