-- Little icons, drawn with lines and shapes (no image files), so they stay sharp at every UI size.
-- icons.draw(name, x, y, size) draws in the current colour. ui.icon_button uses them.

local icons = {}
local g = love.graphics

local function lw(s) g.setLineWidth(math.max(1, s / 12)) end

local D = {}

D.play = function(x, y, s) g.polygon("fill", x + s * 0.28, y + s * 0.2, x + s * 0.28, y + s * 0.8, x + s * 0.8, y + s * 0.5) end
D.stop = function(x, y, s) g.rectangle("fill", x + s * 0.25, y + s * 0.25, s * 0.5, s * 0.5, s * 0.06) end
D.pause = function(x, y, s)
  g.rectangle("fill", x + s * 0.27, y + s * 0.22, s * 0.16, s * 0.56)
  g.rectangle("fill", x + s * 0.57, y + s * 0.22, s * 0.16, s * 0.56)
end
D.step = function(x, y, s)
  g.polygon("fill", x + s * 0.22, y + s * 0.22, x + s * 0.22, y + s * 0.78, x + s * 0.62, y + s * 0.5)
  g.rectangle("fill", x + s * 0.66, y + s * 0.22, s * 0.12, s * 0.56)
end
D.record = function(x, y, s) g.circle("fill", x + s / 2, y + s / 2, s * 0.26) end
D.camera = function(x, y, s)
  lw(s)
  g.rectangle("line", x + s * 0.14, y + s * 0.3, s * 0.72, s * 0.48, s * 0.08)
  g.rectangle("fill", x + s * 0.36, y + s * 0.2, s * 0.28, s * 0.12)
  g.circle("line", x + s / 2, y + s * 0.54, s * 0.14)
end
D.onion = function(x, y, s)
  lw(s)
  g.circle("line", x + s * 0.4, y + s * 0.5, s * 0.24)
  local r, gg, b = g.getColor()
  g.setColor(r, gg, b, 0.5)
  g.circle("line", x + s * 0.6, y + s * 0.5, s * 0.24)
end
D.eye = function(x, y, s)
  lw(s)
  g.ellipse("line", x + s / 2, y + s / 2, s * 0.36, s * 0.2)
  g.circle("fill", x + s / 2, y + s / 2, s * 0.1)
end
D.plus = function(x, y, s)
  g.rectangle("fill", x + s * 0.45, y + s * 0.2, s * 0.1, s * 0.6)
  g.rectangle("fill", x + s * 0.2, y + s * 0.45, s * 0.6, s * 0.1)
end
D.minus = function(x, y, s) g.rectangle("fill", x + s * 0.2, y + s * 0.45, s * 0.6, s * 0.1) end
D.close = function(x, y, s)
  lw(s * 1.3)
  g.line(x + s * 0.28, y + s * 0.28, x + s * 0.72, y + s * 0.72)
  g.line(x + s * 0.72, y + s * 0.28, x + s * 0.28, y + s * 0.72)
end
D.trash = function(x, y, s)
  lw(s)
  g.rectangle("line", x + s * 0.3, y + s * 0.32, s * 0.4, s * 0.46, s * 0.04)
  g.line(x + s * 0.22, y + s * 0.26, x + s * 0.78, y + s * 0.26)
  g.line(x + s * 0.42, y + s * 0.2, x + s * 0.58, y + s * 0.2)
  g.line(x + s * 0.44, y + s * 0.42, x + s * 0.44, y + s * 0.68)
  g.line(x + s * 0.56, y + s * 0.42, x + s * 0.56, y + s * 0.68)
end
D.copy = function(x, y, s)
  lw(s)
  g.rectangle("line", x + s * 0.2, y + s * 0.2, s * 0.42, s * 0.42, s * 0.05)
  g.rectangle("line", x + s * 0.38, y + s * 0.38, s * 0.42, s * 0.42, s * 0.05)
end
D.up = function(x, y, s) g.polygon("fill", x + s * 0.5, y + s * 0.28, x + s * 0.78, y + s * 0.66, x + s * 0.22, y + s * 0.66) end
D.down = function(x, y, s) g.polygon("fill", x + s * 0.22, y + s * 0.34, x + s * 0.78, y + s * 0.34, x + s * 0.5, y + s * 0.72) end
D.left = function(x, y, s) g.polygon("fill", x + s * 0.66, y + s * 0.22, x + s * 0.66, y + s * 0.78, x + s * 0.28, y + s * 0.5) end
D.right = function(x, y, s) g.polygon("fill", x + s * 0.34, y + s * 0.22, x + s * 0.34, y + s * 0.78, x + s * 0.72, y + s * 0.5) end
D.more = function(x, y, s)
  for i = 0, 2 do g.circle("fill", x + s * (0.28 + i * 0.22), y + s / 2, s * 0.06) end
end
D.flip_h = function(x, y, s)
  g.polygon("fill", x + s * 0.44, y + s * 0.25, x + s * 0.44, y + s * 0.75, x + s * 0.16, y + s * 0.75)
  lw(s)
  g.polygon("line", x + s * 0.56, y + s * 0.25, x + s * 0.56, y + s * 0.75, x + s * 0.84, y + s * 0.75)
end
D.flip_v = function(x, y, s)
  g.polygon("fill", x + s * 0.25, y + s * 0.44, x + s * 0.75, y + s * 0.44, x + s * 0.75, y + s * 0.16)
  lw(s)
  g.polygon("line", x + s * 0.25, y + s * 0.56, x + s * 0.75, y + s * 0.56, x + s * 0.75, y + s * 0.84)
end
D.rotate = function(x, y, s)
  lw(s * 1.2)
  g.arc("line", "open", x + s / 2, y + s / 2, s * 0.26, -math.pi * 0.9, math.pi * 0.6)
  g.polygon("fill", x + s * 0.18, y + s * 0.3, x + s * 0.36, y + s * 0.42, x + s * 0.16, y + s * 0.5)
end
D.layers = function(x, y, s)
  lw(s)
  g.polygon("line", x + s * 0.5, y + s * 0.2, x + s * 0.82, y + s * 0.38, x + s * 0.5, y + s * 0.56, x + s * 0.18, y + s * 0.38)
  g.line(x + s * 0.18, y + s * 0.56, x + s * 0.5, y + s * 0.74, x + s * 0.82, y + s * 0.56)
end
D.grid = function(x, y, s)
  lw(s)
  g.rectangle("line", x + s * 0.2, y + s * 0.2, s * 0.6, s * 0.6)
  g.line(x + s * 0.4, y + s * 0.2, x + s * 0.4, y + s * 0.8)
  g.line(x + s * 0.6, y + s * 0.2, x + s * 0.6, y + s * 0.8)
  g.line(x + s * 0.2, y + s * 0.4, x + s * 0.8, y + s * 0.4)
  g.line(x + s * 0.2, y + s * 0.6, x + s * 0.8, y + s * 0.6)
end
D.search = function(x, y, s)
  lw(s * 1.2)
  g.circle("line", x + s * 0.44, y + s * 0.44, s * 0.2)
  g.line(x + s * 0.59, y + s * 0.59, x + s * 0.8, y + s * 0.8)
end
D.book = function(x, y, s)
  lw(s)
  g.polygon("line", x + s * 0.5, y + s * 0.3, x + s * 0.18, y + s * 0.24, x + s * 0.18, y + s * 0.76, x + s * 0.5, y + s * 0.8)
  g.polygon("line", x + s * 0.5, y + s * 0.3, x + s * 0.82, y + s * 0.24, x + s * 0.82, y + s * 0.76, x + s * 0.5, y + s * 0.8)
end
D.film = function(x, y, s)
  lw(s)
  g.rectangle("line", x + s * 0.18, y + s * 0.24, s * 0.64, s * 0.52, s * 0.05)
  for i = 0, 2 do
    g.rectangle("fill", x + s * (0.26 + i * 0.18), y + s * 0.28, s * 0.08, s * 0.06)
    g.rectangle("fill", x + s * (0.26 + i * 0.18), y + s * 0.66, s * 0.08, s * 0.06)
  end
end
D.folder = function(x, y, s)
  lw(s)
  g.polygon("line", x + s * 0.16, y + s * 0.3, x + s * 0.4, y + s * 0.3, x + s * 0.46, y + s * 0.38, x + s * 0.84, y + s * 0.38,
            x + s * 0.84, y + s * 0.76, x + s * 0.16, y + s * 0.76)
end
D.gear = function(x, y, s)
  lw(s)
  local cx, cy = x + s / 2, y + s / 2
  for i = 0, 7 do
    local a = i * math.pi / 4
    g.line(cx + math.cos(a) * s * 0.22, cy + math.sin(a) * s * 0.22, cx + math.cos(a) * s * 0.34, cy + math.sin(a) * s * 0.34)
  end
  g.circle("line", cx, cy, s * 0.2)
  g.circle("fill", cx, cy, s * 0.07)
end

D.sprite = function(x, y, s)       -- a little pixel heart
  local px = s * 0.1
  local rows = { "0110110", "1111111", "1111111", "0111110", "0011100", "0001000" }
  for r, row in ipairs(rows) do
    for c = 1, #row do
      if row:sub(c, c) == "1" then g.rectangle("fill", x + s * 0.15 + (c - 1) * px, y + s * 0.2 + (r - 1) * px, px, px) end
    end
  end
end
D.wave = function(x, y, s)         -- a sound wave
  lw(s)
  local pts = {}
  for i = 0, 16 do
    local t = i / 16
    pts[#pts + 1] = x + s * (0.14 + t * 0.72)
    pts[#pts + 1] = y + s * 0.5 - math.sin(t * math.pi * 3) * s * 0.22 * (1 - math.abs(t - 0.5))
  end
  g.line(pts)
end
D.note = function(x, y, s)         -- a music note
  lw(s)
  g.ellipse("fill", x + s * 0.36, y + s * 0.7, s * 0.13, s * 0.1)
  g.line(x + s * 0.48, y + s * 0.7, x + s * 0.48, y + s * 0.2, x + s * 0.74, y + s * 0.3)
end
D.package = function(x, y, s)      -- a box
  lw(s)
  g.polygon("line", x + s * 0.5, y + s * 0.18, x + s * 0.82, y + s * 0.32, x + s * 0.82, y + s * 0.7, x + s * 0.5, y + s * 0.84,
            x + s * 0.18, y + s * 0.7, x + s * 0.18, y + s * 0.32)
  g.line(x + s * 0.18, y + s * 0.32, x + s * 0.5, y + s * 0.46, x + s * 0.82, y + s * 0.32)
  g.line(x + s * 0.5, y + s * 0.46, x + s * 0.5, y + s * 0.84)
end
D.text = function(x, y, s)         -- lines of writing
  lw(s)
  g.line(x + s * 0.2, y + s * 0.3, x + s * 0.8, y + s * 0.3)
  g.line(x + s * 0.2, y + s * 0.5, x + s * 0.7, y + s * 0.5)
  g.line(x + s * 0.2, y + s * 0.7, x + s * 0.6, y + s * 0.7)
end
D.gauge = function(x, y, s)        -- a speedometer
  lw(s)
  g.arc("line", "open", x + s / 2, y + s * 0.62, s * 0.32, math.pi, math.pi * 2)
  g.line(x + s / 2, y + s * 0.62, x + s * 0.68, y + s * 0.4)
  g.circle("fill", x + s / 2, y + s * 0.62, s * 0.06)
end
D.library = function(x, y, s)      -- books on a shelf
  lw(s)
  g.rectangle("line", x + s * 0.18, y + s * 0.22, s * 0.14, s * 0.56)
  g.rectangle("line", x + s * 0.36, y + s * 0.22, s * 0.14, s * 0.56)
  g.polygon("line", x + s * 0.56, y + s * 0.26, x + s * 0.68, y + s * 0.22, x + s * 0.84, y + s * 0.74, x + s * 0.72, y + s * 0.78)
end

icons.NAMES = {}
for k in pairs(D) do icons.NAMES[#icons.NAMES + 1] = k end
table.sort(icons.NAMES)

function icons.has(name) return D[name] ~= nil end

function icons.draw(name, x, y, size)
  local f = D[name]
  if not f then return false end
  local r, gg, b, a = g.getColor()
  local lwid = g.getLineWidth()
  g.setLineStyle("smooth")
  f(x, y, size)
  g.setLineWidth(lwid)
  g.setColor(r, gg, b, a)
  return true
end

return icons
