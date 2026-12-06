-- Apprentice: Lua basics. Each lesson asks you to write small functions; each check calls them to see what
-- they give back. (The tests run every answer, so these can never quietly break.)

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.001 end
local function starter(title, about)
  return ([[
-- lesson: %s
-- %s
-- write each function the step asks for below, then press Check my work.

function _draw()
  cls(1)
  print("%s", 8, 8, 7)
  print("the checks call your functions:", 8, 30, 13)
  print("they don't need to draw anything!", 8, 42, 13)
end
]]):format(title, about, title)
end

return {
  {
    id = "maths", title = "Numbers and maths",
    blurb = "Adding, dividing, remainders, rounding and keeping numbers in a range.",
    starter = starter("numbers and maths", "games are full of numbers: positions, speeds, scores, health."),
    steps = {
      {
        text = "A **function** is a named recipe. Write one that works out the area of a box:\n" ..
               "`function area(w, h)`\n`  return w * h`\n`end`\n" ..
               "`w` and `h` are the numbers you give it; `return` hands the answer back.",
        check = function(c)
          local ok, v = c.call("area", 3, 4)
          if not ok then return false, v end
          if v ~= 12 then return false, "area(3, 4) gave " .. tostring(v) .. " but should give 12 (3 times 4)." end
          local _, v2 = c.call("area", 10, 2)
          return v2 == 20, "area(10, 2) should be 20."
        end,
        add = "function area(w, h)\n  return w * h\nend",
      },
      {
        text = "Now `average(a, b)`: add them, then divide by 2. Watch out: `a + b / 2` divides **only b** first " ..
               "(like in maths class). Use brackets: `(a + b) / 2`.",
        check = function(c)
          local ok, v = c.call("average", 3, 5)
          if not ok then return false, v end
          if not near(v, 4) then return false, "average(3, 5) gave " .. tostring(v) .. ", but should be 4. Brackets?" end
          local _, v2 = c.call("average", 1, 2)
          return near(v2, 1.5), "average(1, 2) should be 1.5: Lua keeps the half."
        end,
        add = "function average(a, b)\n  return (a + b) / 2\nend",
      },
      {
        text = "`%` gives the **remainder** after dividing: `7 % 2` is 1, `8 % 2` is 0. Write `is_even(n)` that " ..
               "returns `n % 2 == 0` (true or false). Games use `%` for \"every 10th frame\": `if t % 10 == 0`.",
        check = function(c)
          local ok, v = c.call("is_even", 4)
          if not ok then return false, v end
          local _, v2 = c.call("is_even", 7)
          if v ~= true or v2 ~= false then return false, "is_even(4) should be true and is_even(7) false." end
          return true
        end,
        add = "function is_even(n)\n  return n % 2 == 0\nend",
      },
      {
        text = "Rounding: `flr(x)` rounds **down** (2.9 becomes 2). To round to the **nearest** whole number, add a " ..
               "half first. Write `nearest(x)` that returns `flr(x + 0.5)`.",
        check = function(c)
          local ok, v = c.call("nearest", 2.4)
          if not ok then return false, v end
          local _, v2 = c.call("nearest", 2.6)
          local _, v3 = c.call("nearest", -1.2)
          if v ~= 2 or v2 ~= 3 then return false, "nearest(2.4) should be 2 and nearest(2.6) should be 3." end
          return v3 == -1, "nearest(-1.2) should be -1."
        end,
        add = "function nearest(x)\n  return flr(x + 0.5)\nend",
      },
      {
        text = "Keeping things in range: `mid(a, b, c)` gives whichever of the three is in the middle. " ..
               "So `mid(lo, x, hi)` keeps x between lo and hi. Write `keep_between(x, lo, hi)` with it.",
        check = function(c)
          local ok, v = c.call("keep_between", 5, 0, 3)
          if not ok then return false, v end
          local _, v2 = c.call("keep_between", -1, 0, 3)
          local _, v3 = c.call("keep_between", 2, 0, 3)
          if v ~= 3 then return false, "keep_between(5, 0, 3) should be 3 (too big becomes the top)." end
          if v2 ~= 0 then return false, "keep_between(-1, 0, 3) should be 0 (too small becomes the bottom)." end
          return v3 == 2, "keep_between(2, 0, 3) should stay 2."
        end,
        add = "function keep_between(x, lo, hi)\n  return mid(lo, x, hi)\nend",
      },
    },
  },

  {
    id = "decisions", title = "Making decisions",
    blurb = "if, elseif, else, and, or, not: how a game chooses what happens.",
    starter = starter("making decisions", "if this, then that: every game rule is a decision."),
    steps = {
      {
        text = "Write `grade(score)`: return \"A\" if the score is 90 or more, \"B\" if it's 70 or more, and \"C\" " ..
               "otherwise.\n`if score >= 90 then return \"A\"`\n`elseif score >= 70 then return \"B\"`\n" ..
               "`else return \"C\" end`\nThe order matters: Lua checks from the top and stops at the first match.",
        check = function(c)
          local ok, a = c.call("grade", 95)
          if not ok then return false, a end
          local _, b = c.call("grade", 70)
          local _, cc = c.call("grade", 12)
          if a ~= "A" then return false, "grade(95) should be \"A\"." end
          if b ~= "B" then return false, "grade(70) should be \"B\" (70 counts: use >=)." end
          return cc == "C", "grade(12) should be \"C\"."
        end,
        add = 'function grade(score)\n  if score >= 90 then\n    return "A"\n  elseif score >= 70 then\n    return "B"\n  else\n    return "C"\n  end\nend',
      },
      {
        text = "`and`, `or`, `not` join ideas. Write `can_jump(on_ground, has_wings)`: you can jump when you're on " ..
               "the ground **or** you have wings. Just `return on_ground or has_wings`.",
        check = function(c)
          local ok, a = c.call("can_jump", true, false)
          if not ok then return false, a end
          local _, b = c.call("can_jump", false, true)
          local _, d = c.call("can_jump", false, false)
          if not a or not b then return false, "Either one should be enough to jump." end
          return not d, "With neither, can_jump should be false."
        end,
        add = "function can_jump(on_ground, has_wings)\n  return on_ground or has_wings\nend",
      },
      {
        text = "Write `sign_word(n)`: \"plus\" for numbers above 0, \"minus\" below 0, and \"zero\" for 0.",
        check = function(c)
          local ok, a = c.call("sign_word", 5)
          if not ok then return false, a end
          local _, b = c.call("sign_word", -2)
          local _, z = c.call("sign_word", 0)
          if a ~= "plus" or b ~= "minus" then return false, "5 should give \"plus\" and -2 \"minus\"." end
          return z == "zero", "0 should give \"zero\"."
        end,
        add = 'function sign_word(n)\n  if n > 0 then\n    return "plus"\n  elseif n < 0 then\n    return "minus"\n  end\n  return "zero"\nend',
      },
      {
        text = "The classic: `fizz(n)` returns \"fizzbuzz\" if n divides by 15, \"fizz\" if by 3, \"buzz\" if by 5, " ..
               "otherwise n itself. (\"divides by 3\" is `n % 3 == 0`.) Which check has to come first?",
        check = function(c)
          local ok, a = c.call("fizz", 9)
          if not ok then return false, a end
          local _, b = c.call("fizz", 10)
          local _, d = c.call("fizz", 30)
          local _, e = c.call("fizz", 7)
          if d ~= "fizzbuzz" then return false, "fizz(30) should be \"fizzbuzz\": check 15 before 3 and 5." end
          if a ~= "fizz" or b ~= "buzz" then return false, "fizz(9) should be \"fizz\" and fizz(10) \"buzz\"." end
          return e == 7, "fizz(7) should give back 7."
        end,
        add = 'function fizz(n)\n  if n % 15 == 0 then return "fizzbuzz" end\n  if n % 3 == 0 then return "fizz" end\n  if n % 5 == 0 then return "buzz" end\n  return n\nend',
      },
    },
  },

  {
    id = "loops", title = "Loops",
    blurb = "for, while and loops inside loops: doing things many times (and drawing patterns).",
    starter = starter("loops", "a loop does the same thing many times, so you don't have to."),
    steps = {
      {
        text = "`for i = 1, 10 do ... end` runs its inside 10 times, with i going 1, 2, 3... Write `sum_to(n)` " ..
               "that adds up 1 + 2 + ... + n:\n`local total = 0`\n`for i = 1, n do total += i end`\n`return total`",
        check = function(c)
          local ok, v = c.call("sum_to", 10)
          if not ok then return false, v end
          if v ~= 55 then return false, "sum_to(10) should be 55, but it's " .. tostring(v) .. "." end
          local _, v2 = c.call("sum_to", 1)
          return v2 == 1, "sum_to(1) should be 1."
        end,
        add = "function sum_to(n)\n  local total = 0\n  for i = 1, n do\n    total += i\n  end\n  return total\nend",
      },
      {
        text = "Loops can count down: `for i = n, 1, -1 do` (the third number is the step). Write `count_down(n)` " ..
               "that builds the text \"3 2 1 go\" for n = 3: start with `local s = \"\"`, add `i .. \" \"` each time, " ..
               "then add \"go\" at the end.",
        check = function(c)
          local ok, v = c.call("count_down", 3)
          if not ok then return false, v end
          if v ~= "3 2 1 go" then return false, ("count_down(3) gave %q but should give \"3 2 1 go\"."):format(tostring(v)) end
          local _, v2 = c.call("count_down", 1)
          return v2 == "1 go", "count_down(1) should be \"1 go\"."
        end,
        add = 'function count_down(n)\n  local s = ""\n  for i = n, 1, -1 do\n    s = s .. i .. " "\n  end\n  return s .. "go"\nend',
      },
      {
        text = "`while` loops keep going **while** something is true. Write `halvings(n)`: how many times can you " ..
               "halve n before it's below 1? (8 → 4 → 2 → 1 → 0.5 is 4 times.)\n`local count = 0`\n" ..
               "`while n >= 1 do n /= 2; count += 1 end`\n`return count`",
        check = function(c)
          local ok, v = c.call("halvings", 8)
          if not ok then return false, v end
          if v ~= 4 then return false, "halvings(8) should be 4." end
          local _, v2 = c.call("halvings", 0.5)
          return v2 == 0, "halvings(0.5) should be 0 (it's already below 1)."
        end,
        add = "function halvings(n)\n  local count = 0\n  while n >= 1 do\n    n /= 2\n    count += 1\n  end\n  return count\nend",
      },
      {
        text = "A loop **inside** a loop makes grids. Replace `_draw` with one that draws a checkerboard of " ..
               "16-pixel squares:\n`cls(0)`\n`for y = 0, 16 do`\n`  for x = 0, 29 do`\n" ..
               "`    if (x + y) % 2 == 0 then rectfill(x * 16, y * 16, x * 16 + 15, y * 16 + 15, 7) end`\n`  end`\n`end`",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          local idx = g:capture_indices()
          local function at(x, y) return idx:byte(y * g.W + x + 1) end
          if at(4, 4) ~= 7 then return false, "The top-left square should be white (7)." end
          if at(20, 4) == 7 then return false, "The next square along should be dark: is it (x + y) % 2 == 0?" end
          if at(20, 20) ~= 7 then return false, "Squares should go diagonally like a chessboard." end
          return true
        end,
        add = "function _draw()\n  cls(0)\n  for y = 0, 16 do\n    for x = 0, 29 do\n      if (x + y) % 2 == 0 then\n        rectfill(x * 16, y * 16, x * 16 + 15, y * 16 + 15, 7)\n      end\n    end\n  end\nend",
      },
    },
  },

  {
    id = "functions", title = "Functions",
    blurb = "Inputs, outputs, several outputs, defaults, functions as values, and functions calling themselves.",
    starter = starter("functions", "functions are your own commands: write once, use everywhere."),
    steps = {
      {
        text = "Write `greet(name)` that returns `\"hi, \" .. name` (`..` glues text together).",
        check = function(c)
          local ok, v = c.call("greet", "pip")
          if not ok then return false, v end
          return v == "hi, pip", ("greet(\"pip\") gave %q but should be \"hi, pip\"."):format(tostring(v))
        end,
        add = 'function greet(name)\n  return "hi, " .. name\nend',
      },
      {
        text = "A function can give back **two** things: `return a, b`. Write `min_max(a, b)` that returns the " ..
               "smaller one, then the bigger one. (Use it like `local lo, hi = min_max(9, 4)`.)",
        check = function(c)
          local ok, lo, hi = c.call("min_max", 9, 4)
          if not ok then return false, lo end
          if lo ~= 4 or hi ~= 9 then return false, "min_max(9, 4) should give 4, 9." end
          local _, lo2, hi2 = c.call("min_max", 1, 2)
          return lo2 == 1 and hi2 == 2, "min_max(1, 2) should give 1, 2."
        end,
        add = "function min_max(a, b)\n  if a < b then return a, b end\n  return b, a\nend",
      },
      {
        text = "Leaving something out gives `nil`. A trick for a **default**: `dmg = dmg or 1` means \"dmg, or 1 " ..
               "if there isn't one\". Write `hit(hp, dmg)` that returns hp minus dmg, where dmg is 1 if left out.",
        check = function(c)
          local ok, v = c.call("hit", 10)
          if not ok then return false, v end
          local _, v2 = c.call("hit", 10, 3)
          if v ~= 9 then return false, "hit(10) should be 9 (one damage when left out)." end
          return v2 == 7, "hit(10, 3) should be 7."
        end,
        add = "function hit(hp, dmg)\n  dmg = dmg or 1\n  return hp - dmg\nend",
      },
      {
        text = "Functions are values, like numbers: you can hand one to another function. Write `twice(f, x)` that " ..
               "returns `f(f(x))`: it does f, then does f again to the answer.",
        check = function(c)
          local ok, v = c.call("twice", function(n) return n + 3 end, 1)
          if not ok then return false, v end
          if v ~= 7 then return false, "twice(add_3, 1) should be 7 (1 + 3 + 3)." end
          local _, v2 = c.call("twice", function(n) return n * 2 end, 5)
          return v2 == 20, "twice(double, 5) should be 20."
        end,
        add = "function twice(f, x)\n  return f(f(x))\nend",
      },
      {
        text = "A function can call **itself** (that's recursion). `factorial(n)` is n × (n-1) × ... × 1: " ..
               "if n is 1 or less return 1, otherwise return `n * factorial(n - 1)`.",
        check = function(c)
          local ok, v = c.call("factorial", 5)
          if not ok then return false, v end
          if v ~= 120 then return false, "factorial(5) should be 120 (5 × 4 × 3 × 2 × 1)." end
          local _, v2 = c.call("factorial", 1)
          return v2 == 1, "factorial(1) should be 1."
        end,
        add = "function factorial(n)\n  if n <= 1 then return 1 end\n  return n * factorial(n - 1)\nend",
      },
    },
  },
}
