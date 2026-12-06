-- Crafter: Game maths. sin and cos for waves, wiggles and circles; angles for aiming; lerp for smoothness.
-- (Kotatsu's sin and cos work in turns like PICO-8: 1 is a whole circle, 0.25 a quarter. sin is upside down
-- to match the screen, where y goes down.)

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.01 end
local function starter(title, about)
  return ([[
-- lesson: %s
-- %s
-- write what each step asks for below, then press Check my work.

function _draw()
  cls(1)
  print("%s", 8, 8, 7)
end
]]):format(title, about, title)
end

return {
  {
    id = "waves", title = "Waves and wiggles",
    blurb = "sin and cos: bobbing, floating, wiggly lines and things going round in circles.",
    starter = starter("waves and wiggles", "sin goes smoothly up and down forever: perfect for anything that floats."),
    steps = {
      {
        text = "`sin(x)` goes smoothly between -1 and 1 as x grows (one whole wave every time x grows by 1). " ..
               "Write `bob(t)` that returns `sin(t / 60) * 4`: a wave every 60 frames, 4 pixels high. " ..
               "(In Kotatsu, as in PICO-8, sin is upside down to match the screen: sin(0.25) is -1.)",
        check = function(c)
          local ok, v = c.call("bob", 15)
          if not ok then return false, v end
          if not near(v, -4) then return false, "bob(15) should be -4 (a quarter of the way through the wave)." end
          local _, v2 = c.call("bob", 0)
          return near(v2, 0), "bob(0) should be 0."
        end,
        add = "function bob(t)\n  return sin(t / 60) * 4\nend",
      },
      {
        text = "Make a ball float. In `_init`: `t = 0`. In `_update`: `t += 1` and `ball_y = 100 + sin(t / 60) * 20`. " ..
               "In `_draw`: `circfill(240, ball_y, 8, 10)`. Play it!",
        check = function(c)
          local w1, err = c.world(15)
          if not w1 then return false, err end
          if type(w1.ball_y) ~= "number" then return false, "I can't find ball_y after a few frames." end
          local w2 = c.world(45)
          if not (near(w1.ball_y, 80) and near(w2.ball_y, 120)) then
            return false, ("ball_y should go up to 80 and down to 120 (it's %.1f, then %.1f)."):format(w1.ball_y, w2.ball_y)
          end
          return true
        end,
        add = "function _init()\n  t = 0\nend\n\nfunction _update()\n  t += 1\n  ball_y = 100 + sin(t / 60) * 20\nend\n\nfunction _draw()\n  cls(1)\n  circfill(240, ball_y, 8, 10)\nend",
      },
      {
        text = "A wiggly line: for every x across the screen, the wave is a little further along. Add to `_draw`:\n" ..
               "`for x = 0, 479 do pset(x, 200 + sin(x / 80 + t / 60) * 12, 12) end`\nThe `t / 60` makes it move.",
        check = function(c)
          local g, err = c.run(10)
          if not g then return false, err end
          return c.count(g, 12) > 400, "I can't see a blue (12) wiggly line across the screen."
        end,
        add = "function _draw()\n  cls(1)\n  circfill(240, ball_y, 8, 10)\n  for x = 0, 479 do\n    pset(x, 200 + sin(x / 80 + t / 60) * 12, 12)\n  end\nend",
      },
      {
        text = "Circles: `cos(a)` is how far **across** and `sin(a)` how far **up/down** for an angle a (in turns). " ..
               "Write `orbit(cx, cy, r, a)` that returns `cx + cos(a) * r, cy + sin(a) * r`. Moons, shields, " ..
               "spinning saws: all orbit.",
        check = function(c)
          local ok, x, y = c.call("orbit", 0, 0, 10, 0)
          if not ok then return false, x end
          if not (near(x, 10) and near(y, 0)) then return false, "orbit(0, 0, 10, 0) should be 10, 0 (straight right)." end
          local _, x2, y2 = c.call("orbit", 100, 100, 10, 0.25)
          return near(x2, 100) and near(y2, 90), "orbit(100, 100, 10, 0.25) should be 100, 90 (a quarter turn: straight up)."
        end,
        add = "function orbit(cx, cy, r, a)\n  return cx + cos(a) * r, cy + sin(a) * r\nend",
      },
      {
        text = "Use it! Draw a little moon going round the ball: in `_draw`, `local mx, my = orbit(240, ball_y, 30, t / 90)` " ..
               "and `circfill(mx, my, 4, 7)`.",
        check = function(c)
          local g, err = c.run(30)
          if not g then return false, err end
          if not c.has("orbit%s*%(") then return false, "Use your orbit function in _draw." end
          return c.count(g, 7) > 20, "I can't see the white moon."
        end,
        add = "function _draw()\n  cls(1)\n  circfill(240, ball_y, 8, 10)\n  for x = 0, 479 do\n    pset(x, 200 + sin(x / 80 + t / 60) * 12, 12)\n  end\n  local mx, my = orbit(240, ball_y, 30, t / 90)\n  circfill(mx, my, 4, 7)\nend",
      },
    },
  },

  {
    id = "angles", title = "Distances, angles and aiming",
    blurb = "How far, which way, walking towards things and firing bullets at a target.",
    starter = starter("distances and angles", "enemies that chase and turrets that aim all use this."),
    steps = {
      {
        text = "Distance between two points (Pythagoras): `sqrt(dx * dx + dy * dy)` where dx = x2 - x1 and " ..
               "dy = y2 - y1. Write `dist(x1, y1, x2, y2)`.",
        check = function(c)
          local ok, v = c.call("dist", 0, 0, 3, 4)
          if not ok then return false, v end
          if not near(v, 5) then return false, "dist(0, 0, 3, 4) should be 5." end
          local _, v2 = c.call("dist", 10, 10, 10, 10)
          return near(v2, 0), "The same point is 0 away."
        end,
        add = "function dist(x1, y1, x2, y2)\n  local dx, dy = x2 - x1, y2 - y1\n  return sqrt(dx * dx + dy * dy)\nend",
      },
      {
        text = "Which way? `atan2(dx, dy)` gives the angle (in turns) from one point to another. Write " ..
               "`angle_to(x1, y1, x2, y2)` returning `atan2(x2 - x1, y2 - y1)`. Right is 0, up is 0.25.",
        check = function(c)
          local ok, v = c.call("angle_to", 0, 0, 10, 0)
          if not ok then return false, v end
          if not near(v, 0) and not near(v, 1) then return false, "Straight right should be angle 0." end
          local _, v2 = c.call("angle_to", 0, 0, 0, -10)
          return near(v2, 0.25), "Straight up (y smaller) should be 0.25."
        end,
        add = "function angle_to(x1, y1, x2, y2)\n  return atan2(x2 - x1, y2 - y1)\nend",
      },
      {
        text = "Walking towards something: find the angle, then move `cos(a) * speed` across and `sin(a) * speed` " ..
               "down. Write `step_toward(t, x, y, speed)` that moves table t (with t.x, t.y) one step towards x, y.",
        check = function(c)
          local t = { x = 0, y = 0 }
          local ok, err = c.call("step_toward", t, 10, 0, 2)
          if not ok then return false, err end
          if not (near(t.x, 2) and near(t.y, 0)) then return false, ("After one step towards (10, 0) at speed 2, t should be at 2, 0 (it's at %.2f, %.2f)."):format(t.x, t.y) end
          local t2 = { x = 0, y = 0 }
          c.call("step_toward", t2, 0, 10, 3)
          return near(t2.y, 3) and near(t2.x, 0), "Towards (0, 10) at speed 3 should go straight down 3."
        end,
        add = "function step_toward(t, x, y, speed)\n  local a = angle_to(t.x, t.y, x, y)\n  t.x += cos(a) * speed\n  t.y += sin(a) * speed\nend",
      },
      {
        text = "Aiming: a bullet needs a speed across (dx) and down (dy). Write `aim(bx, by, tx, ty, speed)` " ..
               "that returns `cos(a) * speed, sin(a) * speed` for the angle from the bullet to the target. " ..
               "However far the target is, the bullet's speed is the same.",
        check = function(c)
          local ok, dx, dy = c.call("aim", 0, 0, 30, 40, 5)
          if not ok then return false, dx end
          if type(dx) ~= "number" or type(dy) ~= "number" then return false, "aim should give back two numbers: dx, dy." end
          if not near(math.sqrt(dx * dx + dy * dy), 5) then return false, "The bullet's speed (dist of dx, dy) should be exactly 5." end
          return near(dx, 3) and near(dy, 4), "Aiming at (30, 40) from (0, 0) at speed 5 should give 3, 4."
        end,
        add = "function aim(bx, by, tx, ty, speed)\n  local a = angle_to(bx, by, tx, ty)\n  return cos(a) * speed, sin(a) * speed\nend",
      },
    },
  },

  {
    id = "lerp", title = "Smooth: lerp and easing",
    blurb = "Sliding between values, cameras that glide, easing curves, and turning one range into another.",
    starter = starter("smooth: lerp and easing", "lerp is the secret behind smooth cameras and floaty menus."),
    steps = {
      {
        text = "**Lerp** (linear interpolation) finds the point a fraction k of the way from a to b: " ..
               "`a + (b - a) * k`. Write `lerp(a, b, k)`. (k = 0 gives a, k = 1 gives b, 0.5 the middle.)",
        check = function(c)
          local ok, v = c.call("lerp", 0, 10, 0.25)
          if not ok then return false, v end
          if not near(v, 2.5) then return false, "lerp(0, 10, 0.25) should be 2.5." end
          local _, v2 = c.call("lerp", 100, 200, 1)
          return near(v2, 200), "lerp(100, 200, 1) should be 200."
        end,
        add = "function lerp(a, b, k)\n  return a + (b - a) * k\nend",
      },
      {
        text = "The smooth-follow trick: every frame, move a little of the way to the target: " ..
               "`cam = lerp(cam, target, 0.1)`. Far away it moves fast, close up it slows down. Write " ..
               "`follow(cur, target)` that returns that.",
        check = function(c)
          local ok, v = c.call("follow", 0, 100)
          if not ok then return false, v end
          if not near(v, 10) then return false, "follow(0, 100) should be 10 (a tenth of the way)." end
          local _, v2 = c.call("follow", 90, 100)
          return near(v2, 91), "follow(90, 100) should be 91: smaller steps when close."
        end,
        add = "function follow(cur, target)\n  return lerp(cur, target, 0.1)\nend",
      },
      {
        text = "Easing changes how k grows so movement feels alive. `ease_out(k)` = `1 - (1 - k) * (1 - k)`: " ..
               "fast at first, gentle at the end. Write it.",
        check = function(c)
          local ok, v = c.call("ease_out", 0.5)
          if not ok then return false, v end
          if not near(v, 0.75) then return false, "ease_out(0.5) should be 0.75." end
          local _, a = c.call("ease_out", 0)
          local _, b = c.call("ease_out", 1)
          return near(a, 0) and near(b, 1), "ease_out(0) should be 0 and ease_out(1) should be 1."
        end,
        add = "function ease_out(k)\n  return 1 - (1 - k) * (1 - k)\nend",
      },
      {
        text = "Turning one range into another: a health of 0-10 into a bar 100-200 pixels long. Write " ..
               "`remap(v, a1, b1, a2, b2)`: how far v is through a1..b1 (`(v - a1) / (b1 - a1)`), then lerp a2..b2 by that.",
        check = function(c)
          local ok, v = c.call("remap", 5, 0, 10, 100, 200)
          if not ok then return false, v end
          if not near(v, 150) then return false, "remap(5, 0, 10, 100, 200) should be 150." end
          local _, v2 = c.call("remap", 0.25, 0, 1, 0, 480)
          return near(v2, 120), "remap(0.25, 0, 1, 0, 480) should be 120."
        end,
        add = "function remap(v, a1, b1, a2, b2)\n  return lerp(a2, b2, (v - a1) / (b1 - a1))\nend",
      },
      {
        text = "Put it together: a box that glides to wherever you click. In `_init`: `box = { x = 240, y = 135 }`. " ..
               "In `_update`: read `local mx, my, b = mouse()`; if `b == 1` set `goal_x, goal_y = mx, my`; then " ..
               "`box.x = follow(box.x, goal_x or 240)` (and the same for y). Draw it with `rectfill`.",
        check = function(c)
          local g, err = c.run(1, {}, nil)
          if not g then return false, err end
          if type(g.env.box) ~= "table" then return false, "I can't find box after _init." end
          g.env.goal_x, g.env.goal_y = 440, 35
          for _ = 1, 60 do g:tick() end
          if g.error then return false, "The game stopped: " .. tostring(g.error.message) end
          local b = g.env.box
          return b.x > 420 and b.y < 55, "With goal_x, goal_y set to 440, 35, the box should glide there in a second."
        end,
        add = "function _init()\n  box = { x = 240, y = 135 }\nend\n\nfunction _update()\n  local mx, my, b = mouse()\n  if b == 1 then goal_x, goal_y = mx, my end\n  box.x = follow(box.x, goal_x or 240)\n  box.y = follow(box.y, goal_y or 135)\nend\n\nfunction _draw()\n  cls(1)\n  rectfill(box.x - 8, box.y - 8, box.x + 8, box.y + 8, 14)\nend",
      },
    },
  },
}
