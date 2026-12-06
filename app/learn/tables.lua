-- Crafter: Tables, all of them. Tables are Lua's one big container: lists, dictionaries, objects, grids,
-- stacks, queues and sets are all tables used in different ways. Four lessons, every way.

local function starter(title, about)
  return ([[
-- lesson: %s
-- %s
-- write what each step asks for below, then press Check my work.

function _draw()
  cls(1)
  print("%s", 8, 8, 7)
  print("the checks look inside your tables", 8, 30, 13)
end
]]):format(title, about, title)
end

-- (same list? a and b both numbers or strings, same order)
local function same(a, b)
  if type(a) ~= "table" or #a ~= #b then return false end
  for i = 1, #b do if a[i] ~= b[i] then return false end end
  return true
end
local function show(t)
  if type(t) ~= "table" then return tostring(t) end
  local out = {}
  for i = 1, #t do out[i] = tostring(t[i]) end
  return "{ " .. table.concat(out, ", ") .. " }"
end

return {
  {
    id = "tables_lists", title = "Lists",
    blurb = "Tables as lists: making them, adding, counting, looping and removing.",
    starter = starter("lists", "a list keeps things in order: 1st, 2nd, 3rd... like a shopping list."),
    steps = {
      {
        text = "Make a list in `_init`: `fruit = { \"apple\", \"pear\", \"plum\" }`. The things in it are numbered " ..
               "from **1**: `fruit[2]` is \"pear\", and `#fruit` (how many) is 3.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.fruit) ~= "table" then return false, "I can't find a list called fruit after _init." end
          return w.fruit[1] == "apple" and w.fruit[2] == "pear" and w.fruit[3] == "plum", "fruit should be apple, pear, plum (in that order)."
        end,
        add = 'function _init()\n  fruit = { "apple", "pear", "plum" }\nend',
      },
      {
        text = "Add to the end with `add(fruit, \"fig\")` (or Lua's own `table.insert(fruit, \"fig\")`). " ..
               "Put that line in `_init` after the list is made.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          return type(w.fruit) == "table" and #w.fruit == 4 and w.fruit[4] == "fig",
            "fruit should now have 4 things, with \"fig\" last. It has: " .. show(w.fruit)
        end,
        add = 'function _init()\n  fruit = { "apple", "pear", "plum" }\n  add(fruit, "fig")\nend',
      },
      {
        text = "Looping through a list by number: `for i = 1, #list do ... list[i] ... end`. Write `total(list)` " ..
               "that adds up a list of numbers.",
        check = function(c)
          local ok, v = c.call("total", { 1, 2, 3 })
          if not ok then return false, v end
          if v ~= 6 then return false, "total({1, 2, 3}) should be 6." end
          local _, v2 = c.call("total", {})
          return v2 == 0, "total({}) (an empty list) should be 0."
        end,
        add = "function total(list)\n  local sum = 0\n  for i = 1, #list do\n    sum += list[i]\n  end\n  return sum\nend",
      },
      {
        text = "`ipairs` loops through a list giving you both the number and the thing: " ..
               "`for i, v in ipairs(list) do`. Write `biggest(list)` that returns the largest number. " ..
               "Start with `local best = list[1]`, then keep any v that's bigger.",
        check = function(c)
          local ok, v = c.call("biggest", { 4, 9, 2 })
          if not ok then return false, v end
          if v ~= 9 then return false, "biggest({4, 9, 2}) should be 9." end
          local _, v2 = c.call("biggest", { -5, -2, -8 })
          return v2 == -2, "biggest({-5, -2, -8}) should be -2 (start from list[1], not 0!)."
        end,
        add = "function biggest(list)\n  local best = list[1]\n  for i, v in ipairs(list) do\n    if v > best then best = v end\n  end\n  return best\nend",
      },
      {
        text = "Removing things while you loop is tricky: when one goes, the rest shuffle down and you skip one! " ..
               "The fix is to loop **backwards**. Write `remove_all(list, value)`:\n" ..
               "`for i = #list, 1, -1 do`\n`  if list[i] == value then deli(list, i) end`\n`end`\n`return list`",
        check = function(c)
          local ok, v = c.call("remove_all", { 1, 1, 2, 1, 3 }, 1)
          if not ok then return false, v end
          return same(v, { 2, 3 }), "remove_all({1, 1, 2, 1, 3}, 1) should leave { 2, 3 }, not " .. show(v)
        end,
        add = "function remove_all(list, value)\n  for i = #list, 1, -1 do\n    if list[i] == value then deli(list, i) end\n  end\n  return list\nend",
      },
      {
        text = "Show the list! Replace `_draw` so it prints each fruit on its own line:\n`cls(1)`\n" ..
               "`for i, f in ipairs(fruit) do`\n`  print(i .. \". \" .. f, 8, 8 + i * 12, 7)`\n`end`",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if not c.has("ipairs%s*%(%s*fruit") and not c.has("#fruit") then return false, "Loop through fruit to print each one." end
          return c.count(g, 7) > 200, "I can't see four lines of white writing."
        end,
        add = 'function _draw()\n  cls(1)\n  for i, f in ipairs(fruit) do\n    print(i .. ". " .. f, 8, 8 + i * 12, 7)\n  end\nend',
      },
    },
  },

  {
    id = "tables_dicts", title = "Dictionaries and objects",
    blurb = "Tables with names instead of numbers: a hero's stats, an inventory, a list of enemies.",
    starter = starter("dictionaries and objects", "a table can hold things by name: hero.hp, hero.speed..."),
    steps = {
      {
        text = "A table can use **names** (keys) instead of numbers. In `_init`:\n" ..
               "`hero = { name = \"pip\", hp = 3, speed = 2 }`\nThen `hero.hp` is 3 (same as `hero[\"hp\"]`).",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.hero) ~= "table" then return false, "I can't find hero after _init." end
          return w.hero.name == "pip" and w.hero.hp == 3 and w.hero.speed == 2, "hero should have name \"pip\", hp 3 and speed 2."
        end,
        add = 'function _init()\n  hero = { name = "pip", hp = 3, speed = 2 }\nend',
      },
      {
        text = "Write `describe(t)` that returns something like \"pip has 3 hp\": `t.name .. \" has \" .. t.hp .. \" hp\"`.",
        check = function(c)
          local ok, v = c.call("describe", { name = "bo", hp = 7 })
          if not ok then return false, v end
          return v == "bo has 7 hp", ("describe gave %q but should give \"bo has 7 hp\"."):format(tostring(v))
        end,
        add = 'function describe(t)\n  return t.name .. " has " .. t.hp .. " hp"\nend',
      },
      {
        text = "`pairs` visits every name and value, in no particular order: `for k, v in pairs(t) do`. " ..
               "(`#` only counts the numbered part, so it can't count names!) Write `count_keys(t)`.",
        check = function(c)
          local ok, v = c.call("count_keys", { a = 1, b = 2, c = 3 })
          if not ok then return false, v end
          if v ~= 3 then return false, "count_keys({a = 1, b = 2, c = 3}) should be 3." end
          local _, v2 = c.call("count_keys", {})
          return v2 == 0, "An empty table has 0 keys."
        end,
        add = "function count_keys(t)\n  local n = 0\n  for k, v in pairs(t) do\n    n += 1\n  end\n  return n\nend",
      },
      {
        text = "An inventory: names are the items, values are how many. Write `pick_up(bag, item)`. The first " ..
               "time, `bag[item]` is nil, so: `bag[item] = (bag[item] or 0) + 1`. Notice `bag[item]`: square " ..
               "brackets when the name is in a variable.",
        check = function(c)
          local bag = {}
          local ok, err = c.call("pick_up", bag, "gem")
          if not ok then return false, err end
          c.call("pick_up", bag, "gem")
          c.call("pick_up", bag, "key")
          if bag.gem ~= 2 then return false, "After picking up two gems, bag.gem should be 2 (it's " .. tostring(bag.gem) .. ")." end
          return bag.key == 1, "bag.key should be 1."
        end,
        add = "function pick_up(bag, item)\n  bag[item] = (bag[item] or 0) + 1\nend",
      },
      {
        text = "Lists of objects are how games keep enemies, coins and bullets. Write `strongest(list)` that " ..
               "returns the **table** with the most hp from a list like `{ { name = \"slime\", hp = 2 }, ... }`.",
        check = function(c)
          local a, b, d = { name = "slime", hp = 2 }, { name = "ogre", hp = 9 }, { name = "bat", hp = 1 }
          local ok, v = c.call("strongest", { a, b, d })
          if not ok then return false, v end
          if v ~= b then return false, "It should give back the ogre's table itself (hp 9)." end
          return true
        end,
        add = "function strongest(list)\n  local best = list[1]\n  for _, e in ipairs(list) do\n    if e.hp > best.hp then best = e end\n  end\n  return best\nend",
      },
      {
        text = "Tables can hold tables that hold tables: `hero.bag = { gem = 2 }`, then `hero.bag.gem`. " ..
               "In `_init`, give hero a bag with 5 coins, then call `pick_up(hero.bag, \"coin\")` once.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.hero) ~= "table" or type(w.hero.bag) ~= "table" then return false, "hero.bag should be a table." end
          return w.hero.bag.coin == 6, "hero.bag.coin should be 6 after picking one up (it's " .. tostring(w.hero.bag.coin) .. ")."
        end,
        add = 'function _init()\n  hero = { name = "pip", hp = 3, speed = 2 }\n  hero.bag = { coin = 5 }\n  pick_up(hero.bag, "coin")\nend',
      },
    },
  },

  {
    id = "tables_tricks", title = "Copies, sorting, grids, stacks and queues",
    blurb = "The tricks: why two names can share one table, sorting with your own rule, 2D maps, stacks, queues.",
    starter = starter("copies, sorting, grids", "tables can be shared, sorted, stacked and laid out in grids."),
    steps = {
      {
        text = "`b = a` does **not** copy a table: both names point at the same one, so changing b changes a! " ..
               "Write `copy(t)` that makes a real copy: a new table `{}`, then `for k, v in pairs(t) do c[k] = v end`.",
        check = function(c)
          local src = { 1, 2, x = 5 }
          local ok, v = c.call("copy", src)
          if not ok then return false, v end
          if v == src then return false, "That's the same table, not a copy: make a new one with {}." end
          if type(v) ~= "table" or v[1] ~= 1 or v[2] ~= 2 or v.x ~= 5 then return false, "The copy should have everything the original has." end
          v.x = 9
          return src.x == 5, "Changing the copy changed the original!"
        end,
        add = "function copy(t)\n  local c = {}\n  for k, v in pairs(t) do\n    c[k] = v\n  end\n  return c\nend",
      },
      {
        text = "`table.sort(list)` sorts numbers small to big. For anything else, give it **your own rule**: a " ..
               "function saying if a comes before b. Write `by_score(list)` that sorts players highest score first:\n" ..
               "`table.sort(list, function(a, b) return a.score > b.score end)`\n`return list`",
        check = function(c)
          local list = { { name = "a", score = 3 }, { name = "b", score = 9 }, { name = "c", score = 5 } }
          local ok, v = c.call("by_score", list)
          if not ok then return false, v end
          return v and v[1].name == "b" and v[2].name == "c" and v[3].name == "a", "Highest score first: b (9), c (5), a (3)."
        end,
        add = "function by_score(list)\n  table.sort(list, function(a, b) return a.score > b.score end)\n  return list\nend",
      },
      {
        text = "A **grid** is a list of rows, and each row is a list: `grid[y][x]`. Great for boards, levels and " ..
               "pathfinding. Write `make_grid(w, h, value)`: for each y from 1 to h make a row, and fill x from 1 to w.",
        check = function(c)
          local ok, g = c.call("make_grid", 4, 3, ".")
          if not ok then return false, g end
          if type(g) ~= "table" or #g ~= 3 then return false, "make_grid(4, 3, \".\") should have 3 rows." end
          if type(g[1]) ~= "table" or #g[1] ~= 4 then return false, "Each row should have 4 things." end
          if g[2][3] ~= "." then return false, "Every cell should hold the value." end
          g[1][1] = "#"
          return g[2][1] == ".", "Each row must be its own table (one {} per row), or changing one changes all."
        end,
        add = "function make_grid(w, h, value)\n  local grid = {}\n  for y = 1, h do\n    grid[y] = {}\n    for x = 1, w do\n      grid[y][x] = value\n    end\n  end\n  return grid\nend",
      },
      {
        text = "A **stack** is last-in, first-out, like a pile of plates (and like undo!). Write `push(s, v)` " ..
               "(`add(s, v)`) and `pop(s)` (`return deli(s)`: takes off the last one and gives it back).",
        check = function(c)
          local s = {}
          local ok, err = c.call("push", s, "a")
          if not ok then return false, err end
          c.call("push", s, "b")
          c.call("push", s, "c")
          local _, top = c.call("pop", s)
          local _, nxt = c.call("pop", s)
          return top == "c" and nxt == "b" and #s == 1, "Push a, b, c then pop twice: you should get c, then b, with a left."
        end,
        add = "function push(s, v)\n  add(s, v)\nend\n\nfunction pop(s)\n  return deli(s)\nend",
      },
      {
        text = "A **queue** is first-in, first-out, like a line at a shop (pathfinding uses one!). Write " ..
               "`enqueue(q, v)` (add at the end) and `dequeue(q)` (`return deli(q, 1)`: take from the front).",
        check = function(c)
          local q = {}
          local ok, err = c.call("enqueue", q, 1)
          if not ok then return false, err end
          c.call("enqueue", q, 2)
          c.call("enqueue", q, 3)
          local _, first = c.call("dequeue", q)
          local _, second = c.call("dequeue", q)
          return first == 1 and second == 2 and #q == 1, "Queue 1, 2, 3 then dequeue twice: 1, then 2."
        end,
        add = "function enqueue(q, v)\n  add(q, v)\nend\n\nfunction dequeue(q)\n  return deli(q, 1)\nend",
      },
    },
  },

  {
    id = "tables_sets", title = "Sets, counting and lookups",
    blurb = "Using names as a quick yes/no, removing doubles, counting things, merging tables.",
    starter = starter("sets and lookups", "names make fast questions: is this a wall? have I seen this before?"),
    steps = {
      {
        text = "A **set** uses the things as names and `true` as values, so asking \"is it in there?\" is instant: " ..
               "`solid[\"rock\"]`. Write `make_set(list)` that returns `{ rock = true, wall = true }` from " ..
               "`{ \"rock\", \"wall\" }`.",
        check = function(c)
          local ok, s = c.call("make_set", { "rock", "wall" })
          if not ok then return false, s end
          if type(s) ~= "table" then return false, "make_set should give back a table." end
          return s.rock == true and s.wall == true and s.grass == nil, "Each thing should be a name with the value true."
        end,
        add = "function make_set(list)\n  local s = {}\n  for _, v in ipairs(list) do\n    s[v] = true\n  end\n  return s\nend",
      },
      {
        text = "Write `unique(list)` that returns a new list without doubles, in the same order. Keep a set of " ..
               "what you've `seen`; only add a thing if `not seen[v]`.",
        check = function(c)
          local ok, v = c.call("unique", { 1, 2, 2, 3, 1 })
          if not ok then return false, v end
          return same(v, { 1, 2, 3 }), "unique({1, 2, 2, 3, 1}) should be { 1, 2, 3 }, not " .. show(v)
        end,
        add = "function unique(list)\n  local seen, out = {}, {}\n  for _, v in ipairs(list) do\n    if not seen[v] then\n      seen[v] = true\n      add(out, v)\n    end\n  end\n  return out\nend",
      },
      {
        text = "Counting: write `count_each(list)` that returns how many of each thing: `{ \"a\", \"b\", \"a\" }` " ..
               "gives `{ a = 2, b = 1 }`. (It's just like `pick_up` from the last lesson.)",
        check = function(c)
          local ok, v = c.call("count_each", { "a", "b", "a" })
          if not ok then return false, v end
          return type(v) == "table" and v.a == 2 and v.b == 1, "count_each({\"a\", \"b\", \"a\"}) should be { a = 2, b = 1 }."
        end,
        add = "function count_each(list)\n  local counts = {}\n  for _, v in ipairs(list) do\n    counts[v] = (counts[v] or 0) + 1\n  end\n  return counts\nend",
      },
      {
        text = "Write `merge(a, b)`: a **new** table with everything from a, then everything from b (b wins when " ..
               "both have the same name). Handy for settings: `merge(defaults, mine)`.",
        check = function(c)
          local a, b = { speed = 1, hp = 3 }, { speed = 5 }
          local ok, v = c.call("merge", a, b)
          if not ok then return false, v end
          if v == a or v == b then return false, "Make a new table, so a and b stay as they were." end
          return type(v) == "table" and v.speed == 5 and v.hp == 3 and a.speed == 1, "merge({speed=1, hp=3}, {speed=5}) should be {speed=5, hp=3}."
        end,
        add = "function merge(a, b)\n  local out = {}\n  for k, v in pairs(a) do out[k] = v end\n  for k, v in pairs(b) do out[k] = v end\n  return out\nend",
      },
    },
  },
}
