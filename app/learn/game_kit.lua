-- Expert: The game kit. Title screens with menu() and machine(), talking with say() and ask(), and save slots.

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
    id = "title_screen", title = "A title screen with states",
    blurb = "machine() keeps a game's screens apart (title, play, game over); menu() makes a menu in two lines.",
    starter = starter("a title screen", "every finished game has screens: a title, the game, a game over."),
    steps = {
      {
        text = "`machine()` holds a game's **states**, and which one it's in. In `_init`:\n" ..
               "`game = machine({ title = {}, play = {} }, \"title\")`\nThe second part says where it starts. " ..
               "`game.state` is now \"title\".",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.game) ~= "table" then return false, "I can't find game after _init." end
          return w.game.state == "title", "game.state should start as \"title\"."
        end,
        add = 'function _init()\n  game = machine({ title = {}, play = {} }, "title")\nend',
      },
      {
        text = "Each state can have its own `update` and `draw`. Make a menu and let the title state check it:\n" ..
               "`start_menu = menu({ \"start\", \"quit\" })` (in `_init`, before the machine), and the title state " ..
               "becomes\n`title = { update = function(m) if start_menu:update() == \"start\" then m:go(\"play\") end end }`\n" ..
               "Then `_update` runs the machine: `game:update()`.",
        check = function(c)
          local w, err = c.world(5, { [4] = true })
          if not w then return false, err end
          if type(w.start_menu) ~= "table" then return false, "I can't find start_menu." end
          return w.game.state == "play", "Pressing O (Z) on \"start\" should take the game to \"play\"."
        end,
        add = 'function _init()\n  start_menu = menu({ "start", "quit" })\n  game = machine({\n    title = { update = function(m) if start_menu:update() == "start" then m:go("play") end end },\n    play = {},\n  }, "title")\nend\n\nfunction _update()\n  game:update()\nend',
      },
      {
        text = "Now draw each state: give title `draw = function() print(\"my game\", 200, 80, 7) start_menu:draw() end` " ..
               "and play `draw = function() print(\"playing!\", 8, 8, 11) end`. Then `_draw` is just `cls(1)` and " ..
               "`game:draw()`. The picked menu line is yellow.",
        check = function(c)
          local g, err = c.run(2)
          if not g then return false, err end
          if c.count(g, 10) < 10 then return false, "I can't see the menu (the picked line is yellow, colour 10)." end
          local p = c.run(5, { [4] = true })
          return p and c.count(p, 11) > 10, "After pressing start, I can't see \"playing!\" in green (11)."
        end,
        add = 'function _init()\n  start_menu = menu({ "start", "quit" })\n  game = machine({\n    title = {\n      update = function(m) if start_menu:update() == "start" then m:go("play") end end,\n      draw = function() print("my game", 200, 80, 7) start_menu:draw() end,\n    },\n    play = { draw = function() print("playing!", 8, 8, 11) end },\n  }, "title")\nend\n\nfunction _draw()\n  cls(1)\n  game:draw()\nend',
      },
    },
  },

  {
    id = "talking", title = "Talking: say() and ask()",
    blurb = "Dialogue boxes that type themselves out, questions with choices, and stopping the hero while people talk.",
    starter = starter("talking", "say() opens a dialogue box; pressing O (Z) goes on."),
    steps = {
      {
        text = "In `_init`, set `coins = 0` and `x = 240`, then `say(\"hello! I'm the owl.\", { name = \"owl\" })`. " ..
               "Play it: the box types itself out, and O (Z) closes it. `talking()` is true while a box is open.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if w.coins ~= 0 then return false, "Set coins = 0 in _init." end
          return w.talking() == true, "After _init the owl should be talking (use say)."
        end,
        add = 'function _init()\n  coins = 0\n  x = 240\n  say("hello! I\'m the owl.", { name = "owl" })\nend',
      },
      {
        text = "Ask something: after the say, add\n`ask(\"want a coin?\", { \"yes\", \"no\" }, function(n) if n == 1 then coins += 1 end end)`\n" ..
               "The function runs with the number of the choice picked.",
        check = function(c)
          local w, err = c.world(240, { [4] = true })
          if not w then return false, err end
          return w.coins == 1 and not w.talking(), "Holding O through the talk (choosing yes) should give 1 coin."
        end,
        add = 'function _init()\n  coins = 0\n  x = 240\n  say("hello! I\'m the owl.", { name = "owl" })\n  ask("want a coin?", { "yes", "no" }, function(n) if n == 1 then coins += 1 end end)\nend',
      },
      {
        text = "The hero shouldn't walk off mid-sentence. In `_update`: `if not talking() then` move x with the " ..
               "left and right buttons `end`. Draw a circle at x, and print the coins.",
        check = function(c)
          local w, err = c.world(10, { [0] = true })
          if not w then return false, err end
          if w.x ~= 240 then return false, "While the owl talks, holding left shouldn't move x." end
          if not c.has("talking%s*%(") then return false, "Use talking() in _update." end
          return true
        end,
        add = 'function _update()\n  if not talking() then\n    if btn(0) then x -= 2 end\n    if btn(1) then x += 2 end\n  end\nend\n\nfunction _draw()\n  cls(1)\n  circfill(x, 140, 8, 14)\n  print("coins: " .. coins, 8, 8, 10)\nend',
      },
    },
  },

  {
    id = "saving", title = "Save slots",
    blurb = "Keep the player's progress between plays: save_game, load_game, save_info.",
    starter = starter("save slots", "a save slot keeps a table of your game's progress, even after it closes."),
    steps = {
      {
        text = "Start from the save if there is one: in `_init`,\n`data = load_game(1) or { level = 1, coins = 0 }`\n" ..
               "(`load_game` gives nil when slot 1 is empty, so `or` gives a new game).",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          w.delete_save(1)
          local w2 = c.world(1)
          return type(w2.data) == "table" and w2.data.level == 1, "data should be { level = 1, coins = 0 } with no save."
        end,
        add = "function _init()\n  data = load_game(1) or { level = 1, coins = 0 }\nend",
      },
      {
        text = "Write `save_now()` that calls `save_game(1, data)`. Anything in data (numbers, strings, lists, " ..
               "tables) is kept.",
        check = function(c)
          local w, err = c.world(1)
          if not w then return false, err end
          if type(w.save_now) ~= "function" then return false, "I can't find a function called save_now." end
          w.data.coins = 7
          w.save_now()
          local w2 = c.world(1)
          local ok = w2.data and w2.data.coins == 7
          w2.delete_save(1)
          return ok, "After save_now, the next play should start with the saved coins."
        end,
        add = "function save_now()\n  save_game(1, data)\nend",
      },
      {
        text = "Show the slot on screen: `local info = save_info(1)`, then print `\"saved \" .. info.time` if " ..
               "there's a save, or `\"no save yet\"` if info is nil.",
        check = function(c)
          local g, err = c.run(1)
          if not g then return false, err end
          if not c.has("save_info%s*%(") then return false, "Use save_info(1) in _draw." end
          return c.count(g, 7) > 30, "I can't see the slot's line (white writing)."
        end,
        add = 'function _draw()\n  cls(1)\n  local info = save_info(1)\n  print(info and ("saved " .. info.time) or "no save yet", 8, 8, 7)\nend',
      },
    },
  },
}
