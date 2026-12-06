-- The clutter checker: love . --audit
--
-- Opens every screen of Kotatsu at three window sizes and reports anything untidy:
--   overlap     two buttons/boxes on top of each other, or text running into a button or other text
--   off screen  something sticking out of the window
--   cut         a button too small for its label (shown with "…")
-- The report goes to the console and to audit.txt in the save folder. Exit code 1 if anything was found.
-- With KOTATSU_AUDIT_SHOTS=1 it also saves a picture of every scene in audit-shots/ in the save folder.

local ui = require("ui.ui")
local projects = require("app.projects")

local SIZES = { { 960, 560 }, { 1280, 720 }, { 1920, 1080 } }

-- things that are fine even though they look like problems
local IGNORE = {
  -- (add patterns here, with a reason)
}

local function inter(a, b)
  local w = math.min(a.x1, b.x1) - math.max(a.x0, b.x0)
  local h = math.min(a.y1, b.y1) - math.max(a.y0, b.y0)
  return w, h
end

local function name(e)
  local l = e.label:gsub("\n.*", "")
  if #l > 28 then l = l:sub(1, 26) .. "…" end
  return e.kind .. " '" .. l .. "'"
end

local function check_frame(list, W, H)
  local found = {}
  local function add(msg) found[#found + 1] = msg end
  for i, a in ipairs(list) do
    if not a.clipped then
      local f = a.full
      if f[1] < -1 or f[2] < -1 or f[1] + f[3] > W + 1 or f[2] + f[4] > H + 1 then add("off screen: " .. name(a)) end
    end
    if a.cut then add("cut: " .. name(a)) end
    for j = i + 1, #list do
      local b = list[j]
      local w, h = inter(a, b)
      if w >= 3 and h >= 3 then
        local both_text = a.kind == "text" and b.kind == "text"
        -- text inside a button's own area is that button's label area: only flag real collisions
        if not (both_text and a.label == b.label) then
          add(("overlap: %s × %s"):format(name(a), name(b)))
        end
      end
    end
  end
  return found
end

return function(app)
  local Workspace = require("app.workspace")
  local Home = require("app.home")
  local shortcuts = require("app.shortcuts_dialog")
  -- the mouse stays out of the way (no hover buttons or tooltips)
  love.mouse.getPosition = function() return -500, -500 end
  love.mouse.isDown = function() return false end

  -- a few projects, so the home screen has cards
  for _, ex in ipairs({ "meadow", "shmup", "pixel-pal", "cozy-steam" }) do projects.from_example(ex) end
  local meadow = projects.from_example("meadow")
  local codefree = projects.from_example("coin-meadow-codefree")

  local function ws_for(p) return Workspace.new(app, p) end
  local SCENES = {
    { "home", function() app.screen = Home.new(app) end },
    { "home/new project", function() app.screen = Home.new(app); app.screen.newbox = { text = "" }
      app.screen.new_screen, app.screen.new_colors = 4, "gameboy" end, function() require("ui.ui").focus = nil end },
    { "home/new from a template", function()
      require("app.library").save_template(meadow, "Platformer base")
      app.screen = Home.new(app); app.screen.newbox = { text = "" }; app.screen.new_template = "platformer-base" end,
      function() require("ui.ui").focus = nil end },
    { "home/new, templates listed", function()
      require("app.library").save_template(meadow, "Platformer base")
      app.screen = Home.new(app); app.screen.newbox = { text = "" } end, function() require("ui.ui").focus = nil end },
    { "home/many projects", function()
      for i = 1, 4 do projects.create("Extra project " .. i) end
      app.screen = Home.new(app) end },
    { "home/shortcuts", function() app.screen = Home.new(app); shortcuts.show() end, function() shortcuts.open = false end },
  }
  for _, tab in ipairs({ "code", "sprites", "map", "sfx", "music", "events" }) do
    SCENES[#SCENES + 1] = { "project/" .. tab, function() app.screen = ws_for(meadow); app.screen:set_tab(tab) end }
    SCENES[#SCENES + 1] = { "project/" .. tab .. "+guide", function()
      app.screen = ws_for(meadow); app.screen:set_tab(tab); app.screen.show_guide = true end }
    SCENES[#SCENES + 1] = { "project/" .. tab .. "+play beside", function()
      app.screen = ws_for(meadow); app.screen:set_tab(tab); app.screen:play("beside") end,
      function() app.screen:stop() end }
  end
  love.filesystem.write(meadow.dir .. "/notes.json", '{"notes":[{"text":"make the second level harder, and add a boss at the end with three hit points","done":false},{"text":"fix the jump","done":true}]}')
  for _, page in ipairs({ "read", "lessons", "jam", "notes" }) do
    SCENES[#SCENES + 1] = { "guide/" .. page, function()
      app.screen = ws_for(meadow); app.screen.show_guide = true; app.screen.guide.page = page end }
  end
  SCENES[#SCENES + 1] = { "guide/learn in a lesson", function()
    local p = require("app.lessons").start("waves")
    app.screen = ws_for(p); app.screen.show_guide = true; app.screen.guide.page = "lessons" end }
  SCENES[#SCENES + 1] = { "guide/run example", function()
    app.screen = ws_for(meadow); app.screen.show_guide = true
    local run = require("app.guide_run")
    for _, c in ipairs(require("app.guide").chapters()) do
      for _, b in ipairs(c.blocks) do
        if b.kind == "code" and b.lang == "lua" and run.runnable(b.text) and b.text:find("circfill") then
          app.screen.guide:open_chapter(c)
          app.screen.guide:run_example(b.text)
          return
        end
      end
    end
  end, function() app.screen.guide:stop_example() end }
  SCENES[#SCENES + 1] = { "guide/chapter", function()
    app.screen = ws_for(meadow); app.screen.show_guide = true
    app.screen.guide:open_chapter(require("app.guide").chapters()[3]) end }
  SCENES[#SCENES + 1] = { "map/collision", function()
    app.screen = ws_for(meadow); app.screen:set_tab("map"); app.screen.map.layer = "coll"
    app.screen.map.coll_note = "12 cells made solid" end }
  SCENES[#SCENES + 1] = { "map/scenes and doors", function()
    require("runtime.assets").save_map(meadow.dir, require("runtime.assets").new_map(20, 12), "secret_cave")
    app.screen = ws_for(meadow); app.screen:set_tab("map")
    local m = app.screen.map
    m.tool, m.object_to = "object", "secret_cave"
    m.object_kind.text = "door" end }
  SCENES[#SCENES + 1] = { "codefree/events", function() app.screen = ws_for(codefree); app.screen:set_tab("events") end }
  for _, page in ipairs({ "game", "budget", "share", "safety" }) do
    SCENES[#SCENES + 1] = { "settings/" .. page, function() app.screen = ws_for(meadow); app.screen.settings = true
      app.screen.settings_page = page; app.screen.budget_info = app.screen:budget() end }
  end
  SCENES[#SCENES + 1] = { "project/time machine", function() app.screen = ws_for(meadow); app.screen:save_all(true)
    app.screen:open_time_machine() end }
  SCENES[#SCENES + 1] = { "project/bring in scripts", function()
    app.screen = ws_for(meadow); app.screen:open_importer()
    local im = app.screen.importer
    im.pick = im.list[1]
    if im.pick then im.ticks[im.pick.paths[1]] = true end
  end }
  SCENES[#SCENES + 1] = { "project/snippets", function()
    require("app.snippets").save("audit_snippet", "-- a test\nx = 1")
    app.screen = ws_for(meadow); app.screen:open_snippets(); app.screen.snips.sel = "audit_snippet" end }
  SCENES[#SCENES + 1] = { "project/save snippet", function()
    app.screen = ws_for(meadow); app.screen:open_snippets("function wobble(t)\n  return sin(t)\nend") end,
    function() require("ui.ui").focus = nil end }
  local LW = require("app.library_window")
  SCENES[#SCENES + 1] = { "library/sprites", function()
    require("app.library").rename(meadow, "sprites", 1, "hero_walk_right_long_name")
    app.screen = ws_for(meadow); LW.open(app.screen); app.screen.lib.sel = 1 end }
  SCENES[#SCENES + 1] = { "library/making a pack", function()
    app.screen = ws_for(meadow); LW.open(app.screen); app.screen.lib.pick = { sprites = { [1] = true }, sfx = {}, music = {} }
    app.screen.lib.sel = 5 end }
  SCENES[#SCENES + 1] = { "library/songs", function()
    app.screen = ws_for(meadow); LW.open(app.screen, "music"); app.screen.lib.sel = 0 end }
  SCENES[#SCENES + 1] = { "library/text", function()
    love.filesystem.write(meadow.dir .. "/text.csv", "key,en,fr,es\nhello,\"Hello, {1}!\",Bonjour {1} !,Hola {1}\nquit,Quit,Quitter,Salir\n" ..
      "a_very_long_key_name_for_testing,A very long line of text that will not fit the column,,\n")
    app.screen = ws_for(meadow); LW.open(app.screen, "text") end }
  SCENES[#SCENES + 1] = { "library/packs", function()
    require("app.library").save_pack(meadow, { sprites = { 1, 5 } }, "Audit pack")
    app.screen = ws_for(meadow); LW.open(app.screen, "packs") end }
  SCENES[#SCENES + 1] = { "library/templates", function()
    require("app.library").save_template(meadow, "Audit template")
    app.screen = ws_for(meadow); LW.open(app.screen, "templates") end }
  SCENES[#SCENES + 1] = { "project/palette", function() app.screen = ws_for(meadow); app.screen.palette:show() end,
    function() app.screen.palette:close() end }
  SCENES[#SCENES + 1] = { "project/play with speed and variables", function()
    app.screen = ws_for(meadow); app.screen.show_speed, app.screen.show_vars = true, true; app.screen:play("full")
    for _ = 1, 30 do app.screen.player:tick() end end, function() app.screen:stop(); app.screen.show_speed = false end }
  SCENES[#SCENES + 1] = { "project/beside with speed", function()
    app.screen = ws_for(meadow); app.screen.show_speed = true; app.screen:play("beside")
    for _ = 1, 30 do app.screen.player:tick() end end, function() app.screen:stop(); app.screen.show_speed = false end }
  SCENES[#SCENES + 1] = { "project/game error", function()
    app.screen = ws_for(meadow); app.screen:play("full")
    app.screen.player.error = { message = "attempt to index a nil value (global 'boss')", line = 12, file = "main.lua", where = {} } end,
    function() app.screen:stop() end }
  for step = 1, 6 do
    SCENES[#SCENES + 1] = { "tour/step " .. step, function()
      app.screen = ws_for(meadow); app.screen.tour = { step = step } end, function() app.screen.tour = nil end }
  end
  SCENES[#SCENES + 1] = { "project/play", function() app.screen = ws_for(meadow); app.screen:play("full") end,
    function() app.screen:stop() end }

  local shots = os.getenv("KOTATSU_AUDIT_SHOTS") and "audit-shots" or nil
  if shots then love.filesystem.createDirectory(shots) end
  local shot_name
  local report, total = {}, 0
  local seen = {}
  local co = coroutine.create(function()
    for _, size in ipairs(SIZES) do
      love.window.setMode(size[1], size[2], { resizable = true, minwidth = 960, minheight = 560 })
      coroutine.yield()
      for _, sc in ipairs(SCENES) do
        sc[2]()
        -- draw a few frames (some panels lay themselves out on the first one)
        for _ = 1, 3 do coroutine.yield() end
        ui.audit = {}
        shot_name = ("%s/%dx%d-%s.png"):format(shots or "", size[1], size[2], sc[1]:gsub("[^%w]+", "-"))
        coroutine.yield("measure")
        local W, H = ui.width(), ui.height()
        for _, msg in ipairs(check_frame(ui.audit, W, H)) do
          local skip = false
          for _, pat in ipairs(IGNORE) do if msg:find(pat) then skip = true end end
          local key = sc[1] .. "|" .. msg
          if not skip and not seen[key] then
            seen[key] = true
            total = total + 1
            report[#report + 1] = ("[%dx%d] %s: %s"):format(size[1], size[2], sc[1], msg)
          end
        end
        ui.audit = nil
        if sc[3] then sc[3]() end
      end
    end
  end)

  local measuring = false
  function love.update(dt)
    if app.screen and app.screen.update then app.screen:update(dt) end
    if coroutine.status(co) == "dead" then
      table.insert(report, 1, ("clutter check: %d thing(s) to tidy"):format(total))
      local text = table.concat(report, "\n")
      print(text)
      love.filesystem.write("audit.txt", text)
      love.event.quit(total == 0 and 0 or 1)
      return
    end
    if not measuring then
      local ok, r = coroutine.resume(co)
      if not ok then print("audit error: " .. tostring(r)); love.event.quit(2) end
      measuring = r == "measure"
    end
  end
  app.after_draw = function()
    if measuring then
      measuring = false
      if shots then
        local file = shot_name
        love.graphics.captureScreenshot(function(img) img:encode("png", file) end)
      end
      local ok, r = coroutine.resume(co)   -- (checks this frame, then sets up the next scene)
      if not ok then print("audit error: " .. tostring(r)); love.event.quit(2) end
      measuring = r == "measure"
    end
  end
end
