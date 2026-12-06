-- Master: Smart enemies. Grids and neighbours, breadth-first search pathfinding, and enemy brains
-- (state machines). The checks compare your answers with Kotatsu's own pathfinder on the same level.

local LEVEL = [[
level = {
  "..........",
  ".####.....",
  "....#.....",
  "....#.###.",
  "....#...#.",
  "....###.#.",
  "........#.",
  ".######.#.",
  "........#.",
  "..........",
}]]

-- Kotatsu's own answer, for checking yours: steps from start to target, or nil if you can't get there
local function ref_steps(level, sx, sy, tx, ty)
  local function free(x, y) return x >= 1 and y >= 1 and y <= #level and x <= #level[y] and level[y]:sub(x, x) ~= "#" end
  if not free(sx, sy) or not free(tx, ty) then return nil end
  local q, head, dist = { { sx, sy } }, 1, { [sx .. "," .. sy] = 0 }
  while q[head] do
    local x, y = q[head][1], q[head][2]
    head = head + 1
    if x == tx and y == ty then return dist[x .. "," .. y] end
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + d[1], y + d[2]
      local k = nx .. "," .. ny
      if free(nx, ny) and not dist[k] then
        dist[k] = dist[x .. "," .. y] + 1
        q[#q + 1] = { nx, ny }
      end
    end
  end
end

local function starter(title, about)
  return ([[
-- lesson: %s
-- %s
-- the level: # is a wall, . is open floor. level[y] is a row, and sub(level[y], x, x) is one cell.
%s

function _draw()
  cls(1)
  for y = 1, #level do
    for x = 1, #level[y] do
      if sub(level[y], x, x) == "#" then rectfill(x * 12, y * 12, x * 12 + 11, y * 12 + 11, 5) end
    end
  end
  print("%s", 140, 12, 7)
end
]]):format(title, about, LEVEL, title)
end

local SOLVED_GRID = [[
function free(x, y)
  if x < 1 or y < 1 or y > #level or x > #level[y] then return false end
  return sub(level[y], x, x) != "#"
end

function neighbours(x, y)
  local out = {}
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    local nx, ny = x + d[1], y + d[2]
    if free(nx, ny) then add(out, { x = nx, y = ny }) end
  end
  return out
end]]

return {
  {
    id = "grid_moves", title = "Grids and neighbours",
    blurb = "Is this cell a wall? Which cells can I step to? The two questions every pathfinder asks.",
    starter = starter("grids and neighbours", "before an enemy can find its way, it has to know where it can step."),
    steps = {
      {
        text = "Write `free(x, y)`: true if the cell is inside the level **and** isn't a wall. Outside the edges " ..
               "counts as not free: `if x < 1 or y < 1 or y > #level or x > #level[y] then return false end`, then " ..
               "`return sub(level[y], x, x) != \"#\"`.",
        check = function(c)
          local ok, v = c.call("free", 1, 1)
          if not ok then return false, v end
          if v ~= true then return false, "free(1, 1) should be true: the top-left corner is floor." end
          local _, wall = c.call("free", 2, 2)
          if wall ~= false then return false, "free(2, 2) should be false: that's a wall." end
          local _, out1 = c.call("free", 0, 5)
          local _, out2 = c.call("free", 5, 11)
          return out1 == false and out2 == false, "Cells outside the level (like 0, 5 or 5, 11) should be false, with no error."
        end,
        add = 'function free(x, y)\n  if x < 1 or y < 1 or y > #level or x > #level[y] then return false end\n  return sub(level[y], x, x) != "#"\nend',
      },
      {
        text = "Write `neighbours(x, y)`: a list of the free cells you can step to (right, left, down, up), each " ..
               "as `{ x = ..., y = ... }`. A neat trick is a list of directions:\n" ..
               "`for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do`\n" ..
               "`  local nx, ny = x + d[1], y + d[2]`\n`  if free(nx, ny) then add(out, { x = nx, y = ny }) end`\n`end`",
        check = function(c)
          local ok, v = c.call("neighbours", 1, 1)
          if not ok then return false, v end
          if type(v) ~= "table" then return false, "neighbours should give back a list." end
          if #v ~= 2 then return false, ("neighbours(1, 1) should find 2 cells (right and down), not %d."):format(#v) end
          local _, mid = c.call("neighbours", 6, 3)
          if type(mid) ~= "table" or #mid ~= 3 then return false, "neighbours(6, 3) should find 3 cells (the wall on its left doesn't count)." end
          for _, n in ipairs(mid) do
            if type(n) ~= "table" or not n.x or not n.y then return false, "Each neighbour should be a table like { x = 7, y = 3 }." end
          end
          return true
        end,
        add = 'function neighbours(x, y)\n  local out = {}\n  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do\n    local nx, ny = x + d[1], y + d[2]\n    if free(nx, ny) then add(out, { x = nx, y = ny }) end\n  end\n  return out\nend',
      },
      {
        text = "Show where you can go: in `_draw`, after the walls, circle every neighbour of cell 6, 3:\n" ..
               "`for n in all(neighbours(6, 3)) do circfill(n.x * 12 + 6, n.y * 12 + 6, 3, 11) end`",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          return c.count(g, 11) > 40, "I can't see the green dots on the neighbours of 6, 3."
        end,
        add = '\nlocal walls_draw = _draw\nfunction _draw()\n  walls_draw()\n  for n in all(neighbours(6, 3)) do\n    circfill(n.x * 12 + 6, n.y * 12 + 6, 3, 11)\n  end\nend',
      },
    },
  },

  {
    id = "pathfinding", title = "Pathfinding",
    blurb = "Breadth-first search: flood out from the start one step at a time, then walk the trail back.",
    starter = starter("pathfinding", "breadth-first search spreads out like water and always finds the shortest way.") ..
      "\n" .. SOLVED_GRID .. "\n",
    steps = {
      {
        text = "**Breadth-first search** (BFS) floods out from the start: first every cell 1 step away, then 2, and " ..
               "so on, so the first time it reaches the target is the shortest way. It uses a **queue** (from the " ..
               "Tables course) and remembers each cell's distance by a name like `\"3,4\"`. Write `steps(sx, sy, tx, ty)`:\n" ..
               "`local queue = { { x = sx, y = sy } }`\n`local dist = { [sx .. \",\" .. sy] = 0 }`\n" ..
               "`while #queue > 0 do`\n`  local cur = deli(queue, 1)`\n`  local d = dist[cur.x .. \",\" .. cur.y]`\n" ..
               "`  if cur.x == tx and cur.y == ty then return d end`\n`  for n in all(neighbours(cur.x, cur.y)) do`\n" ..
               "`    local key = n.x .. \",\" .. n.y`\n`    if not dist[key] then dist[key] = d + 1; add(queue, n) end`\n" ..
               "`  end`\n`end`\nIf the queue runs out, there's no way there, and it gives back nil.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.steps) ~= "function" then return false, "I can't find a function called steps yet." end
          for _, t in ipairs({ { 1, 1, 10, 10 }, { 1, 1, 6, 5 }, { 3, 3, 10, 1 }, { 9, 10, 1, 9 } }) do
            local ok, v = pcall(w.steps, t[1], t[2], t[3], t[4])
            if not ok then return false, "steps made an error: " .. tostring(v) end
            local want = ref_steps(w.level, t[1], t[2], t[3], t[4])
            if v ~= want then
              return false, ("steps(%d, %d, %d, %d) gave %s, but the shortest way is %s steps."):format(t[1], t[2], t[3], t[4], tostring(v), tostring(want))
            end
          end
          local _, none = pcall(w.steps, 1, 1, 2, 2)
          return none == nil, "steps to a wall (like 2, 2) should give back nil."
        end,
        add = 'function steps(sx, sy, tx, ty)\n  local queue = { { x = sx, y = sy } }\n  local dist = { [sx .. "," .. sy] = 0 }\n  while #queue > 0 do\n    local cur = deli(queue, 1)\n    local d = dist[cur.x .. "," .. cur.y]\n    if cur.x == tx and cur.y == ty then return d end\n    for n in all(neighbours(cur.x, cur.y)) do\n      local key = n.x .. "," .. n.y\n      if not dist[key] then\n        dist[key] = d + 1\n        add(queue, n)\n      end\n    end\n  end\nend',
      },
      {
        text = "A distance isn't enough: the enemy needs the **way**. Instead of a distance, remember where each " ..
               "cell was reached `from`. When you reach the target, walk back along `from` to the start, adding " ..
               "each cell to the front of a list (`add(path, cur, 1)`). Write `path(sx, sy, tx, ty)` that returns " ..
               "the list of cells to walk, **not** counting the start, ending on the target.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.path) ~= "function" then return false, "I can't find a function called path yet." end
          local ok, p = pcall(w.path, 1, 1, 10, 10)
          if not ok then return false, "path made an error: " .. tostring(p) end
          if type(p) ~= "table" then return false, "path should give back a list of cells." end
          local want = ref_steps(w.level, 1, 1, 10, 10)
          if #p ~= want then return false, ("The path from 1, 1 to 10, 10 should be %d cells long (it's %d)."):format(want, #p) end
          local px, py = 1, 1
          for i, cell in ipairs(p) do
            if type(cell) ~= "table" or not cell.x then return false, "Each cell in the path should be like { x = 2, y = 1 }." end
            if math.abs(cell.x - px) + math.abs(cell.y - py) ~= 1 then return false, ("Cell %d isn't next to the one before it."):format(i) end
            if w.level[cell.y]:sub(cell.x, cell.x) == "#" then return false, ("Cell %d is inside a wall!"):format(i) end
            px, py = cell.x, cell.y
          end
          return px == 10 and py == 10, "The path should end on the target."
        end,
        add = 'function path(sx, sy, tx, ty)\n  local queue = { { x = sx, y = sy } }\n  local from = { [sx .. "," .. sy] = "start" }\n  while #queue > 0 do\n    local cur = deli(queue, 1)\n    if cur.x == tx and cur.y == ty then\n      local out = {}\n      while cur.x != sx or cur.y != sy do\n        add(out, cur, 1)\n        cur = from[cur.x .. "," .. cur.y]\n      end\n      return out\n    end\n    for n in all(neighbours(cur.x, cur.y)) do\n      local key = n.x .. "," .. n.y\n      if not from[key] then\n        from[key] = cur\n        add(queue, n)\n      end\n    end\n  end\nend',
      },
      {
        text = "The chase! In `_init`: `enemy = { x = 1, y = 1 }` and `goal = { x = 10, y = 10 }`. In `_update`, " ..
               "every 8 frames (`if t() * 60 % 8 < 1` or keep your own counter) take the first cell of " ..
               "`path(enemy.x, enemy.y, goal.x, goal.y)` and move there. Draw the enemy as a red circle. " ..
               "Recomputing the path each step means it follows a goal that moves.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.enemy) ~= "table" then return false, "I can't find enemy after _init." end
          local far = c.world(600)
          if not far then return false, "The game stopped while the enemy was chasing." end
          return far.enemy.x == 10 and far.enemy.y == 10,
            ("After 10 seconds the enemy should reach 10, 10 (it's at %s, %s)."):format(tostring(far.enemy.x), tostring(far.enemy.y))
        end,
        add = 'function _init()\n  enemy = { x = 1, y = 1 }\n  goal = { x = 10, y = 10 }\n  timer = 0\nend\n\nfunction _update()\n  timer += 1\n  if timer % 8 == 0 then\n    local p = path(enemy.x, enemy.y, goal.x, goal.y)\n    if p and p[1] then\n      enemy.x, enemy.y = p[1].x, p[1].y\n    end\n  end\nend\n\nlocal walls_draw = _draw\nfunction _draw()\n  walls_draw()\n  circfill(enemy.x * 12 + 6, enemy.y * 12 + 6, 5, 8)\nend',
      },
    },
  },

  {
    id = "brains", title = "Enemy brains: state machines",
    blurb = "Patrol, chase, give up: an enemy that changes what it's doing, written so it stays tidy.",
    starter = [[
-- lesson: enemy brains
-- a state machine: the enemy is always in one "state" (patrol, chase...) and each state has its own rules.
-- write what each step asks for below, then press Check my work.

function _draw()
  cls(1)
  print("enemy brains", 8, 8, 7)
end
]],
    steps = {
      {
        text = "Give the enemy a **state**. In `_init`: `enemy = { x = 100, y = 135, state = \"patrol\", dir = 1 }`. " ..
               "The state is just a string saying what it's doing right now.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          return type(w.enemy) == "table" and w.enemy.state == "patrol", "enemy.state should start as \"patrol\"."
        end,
        add = 'function _init()\n  enemy = { x = 100, y = 135, state = "patrol", dir = 1 }\nend',
      },
      {
        text = "Write `think(e, px, py)`: it decides the state from where the player is. If the player is closer than " ..
               "40 pixels, `e.state = \"chase\"`. If it's chasing and the player gets further than 80 away, it gives " ..
               "up: `e.state = \"patrol\"`. (The gap between 40 and 80 stops it flickering between the two.)",
        check = function(c)
          local ok, err = c.call("think", { x = 0, y = 0, state = "patrol" }, 10, 0)
          if not ok then return false, err end
          local w = c.world(1)
          local e = { x = 0, y = 0, state = "patrol" }
          w.think(e, 60, 0)
          if e.state ~= "patrol" then return false, "60 away while patrolling: it shouldn't notice yet." end
          w.think(e, 30, 0)
          if e.state ~= "chase" then return false, "30 away: it should start chasing." end
          w.think(e, 60, 0)
          if e.state ~= "chase" then return false, "60 away while chasing: it should keep chasing (it only gives up past 80)." end
          w.think(e, 100, 0)
          return e.state == "patrol", "100 away: it should give up and patrol again."
        end,
        add = 'function think(e, px, py)\n  local d = sqrt((px - e.x) ^ 2 + (py - e.y) ^ 2)\n  if d < 40 then\n    e.state = "chase"\n  elseif e.state == "chase" and d > 80 then\n    e.state = "patrol"\n  end\nend',
      },
      {
        text = "Each state gets its own rules. Write `act(e, px, py)`:\n" ..
               "`if e.state == \"patrol\" then` walk `e.x += e.dir`, and turn round (`e.dir = -e.dir`) past 60 or 140.\n" ..
               "`elseif e.state == \"chase\" then` step 1.5 towards px (`e.x += sgn(px - e.x) * 1.5`).",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.act) ~= "function" then return false, "I can't find a function called act yet." end
          local e = { x = 100, y = 0, state = "patrol", dir = 1 }
          for _ = 1, 100 do w.act(e, 400, 0) end
          if e.x > 142 or e.x < 58 then return false, "Patrolling, it should stay between 60 and 140." end
          local before = e.x
          w.act(e, 400, 0)
          if e.x == before then return false, "Patrolling, it should keep walking." end
          local ch = { x = 100, y = 0, state = "chase", dir = 1 }
          w.act(ch, 50, 0)
          return math.abs(ch.x - 98.5) < 0.01, "Chasing a player to the left, it should step 1.5 left."
        end,
        add = 'function act(e, px, py)\n  if e.state == "patrol" then\n    e.x += e.dir\n    if e.x > 140 or e.x < 60 then e.dir = -e.dir end\n  elseif e.state == "chase" then\n    e.x += sgn(px - e.x) * 1.5\n  end\nend',
      },
      {
        text = "Wire it up with a player you move: in `_init` add `player = { x = 300, y = 135 }`. In `_update`, move " ..
               "the player with the arrows (`btn(0)` is left, `btn(1)` right), then `think(enemy, player.x, player.y)` and `act(enemy, player.x, player.y)`. " ..
               "Draw both, and colour the enemy by state: red (8) when chasing, green (11) on patrol. Walk close and " ..
               "watch it notice you!",
        check = function(c)
          local w, err = c.world(5)
          if not w then return false, err end
          if type(w.player) ~= "table" then return false, "I can't find player." end
          if w.enemy.state ~= "patrol" then return false, "Far away, the enemy should be patrolling." end
          local g = c.run(90, { [0] = true })
          if not g then return false, "The game stopped while the player walked." end
          if g.env.enemy.state ~= "chase" then return false, "Walking left towards the enemy (holding left), it should start chasing." end
          return c.count(g, 8) > 20, "I can't see a red enemy while it chases."
        end,
        add = 'function _init()\n  enemy = { x = 100, y = 135, state = "patrol", dir = 1 }\n  player = { x = 300, y = 135 }\nend\n\nfunction _update()\n  if btn(0) then player.x -= 2 end\n  if btn(1) then player.x += 2 end\n  think(enemy, player.x, player.y)\n  act(enemy, player.x, player.y)\nend\n\nfunction _draw()\n  cls(1)\n  circfill(player.x, player.y, 5, 12)\n  circfill(enemy.x, enemy.y, 6, enemy.state == "chase" and 8 or 11)\nend',
      },
    },
  },
}
