-- Learn: every course, by rank, from your very first line of code to Master Game Dev.
--
-- A course is a few lessons on one topic. A lesson is a project you build step by step, and every step's
-- check runs your game (see app/lessons.lua). Lessons in the first course live in app/lessons.lua; the
-- others are in the files next to this one, one file per course.

local courses = {}

courses.RANKS = {
  {
    id = "seedling", name = "Seedling", about = "Your first lines of code: draw, move, play.",
    courses = {
      { id = "first_steps", title = "First steps", blurb = "Six short lessons from a blue screen to a whole little game.",
        lessons = { "hello", "shapes", "moving", "buttons", "coins", "time" } },
    },
  },
  {
    id = "apprentice", name = "Apprentice", about = "The Lua language, one idea at a time.",
    courses = {
      { id = "lua_basics", title = "Lua basics", blurb = "Maths, decisions, loops and functions: the bones of every program.",
        lessons = require("app.learn.lua_basics") },
    },
  },
  {
    id = "crafter", name = "Crafter", about = "Deep dives: tables, text, and the maths behind smooth motion.",
    courses = {
      { id = "tables", title = "Tables, all of them", blurb = "Lists, dictionaries, grids, stacks, queues, sets, sorting and copying.",
        lessons = require("app.learn.tables") },
      { id = "strings", title = "Words and text", blurb = "Joining, cutting, formatting and splitting text (and a typewriter).",
        lessons = require("app.learn.strings") },
      { id = "game_maths", title = "Game maths", blurb = "Waves, wiggles, orbits, angles, aiming, lerp and easing.",
        lessons = require("app.learn.game_maths") },
    },
  },
  {
    id = "expert", name = "Expert", about = "Bigger ideas for bigger games.",
    courses = {
      { id = "advanced_lua", title = "Advanced Lua", blurb = "Classes with metatables, closures, and coroutines for cutscenes.",
        lessons = require("app.learn.advanced_lua") },
      { id = "game_kit", title = "The game kit", blurb = "Title screens with states and menus, talking, and save slots.",
        lessons = require("app.learn.game_kit") },
    },
  },
  {
    id = "master", name = "Master", about = "The clever stuff behind smart enemies and endless worlds.",
    courses = {
      { id = "ai", title = "Smart enemies", blurb = "Grids, neighbours, and pathfinding that walks around walls.",
        lessons = require("app.learn.ai") },
      { id = "procedural", title = "Procedural worlds", blurb = "Seeds, caves that grow themselves, and endless hills.",
        lessons = require("app.learn.procedural") },
    },
  },
}

return courses
