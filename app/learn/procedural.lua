-- Master: Procedural worlds. Seeds, caves that grow themselves (cellular automata), and hills made of waves.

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

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
  for i = 1, #a do
    if type(a[i]) ~= "table" or type(b[i]) ~= "table" or a[i].x ~= b[i].x or a[i].y ~= b[i].y then return false end
  end
  return true
end

return {
  {
    id = "seeds", title = "Seeds: the same world every time",
    blurb = "rnd() isn't really random: start it from the same seed and you get the same world back.",
    starter = starter("seeds", "a seed is a number that decides every 'random' choice after it."),
    steps = {
      {
        text = "Write `make_stars(seed)`: call `srand(seed)`, then make a list of 50 stars, each " ..
               "`{ x = flr(rnd(480)), y = flr(rnd(270)) }`, and return it. The same seed always gives the same sky.",
        check = function(c)
          local ok, a = c.call("make_stars", 7)
          if not ok then return false, a end
          if type(a) ~= "table" or #a ~= 50 then return false, "make_stars should give back a list of 50 stars." end
          local _, b = c.call("make_stars", 7)
          if not same(a, b) then return false, "make_stars(7) twice should give exactly the same stars (did you call srand(seed) first?)." end
          local _, d = c.call("make_stars", 8)
          return not same(a, d), "A different seed should give a different sky."
        end,
        add = "function make_stars(seed)\n  srand(seed)\n  local stars = {}\n  for i = 1, 50 do\n    add(stars, { x = flr(rnd(480)), y = flr(rnd(270)) })\n  end\n  return stars\nend",
      },
      {
        text = "Show it: in `_init`, `seed = 1` and `stars = make_stars(seed)`. In `_draw`, `cls(1)` then a `pset` " ..
               "for each star in colour 7. In `_update`, when O (Z) is pressed (`btnp(4)`), add 1 to seed and make " ..
               "the stars again: a new sky, and pressing back through the seeds gives the old ones.",
        check = function(c)
          local g, err = c.run(2)
          if not g then return false, err end
          if c.count(g, 7) < 30 then return false, "I can't see the stars (white pixels)." end
          local w = c.world(3, { [4] = true })
          return w and w.seed == 2, "Pressing O should move to the next seed (seed should be 2)."
        end,
        add = "function _init()\n  seed = 1\n  stars = make_stars(seed)\nend\n\nfunction _update()\n  if btnp(4) then\n    seed += 1\n    stars = make_stars(seed)\n  end\nend\n\nfunction _draw()\n  cls(1)\n  for s in all(stars) do pset(s.x, s.y, 7) end\n  print(\"seed \" .. seed, 8, 8, 6)\nend",
      },
    },
  },

  {
    id = "caves", title = "Caves that grow themselves",
    blurb = "Cellular automata: fill a grid with random rock, then smooth it a few times into natural caves.",
    starter = starter("caves", "random noise + a simple rule, repeated = caves that look made by nature."),
    steps = {
      {
        text = "Make the noise. Write `random_grid(w, h)`: a grid (`g[y][x]`, from 1) where each cell is `true` " ..
               "(rock) if `rnd(1) < 0.45`, else `false`. (From the Tables course: a new `{}` for every row!)",
        check = function(c)
          local ok, g = c.call("random_grid", 40, 30)
          if not ok then return false, g end
          if type(g) ~= "table" or #g ~= 30 or type(g[1]) ~= "table" or #g[1] ~= 40 then
            return false, "random_grid(40, 30) should have 30 rows of 40 cells."
          end
          local rock = 0
          for y = 1, 30 do for x = 1, 40 do if g[y][x] == true then rock = rock + 1 end end end
          return rock > 300 and rock < 800, ("About 45%% of cells should be rock (true); %d of 1200 are."):format(rock)
        end,
        add = "function random_grid(w, h)\n  local g = {}\n  for y = 1, h do\n    g[y] = {}\n    for x = 1, w do\n      g[y][x] = rnd(1) < 0.45\n    end\n  end\n  return g\nend",
      },
      {
        text = "The rule needs to count. Write `walls_near(g, x, y)`: how many of the 8 cells around x, y are rock. " ..
               "Cells off the edge count as rock (so caves close up at the edges). Loop `dy` and `dx` from -1 to 1 " ..
               "and skip `dx == 0 and dy == 0`.",
        check = function(c)
          local g = {}
          for y = 1, 3 do g[y] = { false, false, false } end
          g[1][1], g[2][1] = true, true
          local ok, n = c.call("walls_near", g, 2, 2)
          if not ok then return false, n end
          if n ~= 2 then return false, ("walls_near should count 2 rocks around the middle here, not %s."):format(tostring(n)) end
          local _, corner = c.call("walls_near", g, 1, 1)
          return corner == 6, ("At a corner, the 5 cells off the edge count as rock (plus 1 real one = 6), not %s."):format(tostring(corner))
        end,
        add = "function walls_near(g, x, y)\n  local n = 0\n  for dy = -1, 1 do\n    for dx = -1, 1 do\n      if not (dx == 0 and dy == 0) then\n        local row = g[y + dy]\n        if not row or row[x + dx] == nil or row[x + dx] then n += 1 end\n      end\n    end\n  end\n  return n\nend",
      },
      {
        text = "The rule: write `smooth(g)` that returns a **new** grid where a cell is rock if `walls_near` is 5 " ..
               "or more, open otherwise. (Read from the old grid, write to the new one, or the changes mix together.)",
        check = function(c)
          local g = {}
          for y = 1, 5 do g[y] = {} for x = 1, 5 do g[y][x] = false end end
          g[3][3] = true                                  -- a lonely rock in an open room: it should go
          local ok, s = c.call("smooth", g)
          if not ok then return false, s end
          if type(s) ~= "table" or s == g then return false, "smooth should give back a new grid." end
          if s[3][3] ~= false then return false, "A lonely rock (no rock around it) should crumble away." end
          if s[1][1] ~= true then return false, "A corner cell (5 neighbours off the edge) should become rock." end
          return g[3][3] == true, "Don't change the old grid."
        end,
        add = "function smooth(g)\n  local out = {}\n  for y = 1, #g do\n    out[y] = {}\n    for x = 1, #g[y] do\n      out[y][x] = walls_near(g, x, y) >= 5\n    end\n  end\n  return out\nend",
      },
      {
        text = "Grow a cave: in `_init`, `cave = random_grid(60, 34)`, then smooth it 4 times " ..
               "(`for i = 1, 4 do cave = smooth(cave) end`). In `_draw`, a `rectfill` 8 pixels big for every rock " ..
               "cell, in colour 4. Press Play a few times: a new cave each time!",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if type(g.env.cave) ~= "table" then return false, "I can't find cave after _init." end
          return c.count(g, 4) > 4000, "I can't see the cave's rock (colour 4)."
        end,
        add = "function _init()\n  cave = random_grid(60, 34)\n  for i = 1, 4 do cave = smooth(cave) end\nend\n\nfunction _draw()\n  cls(1)\n  for y = 1, #cave do\n    for x = 1, #cave[y] do\n      if cave[y][x] then rectfill((x - 1) * 8, (y - 1) * 8, x * 8 - 1, y * 8 - 1, 4) end\n    end\n  end\nend",
      },
    },
  },

  {
    id = "hills", title = "Hills made of waves",
    blurb = "Add a few sine waves of different sizes with random shifts: endless rolling hills.",
    starter = starter("hills", "big slow waves + small quick ones = hills that look natural."),
    steps = {
      {
        text = "In `_init`, pick random shifts so each world is different: `a, b = rnd(1), rnd(1)`. Then write " ..
               "`height(x)` that returns `150 + sin(x / 200 + a) * 40 + sin(x / 50 + b) * 10`: a big slow wave plus a " ..
               "small quick one.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.height) ~= "function" then return false, "I can't find a function called height." end
          local lo, hi = 999, -999
          for x = 0, 2000, 5 do
            local v = w.height(x)
            if type(v) ~= "number" then return false, "height(x) should give back a number." end
            lo, hi = math.min(lo, v), math.max(hi, v)
          end
          if hi - lo < 50 then return false, "The hills should rise and fall by more than 50 pixels." end
          return lo >= 99 and hi <= 201, "Heights should stay between 100 and 200 (150, plus or minus 50)."
        end,
        add = "function _init()\n  a, b = rnd(1), rnd(1)\nend\n\nfunction height(x)\n  return 150 + sin(x / 200 + a) * 40 + sin(x / 50 + b) * 10\nend",
      },
      {
        text = "Draw it: for every x across the screen, a line from `height(x)` down to the bottom in colour 3. " ..
               "Then scroll: keep `cam += 1` in `_update` and use `height(x + cam)`. The world never runs out!",
        check = function(c)
          local g, err = c.run(30)
          if not g then return false, err end
          if c.count(g, 3) < 480 * 60 then return false, "I can't see green hills (colour 3) filling the bottom of the screen." end
          return type(g.env.cam) == "number" and g.env.cam >= 20, "cam should grow in _update, so the hills scroll."
        end,
        add = "function _init()\n  a, b = rnd(1), rnd(1)\n  cam = 0\nend\n\nfunction _update()\n  cam += 1\nend\n\nfunction _draw()\n  cls(12)\n  for x = 0, 479 do\n    line(x, height(x + cam), x, 269, 3)\n  end\nend",
      },
    },
  },
}
