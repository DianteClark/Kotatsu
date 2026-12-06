-- Expert: Advanced Lua. Classes with metatables, closures, and coroutines.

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
    id = "classes", title = "Classes with metatables",
    blurb = "Blueprints for things: new(), methods with :, shared defaults, inheritance and + for your own types.",
    starter = starter("classes with metatables", "one blueprint, many things: every slime acts like a slime."),
    steps = {
      {
        text = "A **class** is a table of shared behaviour. A **metatable** tells Lua \"if you can't find something " ..
               "in this table, look in that one\" (that's `__index`). Write:\n`Dog = {}`\n`Dog.__index = Dog`\n" ..
               "`function Dog.new(name)`\n`  return setmetatable({ name = name }, Dog)`\n`end`",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.Dog) ~= "table" or type(w.Dog.new) ~= "function" then return false, "I can't find Dog.new." end
          local ok, d = pcall(w.Dog.new, "rex")
          if not ok then return false, "Dog.new(\"rex\") made an error: " .. tostring(d) end
          if type(d) ~= "table" or d.name ~= "rex" then return false, "Dog.new(\"rex\") should give a table with name \"rex\"." end
          return getmetatable(d) == w.Dog and w.Dog.__index == w.Dog, "Use setmetatable(..., Dog), and set Dog.__index = Dog."
        end,
        add = "Dog = {}\nDog.__index = Dog\n\nfunction Dog.new(name)\n  return setmetatable({ name = name }, Dog)\nend",
      },
      {
        text = "A **method** is a function in the class. With `:`, the thing you call it on arrives as `self`. Write:\n" ..
               "`function Dog:speak()`\n`  return self.name .. \" says woof\"`\n`end`\nThen `Dog.new(\"rex\"):speak()` " ..
               "works for every dog.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          local ok, v = pcall(function() return w.Dog.new("rex"):speak() end)
          if not ok then return false, "Dog.new(\"rex\"):speak() made an error: " .. tostring(v) end
          return v == "rex says woof", ("speak gave %q but should give \"rex says woof\"."):format(tostring(v))
        end,
        add = 'function Dog:speak()\n  return self.name .. " says woof"\nend',
      },
      {
        text = "Shared defaults: put a value on the class, and every dog \"has\" it without each one storing it. " ..
               "Add `Dog.legs = 4`. A dog can still have its own: `d.legs = 3` only changes that one.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          local a, b = w.Dog.new("a"), w.Dog.new("b")
          if a.legs ~= 4 then return false, "Every dog should have legs = 4 through the class." end
          b.legs = 3
          return a.legs == 4 and rawget(a, "legs") == nil, "The 4 should live on Dog, not be copied into each dog."
        end,
        add = "Dog.legs = 4",
      },
      {
        text = "**Inheritance:** a Puppy is a Dog with changes. Its metatable points at Dog, so anything Puppy " ..
               "doesn't have comes from Dog:\n`Puppy = setmetatable({}, { __index = Dog })`\n`Puppy.__index = Puppy`\n" ..
               "`function Puppy.new(name) return setmetatable(Dog.new(name), Puppy) end`\n" ..
               "`function Puppy:speak() return self.name .. \" says yip\" end`",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.Puppy) ~= "table" then return false, "I can't find Puppy." end
          local ok, p = pcall(w.Puppy.new, "bo")
          if not ok or type(p) ~= "table" then return false, "Puppy.new(\"bo\") should make a puppy." end
          local ok2, v = pcall(function() return p:speak() end)
          if not ok2 or v ~= "bo says yip" then return false, "A puppy's speak should say \"bo says yip\"." end
          return p.legs == 4 and w.Dog.new("x"):speak() == "x says woof", "A puppy still gets legs from Dog, and dogs still woof."
        end,
        add = 'Puppy = setmetatable({}, { __index = Dog })\nPuppy.__index = Puppy\n\nfunction Puppy.new(name)\n  return setmetatable(Dog.new(name), Puppy)\nend\n\nfunction Puppy:speak()\n  return self.name .. " says yip"\nend',
      },
      {
        text = "Metatables can teach `+` new tricks. Make a 2D vector class `Vec` (like Dog: `Vec = {}`, " ..
               "`Vec.__index = Vec`, `Vec.new(x, y)`), then:\n`function Vec.__add(a, b) return Vec.new(a.x + b.x, a.y + b.y) end`\n" ..
               "Now `Vec.new(1, 2) + Vec.new(3, 4)` is a Vec at 4, 6.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.Vec) ~= "table" or type(w.Vec.new) ~= "function" then return false, "I can't find Vec.new." end
          local ok, v = pcall(function() return w.Vec.new(1, 2) + w.Vec.new(3, 4) end)
          if not ok then return false, "Adding two Vecs made an error: " .. tostring(v) .. " (is __add there?)" end
          return type(v) == "table" and near(v.x, 4) and near(v.y, 6) and getmetatable(v) == w.Vec, "The sum should be a Vec at 4, 6."
        end,
        add = "Vec = {}\nVec.__index = Vec\n\nfunction Vec.new(x, y)\n  return setmetatable({ x = x, y = y }, Vec)\nend\n\nfunction Vec.__add(a, b)\n  return Vec.new(a.x + b.x, a.y + b.y)\nend",
      },
    },
  },

  {
    id = "closures", title = "Closures",
    blurb = "Functions that remember: counters, adders, run-once and little timers.",
    starter = starter("closures", "a function made inside another remembers the variables around it."),
    steps = {
      {
        text = "A function made **inside** another one keeps the local variables around it, even after the outer " ..
               "function is done. That's a closure. Write:\n`function make_counter()`\n`  local count = 0`\n" ..
               "`  return function()`\n`    count += 1`\n`    return count`\n`  end`\n`end`",
        check = function(c)
          local ok, counter = c.call("make_counter")
          if not ok then return false, counter end
          if type(counter) ~= "function" then return false, "make_counter should give back a function." end
          local a, b = counter(), counter()
          if a ~= 1 or b ~= 2 then return false, "Calling the counter should give 1, then 2." end
          local _, other = c.call("make_counter")
          return other() == 1, "Each counter should count by itself (a new count every time)."
        end,
        add = "function make_counter()\n  local count = 0\n  return function()\n    count += 1\n    return count\n  end\nend",
      },
      {
        text = "Closures can remember what you gave them. Write `make_adder(n)` that returns a function adding n: " ..
               "`local add5 = make_adder(5)`, then `add5(2)` is 7.",
        check = function(c)
          local ok, add5 = c.call("make_adder", 5)
          if not ok then return false, add5 end
          if type(add5) ~= "function" then return false, "make_adder(5) should give back a function." end
          return add5(2) == 7 and add5(10) == 15, "make_adder(5) then (2) should be 7."
        end,
        add = "function make_adder(n)\n  return function(x)\n    return x + n\n  end\nend",
      },
      {
        text = "Write `once(f)`: it returns a function that calls f the first time only (and after that does " ..
               "nothing). Great for \"play this sound once\". Keep a `local done = false` beside it.",
        check = function(c)
          local count = 0
          local ok, g = c.call("once", function() count = count + 1 end)
          if not ok then return false, g end
          if type(g) ~= "function" then return false, "once(f) should give back a function." end
          g(); g(); g()
          return count == 1, ("f ran %d times but should run once."):format(count)
        end,
        add = "function once(f)\n  local done = false\n  return function(...)\n    if done then return end\n    done = true\n    return f(...)\n  end\nend",
      },
      {
        text = "A little timer: `make_timer(frames)` returns a function you call every frame; it returns `true` " ..
               "once the frames have passed. (Count down a `local left = frames`.)",
        check = function(c)
          local ok, tick = c.call("make_timer", 3)
          if not ok then return false, tick end
          if type(tick) ~= "function" then return false, "make_timer(3) should give back a function." end
          local a, b, d = tick(), tick(), tick()
          return not a and not b and d == true and tick() == true, "With 3 frames: false, false, then true (and true after that)."
        end,
        add = "function make_timer(frames)\n  local left = frames\n  return function()\n    left -= 1\n    return left <= 0\n  end\nend",
      },
    },
  },

  {
    id = "coroutines", title = "Coroutines and cutscenes",
    blurb = "Functions that can pause: write a cutscene top to bottom, with waits, instead of a tangle of timers.",
    starter = starter("coroutines and cutscenes", "a coroutine is a function that can stop half-way and carry on later."),
    steps = {
      {
        text = "`yield()` inside a coroutine pauses it until it's **resumed** again (once a frame, here). So waiting " ..
               "is just a loop of yields:\n`function wait(frames)`\n`  for i = 1, frames do yield() end`\n`end`",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.wait) ~= "function" then return false, "I can't find a function called wait." end
          local co = coroutine.create(function() w.wait(3) end)
          local n = 0
          while coroutine.status(co) ~= "dead" and n < 10 do coroutine.resume(co); n = n + 1 end
          return n == 4, "wait(3) should pause 3 times (then finish on the 4th resume)."
        end,
        add = "function wait(frames)\n  for i = 1, frames do\n    yield()\n  end\nend",
      },
      {
        text = "Write the story, top to bottom:\n`function story()`\n`  msg = \"hello!\"`\n`  wait(30)`\n" ..
               "`  msg = \"nice to meet you\"`\n`  wait(30)`\n`  msg = \"bye!\"`\n`end`",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.story) ~= "function" then return false, "I can't find a function called story." end
          return c.has('"hello!"') and c.has("wait%s*%(%s*30"), "story should say hello!, wait 30, and so on."
        end,
        add = 'function story()\n  msg = "hello!"\n  wait(30)\n  msg = "nice to meet you"\n  wait(30)\n  msg = "bye!"\nend',
      },
      {
        text = "Run it: in `_init`, `scene = cocreate(story)`. In `_update`: " ..
               "`if costatus(scene) != \"dead\" then coresume(scene) end`. In `_draw`, print `msg or \"\"`. " ..
               "Each frame the story runs until its next yield, so it plays out over time.",
        check = function(c)
          local a, err = c.world(5)
          if not a then return false, err end
          if a.msg ~= "hello!" then return false, "After a few frames msg should be \"hello!\" (is the coroutine resumed in _update?)." end
          local b = c.world(45)
          local d = c.world(90)
          if not b or b.msg ~= "nice to meet you" then return false, "After 45 frames msg should be \"nice to meet you\"." end
          return d and d.msg == "bye!", "After 90 frames msg should be \"bye!\"."
        end,
        add = 'function _init()\n  scene = cocreate(story)\nend\n\nfunction _update()\n  if costatus(scene) != "dead" then coresume(scene) end\nend\n\nfunction _draw()\n  cls(1)\n  print(msg or "", 8, 60, 7)\nend',
      },
      {
        text = "Cutscenes move things too. In `_init`, add `hero = { x = 0, y = 120 }`. At the end of `story`, " ..
               "walk the hero right: `for i = 1, 60 do hero.x += 2; yield() end`. Draw the hero as a circle. " ..
               "That's a whole scripted scene, written like a recipe!",
        check = function(c)
          local a, err = c.world(50)
          if not a then return false, err end
          if type(a.hero) ~= "table" then return false, "I can't find hero." end
          if a.hero.x ~= 0 then return false, "The hero should wait for the talking to finish first (x still 0 at frame 50)." end
          local b = c.world(200)
          return b and b.hero.x == 120, ("After the walk, hero.x should be 120 (it's %s)."):format(tostring(b and b.hero.x))
        end,
        add = 'function story()\n  msg = "hello!"\n  wait(30)\n  msg = "nice to meet you"\n  wait(30)\n  msg = "bye!"\n  for i = 1, 60 do\n    hero.x += 2\n    yield()\n  end\nend\n\nfunction _init()\n  hero = { x = 0, y = 120 }\n  scene = cocreate(story)\nend\n\nfunction _draw()\n  cls(1)\n  print(msg or "", 8, 60, 7)\n  circfill(hero.x, hero.y, 6, 14)\nend',
      },
    },
  },
}
