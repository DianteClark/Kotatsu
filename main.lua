-- Kotatsu: a cozy all-in-one game workshop, built on LÖVE.
--
--   love .                       open Kotatsu
--   love . --test                run the test suite and quit
--   love . --example <name>      open a bundled example straight away
--   love . --play                (with --example) start playing it immediately
--   love . --drop <file>         (with --example) act as if <file> was dragged onto the window
--   love . --theme <id>          try a colour theme for this run (kotatsu, matcha, midnight, sakura, paper, contrast)
--   love . --ui-size <n>         try a UI size for this run (1 = normal, 1.5 = half again as big)
--   love . --export-web <example>   make the web version of an example (downloads love.js once) and quit

-- the downloaded app may have an update waiting: start that instead (see boot.lua)
if love.filesystem.load("boot.lua")()() then return end

local ui = require("ui.ui")
local Home = require("app.home")
local Workspace = require("app.workspace")
local projects = require("app.projects")

local app = {}

function app:go_home()
  self.screen = Home.new(self)
end

function app:open_project(p)
  self.screen = Workspace.new(self, p)
  local tour = require("app.tour")
  if tour.wanted() then tour.start(self.screen) end
  love.window.setTitle("Kotatsu · " .. (p.data.name or p.id))
end

local TESTS = {
  "tests/test_preprocess.lua",
  "tests/test_json.lua",
  "tests/test_audio.lua",
  "tests/test_zip.lua",
  "tests/test_export.lua",
  "tests/test_palette.lua",
  "tests/test_events.lua",
  "tests/test_aseprite.lua",
  "tests/test_scripts.lua",
  "tests/test_updater.lua",
  "tests/test_code_tools.lua",
  "tests/test_code_editor.lua",
  "tests/test_player.lua",
  "tests/test_sprite_editor.lua",
  "tests/test_helpers.lua",
  "tests/test_sound.lua",
  "tests/test_history.lua",
  "tests/test_web_export.lua",
  "tests/test_guide.lua",
  "tests/test_comfort.lua",
  "tests/test_collision.lua",
  "tests/test_scenes.lua",
  "tests/test_library.lua",
  "tests/test_kit.lua",
}

local function run_tests()
  local total_fail = 0
  for _, file in ipairs(TESTS) do
    local passed, failed = love.filesystem.load(file)()
    print(("%-24s %d passed, %d failed"):format(file, passed, failed))
    total_fail = total_fail + failed
  end
  love.event.quit(total_fail == 0 and 0 or 1)
end

function love.load(args)
  love.keyboard.setKeyRepeat(true)
  local opts = {}
  for i, a in ipairs(args or {}) do
    if a == "--test" then opts.test = true end
    if a == "--play" then opts.play = true end
    if a == "--example" then opts.example = args[i + 1] end
    if a == "--drop" then opts.drop = args[i + 1] end
    if a == "--theme" then opts.theme = args[i + 1] end
    if a == "--ui-size" then opts.ui_size = tonumber(args[i + 1]) end
    if a == "--readable" then opts.readable = true end
    if a == "--export-web" then opts.export_web = args[i + 1] end
    if a == "--make-thumbs" then opts.make_thumbs = true end
    if a == "--audit" then opts.audit = true end
  end
  if opts.test then return run_tests() end
  if opts.audit then
    -- the clutter checker (see tests/audit.lua)
    require("ui.theme").apply(projects.settings().theme or "kotatsu")
    app:go_home()
    return require("tests.audit")(app)
  end
  if opts.make_thumbs then
    -- (for Kotatsu's makers) pictures for the example cards: run each example for 2.5 s
    local Player = require("runtime.player")
    love.filesystem.createDirectory("example-thumbs")
    for _, ex in ipairs(projects.examples()) do
      local p = projects.from_example(ex.id)
      if p.data.mode == "events" then   -- code-free: write its code from the blocks first
        local events = require("app.events")
        events.save(p.dir, events.load(p.dir))
      end
      local pl = Player.new(p)
      for f = 1, 150 do
        pl.input.fake = { [4] = f >= 20 and f <= 23 }    -- tap Z once (past any title screen)
        pl:tick()
      end
      pl:render()
      pl:screenshot("example-thumbs/" .. ex.id .. ".png", 1)
      pl:stop_audio()
      projects.delete(p.id)
    end
    print("thumbs: " .. love.filesystem.getSaveDirectory() .. "/example-thumbs")
    return love.event.quit()
  end
  if opts.export_web then
    local web = require("app.web_export")
    if not web.ready() then
      local job = web.download()
      local r
      repeat love.timer.sleep(0.2); r = web.poll(job) until r ~= nil
      print("love.js download: " .. tostring(r))
    end
    local dir, zipf = web.build(projects.from_example(opts.export_web))
    print(("web export: %s/%s (and %s)"):format(love.filesystem.getSaveDirectory(), tostring(dir), tostring(zipf)))
    return love.event.quit()
  end
  -- side panels remember how you left them (folded, width, open sections)
  ui.panel_store = {
    get = function(k) local p = projects.settings().panels; return p and p[k] end,
    set = function(k, v) local st = projects.settings(); st.panels = st.panels or {}; st.panels[k] = v; projects.save_settings(st) end,
  }
  require("ui.theme").apply(projects.settings().theme or "kotatsu")
  require("ui.theme").ui_size = opts.ui_size or projects.settings().ui_size or 1
  require("ui.theme").readable = opts.readable or projects.settings().readable or false
  ui.nav.on = projects.settings().keyboard_nav or false
  if opts.theme then require("ui.theme").apply(opts.theme) end
  app:go_home()
  if opts.example then
    local p = projects.from_example(opts.example)
    app:open_project(p)
    if opts.play then app.screen:play() end
    if opts.drop then
      local path = opts.drop
      app.screen:filedropped({ getFilename = function() return path end, open = function() end, close = function() end,
        read = function() local f = assert(io.open(path, "rb")); local d = f:read("*a"); f:close(); return d end })
    end
  end
end

function love.update(dt)
  if app.screen and app.screen.update then app.screen:update(dt) end
  if app.screen and app.screen.kind ~= "home" then require("app.updater").update() end  -- (downloads keep going)
end

function love.draw()
  if not app.screen then return end
  require("ui.theme").apply_ui_size(love.graphics.getDimensions())
  ui.begin_frame()
  love.graphics.push()
  love.graphics.scale(ui.scale)
  app.screen:draw()
  ui.draw_tooltip()
  love.graphics.pop()
  ui.end_frame()
  if app.after_draw then app.after_draw() end
end

function love.keypressed(key, scancode, isrepeat)
  ui.key_event(key, true)
  -- Ctrl+= / Ctrl+- make everything bigger or smaller, anywhere
  if ui.ctrl() and (key == "=" or key == "+" or key == "kp+" or key == "-" or key == "kp-") then
    local theme = require("ui.theme")
    local d = (key == "-" or key == "kp-") and -0.1 or 0.1
    theme.set_ui_size(math.floor((theme.ui_size + d) * 10 + 0.5) / 10)
    return
  end
  -- the shortcuts window (when open) gets every key, so you can pick a new one
  if require("app.shortcuts_dialog").keypressed(key) then return end
  -- keyboard navigation (when it's turned on): Tab moves between buttons, Enter presses
  if ui.nav_key(key) then return end
  -- the screen gets first look (the command palette lives there)
  if app.screen and app.screen.prekey and app.screen:prekey(key) then return end
  if ui.keypressed(key) then return end
  if ui.focus then return end            -- typing in a text box: don't trigger shortcuts
  if app.screen and app.screen.keypressed then app.screen:keypressed(key, isrepeat) end
end

function love.textinput(t)
  if ui.ctrl() then return end      -- Ctrl+1 etc. are shortcuts, not typing
  if ui.nav.swallow then ui.nav.swallow = false; return end   -- (Space pressed a button, it isn't typing)
  if require("app.shortcuts_dialog").open then return end
  if ui.focus then ui.textinput(t)
  elseif app.screen and app.screen.textinput then app.screen:textinput(t) end
end

function love.quit()
  -- never lose work: save everything when the window closes
  if app.screen and app.screen.save_all then app.screen:save_all(true) end
  pcall(require("app.updater").on_quit)     -- Windows: swap in a fresh Kotatsu.exe if one is waiting
end
function love.wheelmoved(dx, dy) ui.on_wheel(dy, dx) end
-- dragging a file onto the window (an .aseprite or .png goes into the sprite sheet)
function love.filedropped(file)
  if app.screen and app.screen.filedropped then app.screen:filedropped(file) end
end
function love.mousepressed(x, y, b) ui.on_mousepressed(x, y, b) end
function love.mousereleased(x, y, b) ui.on_mousereleased(x, y, b) end

function love.keyreleased(key) ui.key_event(key, false) end

function love.focus(f)
  if not f then ui.clear_mods() end
  if app.screen and app.screen.player then app.screen.player.focused = f end
end
