-- Crafter: Words and text.

return {
  {
    id = "strings", title = "Words and text",
    blurb = "Gluing, cutting, shouting, padding scores with zeros, splitting words, and a typewriter for dialogue.",
    starter = [[
-- lesson: words and text
-- text in a game: names, scores, messages, dialogue. lua calls a piece of text a "string".
-- write what each step asks for below, then press Check my work.

function _draw()
  cls(1)
  print("words and text", 8, 8, 7)
end
]],
    steps = {
      {
        text = "Strings have their own commands: `s:upper()` is the same text in CAPITALS (the `:` means \"do this " ..
               "to s\"). Write `shout(s)` that returns `s:upper() .. \"!\"`.",
        check = function(c)
          local ok, v = c.call("shout", "hi")
          if not ok then return false, v end
          return v == "HI!", ("shout(\"hi\") gave %q but should be \"HI!\"."):format(tostring(v))
        end,
        add = 'function shout(s)\n  return s:upper() .. "!"\nend',
      },
      {
        text = "`sub(s, from, to)` cuts out a piece: `sub(\"kotatsu\", 1, 3)` is \"kot\". Write `initials(first, last)` " ..
               "that returns the first letter of each: \"Ada\", \"Lovelace\" gives \"AL\".",
        check = function(c)
          local ok, v = c.call("initials", "Ada", "Lovelace")
          if not ok then return false, v end
          return v == "AL", ("initials(\"Ada\", \"Lovelace\") gave %q but should be \"AL\"."):format(tostring(v))
        end,
        add = "function initials(first, last)\n  return sub(first, 1, 1) .. sub(last, 1, 1)\nend",
      },
      {
        text = "Arcade scores have zeros in front: 00042. `(\"%05d\"):format(n)` does it: `%05d` means \"a whole " ..
               "number, 5 digits wide, filled with 0\". Write `pad_score(n)`.",
        check = function(c)
          local ok, v = c.call("pad_score", 42)
          if not ok then return false, v end
          if v ~= "00042" then return false, ("pad_score(42) gave %q but should be \"00042\"."):format(tostring(v)) end
          local _, v2 = c.call("pad_score", 123456)
          return v2 == "123456", "Bigger numbers just get longer: pad_score(123456) is \"123456\"."
        end,
        add = 'function pad_score(n)\n  return ("%05d"):format(n)\nend',
      },
      {
        text = "`split(s, \" \")` cuts text into a list at every space. Write `word_count(s)` that returns how many " ..
               "words there are: `#split(s, \" \")`.",
        check = function(c)
          local ok, v = c.call("word_count", "the cat sat")
          if not ok then return false, v end
          if v ~= 3 then return false, "word_count(\"the cat sat\") should be 3." end
          local _, v2 = c.call("word_count", "hello")
          return v2 == 1, "One word is 1."
        end,
        add = 'function word_count(s)\n  return #split(s, " ")\nend',
      },
      {
        text = "Write `reverse_words(s)`: \"a b c\" becomes \"c b a\". Split it, build a new list from the back, " ..
               "then glue it with `table.concat(list, \" \")`.",
        check = function(c)
          local ok, v = c.call("reverse_words", "a b c")
          if not ok then return false, v end
          return v == "c b a", ("reverse_words(\"a b c\") gave %q but should be \"c b a\"."):format(tostring(v))
        end,
        add = 'function reverse_words(s)\n  local words = split(s, " ")\n  local out = {}\n  for i = #words, 1, -1 do\n    add(out, words[i])\n  end\n  return table.concat(out, " ")\nend',
      },
      {
        text = "Dialogue that types itself out: show only the first n letters, and make n grow. Write " ..
               "`typewriter(s, n)` that returns `sub(s, 1, n)`. Then make it move: in `_init` set `t = 0`; in " ..
               "`_update` do `t += 0.5`; in `_draw` print `typewriter(\"hello, traveller!\", flr(t))`.",
        check = function(c)
          local ok, v = c.call("typewriter", "hello", 2)
          if not ok then return false, v end
          if v ~= "he" then return false, "typewriter(\"hello\", 2) should be \"he\"." end
          local w = c.world(20)
          if not (w and type(w.t) == "number" and w.t > 5) then return false, "t should grow in _update, so the text types out." end
          local g = c.run(60)
          return g and c.count(g, 7) > 60, "I can't see the typed message on the screen yet."
        end,
        add = 'function typewriter(s, n)\n  return sub(s, 1, n)\nend\n\nfunction _init()\n  t = 0\nend\n\nfunction _update()\n  t += 0.5\nend\n\nfunction _draw()\n  cls(1)\n  print(typewriter("hello, traveller!", flr(t)), 8, 60, 7)\nend',
      },
    },
  },
}
