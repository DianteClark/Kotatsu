-- The workspace: one tab per area of a project, plus Play / Stop.
--
-- Ctrl+S saves everything. Pressing Play (or F5) saves first, then runs the game.
-- Ctrl+1..6 switch tabs. Esc stops the game. Ctrl+Shift+P opens the command palette. F1 opens the guide.

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")
local pre = require("runtime.preprocess")
local Player = require("runtime.player")
local CodeEditor = require("app.editors.code")
local SpriteEditor = require("app.editors.sprite")
local MapEditor = require("app.editors.map")
local SfxEditor = require("app.editors.sfx")
local MusicEditor = require("app.editors.music")
local export = require("app.export")
local EventsEditor = require("app.editors.events")
local events = require("app.events")
local palette = require("app.palette")
local Files = require("app.editors.files")
local code_tools = require("app.code_tools")
local recipes = require("app.recipes")
local DOCS = require("app.api_docs")
local history = require("app.history")
local web_export = require("app.web_export")
local GuidePanel = require("app.guide_panel")
local LibraryWindow = require("app.library_window")
local tour = require("app.tour")
local snippets = require("app.snippets")
local keys = require("app.keys")
local shortcuts = require("app.shortcuts_dialog")
local scripts = require("app.scripts")

local Workspace = {}
Workspace.__index = Workspace

local TABS = {
  { id = "code", label = "Code" },
  { id = "sprites", label = "Sprites" },
  { id = "map", label = "Map" },
  { id = "sfx", label = "SFX" },
  { id = "music", label = "Music" },
  { id = "events", label = "Events" },
}

local COMING = {
  music = { "Music", "Milestone 4", "A piano roll: arrange short patterns into songs." },
}

local TOP, STATUS = 48, 28
local EDITOR_MIN = 560   -- every editor works at this width (and is checked at it by the clutter checker)

function Workspace.new(app, project)
  local self = setmetatable({ app = app, project = project, tab = "code" }, Workspace)
  require("runtime.palette").apply(project.data.colors)   -- the project's own colours, if it has them
  self.toast, self.toast_t = nil, 0
  -- the guide on the right (F1). Lessons open with it showing.
  self.guide = GuidePanel.new(self)
  self.show_guide = project.data.lesson ~= nil
  self.guide_w = { w = 420 }
  self.check_t = 0
  if project.data.mode == "events" then
    -- code-free projects: make sure main.lua matches the rules
    events.save(project.dir, events.load(project.dir))
  end
  -- every script gets its own editor (made when you first open it); self.code is the one on screen
  self.editors = {}
  self.show_files = true
  self.files_w = { w = Files.WIDTH }
  self.files = Files.new(project.dir, {
    before = function() self:save_all(true) end,
    open = function(path) self:open_script(path) end,
    moved = function(moved) self:scripts_moved(moved) end,
    removed = function(list) self:scripts_removed(list) end,
    is_dirty = function(path) return self.editors[path] and self.editors[path].dirty end,
    say = function(msg) self:say(msg) end,
    import = function() self:open_importer() end,
    snippets = function() self:open_snippets() end,
  })
  self:open_script("main.lua")
  self.sprites = SpriteEditor.new(project)
  self.map = MapEditor.new(project)
  self.sfx = SfxEditor.new(project)
  self.music = MusicEditor.new(project)
  self.events = EventsEditor.new(project, function() self.editors["main.lua"]:load() end)
  self.token_cache = {}
  self:count_tokens()
  self.palette = palette.new(function() return self:commands() end, function() return self.code end,
    function(q) return self:search_commands(q) end)
  return self
end

-- scripts ------------------------------------------------------------------------------
function Workspace:open_script(path, line)
  if not self.editors[path] then
    if not love.filesystem.getInfo(self.project.dir .. "/" .. path) then self:say("Can't find " .. path); return end
    local ed = CodeEditor.new(self.project.dir .. "/" .. path)
    ed.name = path
    ed.on_goto = function(word) self:goto_definition(word) end
    ed.on_save_snippet = function(code) self:open_snippets(code) end
    self.editors[path] = ed
  end
  -- remember it as an open tab
  self.open_tabs = self.open_tabs or {}
  local found = false
  for _, p in ipairs(self.open_tabs) do if p == path then found = true end end
  if not found then table.insert(self.open_tabs, path) end
  self.code = self.editors[path]
  self.files.sel = path
  if self.tab ~= "code" then self:set_tab("code") end
  if line then self.code:goto_line(line) end
end

-- every script's lines: open editors (with unsaved changes) or straight from disk
function Workspace:all_script_lines()
  local out = {}
  for _, p in ipairs(scripts.paths(self.project.dir)) do
    if self.editors[p] then out[p] = self.editors[p].lines
    else
      local t = {}
      for l in ((love.filesystem.read(self.project.dir .. "/" .. p) or "") .. "\n"):gmatch("(.-)\n") do t[#t + 1] = l end
      out[p] = t
    end
  end
  return out
end

-- Ctrl+click / F12 on a name: open the script where it's made
function Workspace:goto_definition(word)
  local path, line = code_tools.find_definition(self:all_script_lines(), word)
  if path then
    self:open_script(path, line)
  elseif DOCS[word] then
    self:say(word .. " is one of Kotatsu's own commands: " .. DOCS[word][2])
  else
    self:say("Couldn't find where " .. word .. " is made")
  end
end

-- close a script's tab (it's saved first; the script itself stays)
function Workspace:close_tab(path)
  if self.editors[path] then self.editors[path]:save() end
  for i, p in ipairs(self.open_tabs) do
    if p == path then
      table.remove(self.open_tabs, i)
      if self.code.name == path then
        self:open_script(self.open_tabs[math.max(1, i - 1)] or "main.lua")
      end
      return
    end
  end
end

-- the row of open scripts above the code
function Workspace:draw_script_tabs(x, y, w)
  local f = theme.font("sans", 13)
  ui.rect("panel", x, y, w, 30)
  ui.rect("line", x, y + 29, w, 1)
  local tx = x
  for _, p in ipairs(self.open_tabs) do
    local ed = self.editors[p]
    local name = p:match("[^/]+$")
    local tw = math.min(180, f:getWidth(name) + 46)
    if tx + tw > x + w then break end
    local active = self.code.name == p
    if active then ui.rect("bg", tx, y, tw, 30); ui.rect("accent", tx, y, tw, 2) end
    ui.text(theme.fit(name, f, tw - 40), tx + 12, y + 7, active and "text" or "dim", f)
    ui.tip(p, tx, y, tw - 24, 30)
    if ui.clicked(tx, y, tw - 24, 30) then self:open_script(p) end
    if p ~= "main.lua" then
      if ui.button("x", tx + tw - 26, y + 5, 20, 20, { style = "ghost", font = theme.font("sans", 11),
          tip = "Close this tab (the script stays)" }) then
        self:close_tab(p)
        return
      end
    end
    if ed and ed.dirty then theme.set("accent"); love.graphics.circle("fill", tx + tw - 16, y + 15, 3) end
    ui.rect("line", tx + tw - 1, y + 6, 1, 18)
    tx = tx + tw
  end
end

function Workspace:scripts_moved(moved)
  for from, to in pairs(moved) do
    local ed = self.editors[from]
    if ed then
      self.editors[from] = nil
      self.editors[to] = ed
      for i, t in ipairs(self.open_tabs or {}) do if t == from then self.open_tabs[i] = to end end
      ed.path, ed.name = self.project.dir .. "/" .. to, to
      ed:load()
    end
    self.token_cache[from] = nil
  end
  self:count_tokens()
end

function Workspace:scripts_removed(list)
  for _, p in ipairs(list) do
    if self.editors[p] == self.code then self.code = nil end
    self.editors[p] = nil
    self.token_cache[p] = nil
    for i = #(self.open_tabs or {}), 1, -1 do if self.open_tabs[i] == p then table.remove(self.open_tabs, i) end end
  end
  if not self.code then self:open_script("main.lua") end
  self:count_tokens()
end

-- tokens across every script (the code limit counts them all, like PICO-8's tabs)
function Workspace:count_tokens()
  local total, chars = 0, 0
  for _, p in ipairs(scripts.paths(self.project.dir)) do
    local ed = self.editors[p]
    local c = self.token_cache[p]
    if ed and (ed.dirty or not c or c.version ~= ed) then
      local text = ed:text()
      c = { tokens = pre.count_tokens(text), chars = #text, version = ed.dirty and {} or ed }
    elseif not c then
      local text = love.filesystem.read(self.project.dir .. "/" .. p) or ""
      c = { tokens = pre.count_tokens(text), chars = #text }
    end
    self.token_cache[p] = c
    total, chars = total + c.tokens, chars + c.chars
  end
  self.tokens, self.code_chars = total, chars
  return total
end

-- press a shortcut for an editor, as if the keys were held down (lets the palette reuse every shortcut)
function Workspace:press(tab, key, mods)
  if tab and self.tab ~= tab then self:set_tab(tab) end
  local saved = ui.mods
  ui.mods = {}
  for _, m in ipairs(mods or {}) do ui.mods[m] = true end
  local ed = self:editor()
  if ed and ed.keypressed then ed:keypressed(key) end
  ui.mods = saved
end

local function ws_links(ws) return ws.project.data.art_links or {} end

-- "#text" in the palette: every line in every script with that text
function Workspace:search_commands(q)
  local out = {}
  for _, r in ipairs(code_tools.search(self:all_script_lines(), q, 100)) do
    out[#out + 1] = { label = r.text, hint = r.path .. ":" .. r.line,
                      run = function(ws) ws:open_script(r.path, r.line) end }
  end
  return out
end

-- every command the palette can run
function Workspace:commands()
  local list = {}
  local function add(label, hint, run) list[#list + 1] = { label = label, hint = hint, run = run } end
  local function key(tab, label, hint, k, mods)
    add(label, hint, function(ws) ws:press(tab, k, mods) end)
  end
  -- each tab's own commands; the tab you're on comes first, the rest still work (they switch tab)
  local per_tab = {}
  per_tab.code = function()
    key("code", "Find in code", "Ctrl+F", "f", { "lctrl" })
    key("code", "Find next", "F3", "f3")
    key("code", "Comment / uncomment line", "Ctrl+/", "/", { "lctrl" })
    key("code", "Duplicate line", "Ctrl+D", "d", { "lctrl" })
    key("code", "Select all code", "Ctrl+A", "a", { "lctrl" })
    add("Go to line...", ":", function(ws) ws:set_tab("code"); ws.palette:show(":") end)
    add("New script", "", function(ws) ws:set_tab("code"); ws.show_files = true; ws.files:start("file") end)
    add("New folder", "", function(ws) ws:set_tab("code"); ws.show_files = true; ws.files:start("folder") end)
    add("Show / hide script list", keys.label_for("scripts"), function(ws) ws:set_tab("code"); ws.show_files = not ws.show_files end)
    for _, path in ipairs(scripts.paths(self.project.dir)) do
      add("Open " .. path, "script", function(ws) ws:open_script(path) end)
    end
    add("Go to function...", "@", function(ws) ws:set_tab("code"); ws.palette:show("@") end)
    add("Search all scripts...", "#", function(ws) ws:set_tab("code"); ws.palette:show("#") end)
    key("code", "Find and replace", "Ctrl+H", "h", { "lctrl" })
    add("Explain this line", "right-click", function(ws)
      ws:set_tab("code")
      local c = ws.code
      c.explain = { line = c.cy, text = code_tools.explain(c.lines[c.cy]), x = 400, y = 200 }
    end)
    add("Go to definition", "F12 / Ctrl+click", function(ws) ws:press("code", "f12") end)
    add("Snippets (yours and Kotatsu's recipes)", "", function(ws) ws:open_snippets() end)
    add("Save selection as a snippet", "", function(ws)
      ws:set_tab("code")
      if not ws.code:has_selection() then ws:say("Select some code first"); return end
      ws:open_snippets(ws.code:selected_text())
    end)
    for _, sn in ipairs(snippets.list()) do
      add("Snippet: " .. sn.name, "insert", function(ws) ws:put_code(sn.code, sn.name) end)
    end
    for _, r in ipairs(recipes) do
      add("Recipe: " .. r.name, "insert", function(ws)
        ws:set_tab("code")
        if ws.code.readonly then ws:say("This script is read-only (code-free mode)"); return end
        ws.code:insert_block(r.code)
        ws:say("Added \"" .. r.name .. "\": " .. r.about)
      end)
    end
  end
  per_tab.sprites = function()
    for _, t in ipairs({ { "Pencil", "b" }, { "Eraser", "e" }, { "Fill", "g" }, { "Line", "l" }, { "Rectangle", "r" },
                         { "Circle", "o" }, { "Colour picker", "i" } }) do
      key("sprites", "Sprite tool: " .. t[1], t[2]:upper(), t[2])
    end
    key("sprites", "Flip sprite left-right", "H", "h")
    key("sprites", "Flip sprite up-down", "V", "v")
    key("sprites", "Previous sprite", "[", "[")
    key("sprites", "Next sprite", "]", "]")
    key("sprites", "Copy sprite", "Ctrl+C", "c", { "lctrl" })
    key("sprites", "Paste sprite", "Ctrl+V", "v", { "lctrl" })
    add("Import Aseprite / PNG file", "drag it in", function(ws)
      ws:set_tab("sprites")
      ws:say("Drag an .aseprite or .png file onto this window. It goes in at the selected sprite.")
    end)
    for i, l in ipairs(ws_links(self)) do
      local name = l.path:match("[^/\\]+$")
      add("Re-import " .. name, "sprite " .. l.at, function(ws)
        l.hash = nil; ws:set_tab("sprites"); ws:check_art_links()
      end)
      add("Stop watching " .. name, "", function(ws)
        table.remove(ws.project.data.art_links, i); projects.save_data(ws.project); ws:say("Unlinked " .. name)
      end)
    end
  end
  per_tab.map = function()
    for _, t in ipairs({ { "Brush", "b" }, { "Eraser", "e" }, { "Fill", "g" }, { "Rectangle", "r" }, { "Terrain", "t" },
                         { "Object", "j" } }) do
      key("map", "Map tool: " .. t[1], t[2]:upper(), t[2])
    end
    key("map", "Show / hide map grid", "Tab", "tab")
  end
  per_tab.sfx = function()
    key("sfx", "Play sound", "Space", "space")
    key("sfx", "Previous sound", "[", "[")
    key("sfx", "Next sound", "]", "]")
    key("sfx", "Copy sound", "Ctrl+C", "c", { "lctrl" })
    key("sfx", "Paste sound", "Ctrl+V", "v", { "lctrl" })
    add("Save this sound as a .wav file", "", function(ws) ws:save_wav("sfx") end)
  end
  per_tab.music = function()
    key("music", "Play / stop music", "Space", "space")
    key("music", "Copy pattern", "Ctrl+C", "c", { "lctrl" })
    key("music", "Paste pattern", "Ctrl+V", "v", { "lctrl" })
    add("Save the song as a .wav file", "", function(ws) ws:save_wav("song") end)
    add("Save this pattern as a .wav file", "", function(ws) ws:save_wav("pattern") end)
  end
  if per_tab[self.tab] then per_tab[self.tab]() end
  if self.tab ~= "events" then
    key(self.tab, "Undo", "Ctrl+Z", "z", { "lctrl" })
    key(self.tab, "Redo", "Ctrl+Y", "y", { "lctrl" })
  end
  -- everywhere
  add("Play game", keys.label_for("play"), function(ws) ws:play("full") end)
  add("Play beside the editors", keys.label_for("play_beside"), function(ws) ws:play("beside") end)
  add("Open captures folder (screenshots, GIFs)", "", function(ws)
    love.filesystem.createDirectory("recordings"); love.filesystem.createDirectory("screenshots")
    projects.open_in_os(love.filesystem.getSaveDirectory() .. "/" .. (ws.last_capture and ws.last_capture:match("^[^/]+") or "recordings"))
  end)
  add("Save everything", keys.label_for("save"), function(ws) ws:save_all() end)
  add("Keyboard shortcuts (change them)", "", function() shortcuts.show() end)
  add("Take the tour (the main parts of Kotatsu)", "", function(ws) tour.start(ws) end)
  add(ui.nav.on and "Keyboard navigation: turn off" or "Keyboard navigation: turn on (Tab between buttons)", "", function()
    ui.nav.on = not ui.nav.on
    local st = projects.settings()
    st.keyboard_nav = ui.nav.on
    projects.save_settings(st)
  end)
  add("Library (sprites, sounds, songs, text, packs)", keys.label_for("library"), function(ws) LibraryWindow.open(ws) end)
  add("Guide: notes for this project", "", function(ws) ws.show_guide = true; ws.guide.page = "notes" end)
  add(theme.readable and "Readable text: turn off" or "Readable text: turn on (easier letters)", "", function()
    theme.set_readable(not theme.readable)
  end)
  for i, t in ipairs(TABS) do
    add("Go to " .. t.label, "Ctrl+" .. i, function(ws) ws:set_tab(t.id) end)
  end
  add("Open settings", "", function(ws) ws.settings = true; ws.budget_info = ws:budget() end)
  add("Time machine (go back to an earlier version)", "", function(ws) ws:open_time_machine() end)
  add("Guide: read and search", keys.label_for("guide"), function(ws) ws.show_guide = true; ws.guide.page = "read" end)
  add("Guide: lessons", "", function(ws) ws.show_guide = true; ws.guide.page = "lessons" end)
  add("Guide: a jam idea", "", function(ws) ws.show_guide = true; ws.guide.page = "jam" end)
  add("Export for the web (itch.io)", "", function(ws) ws:export_web() end)
  add("Save project as .zip", "", function(ws)
    ws:save_all(true)
    local ok, path = pcall(history.export_zip, ws.project)
    ws:say(ok and ("Saved " .. path) or ("Couldn't: " .. tostring(path)))
  end)
  add("Export .love file", "", function(ws)
    ws:save_all(true)
    local ok, path = pcall(export.love_file, ws.project)
    ws:say(ok and ("Exported " .. path) or ("Export failed: " .. tostring(path)))
  end)
  if export.windows_available() then
    add("Export Windows app", "", function(ws)
      ws:save_all(true)
      local ok, dir = pcall(export.windows_app, ws.project)
      ws:say(ok and ("Exported " .. dir) or ("Export failed: " .. tostring(dir)))
    end)
  end
  add("Toggle code limit", "", function(ws)
    local d = ws.project.data
    d.limits = d.limits or { enabled = false, tokens = 8192 }
    d.limits.enabled = not d.limits.enabled
    projects.save_data(ws.project)
    ws:say(d.limits.enabled and ("Code limit on: " .. d.limits.tokens .. " tokens") or "Code limit off")
  end)
  add("Open project folder", "", function(ws) projects.open_in_os(love.filesystem.getSaveDirectory() .. "/" .. ws.project.dir) end)
  add("Back to home screen", "", function(ws) ws:save_all(true); ws.app:go_home() end)
  add("UI bigger", "Ctrl+=", function() theme.set_ui_size(math.floor((theme.ui_size + 0.1) * 10 + 0.5) / 10) end)
  add("UI smaller", "Ctrl+-", function() theme.set_ui_size(math.floor((theme.ui_size - 0.1) * 10 + 0.5) / 10) end)
  add("UI normal size", "", function() theme.set_ui_size(1) end)
  for _, t in ipairs(theme.THEMES) do
    add("Theme: " .. t.name, theme.current == t.id and "now" or "", function() theme.choose(t.id) end)
  end
  for _, t in ipairs(TABS) do
    if t.id ~= self.tab and per_tab[t.id] then per_tab[t.id]() end
  end
  return list
end

-- art files dropped on the window go into the sprite sheet, and stay linked:
-- save the file again in Aseprite and Kotatsu picks up the change by itself
local ART = { aseprite = true, ase = true, png = true }
local SOUND = { wav = true, ogg = true, mp3 = true, flac = true }

function Workspace:link_art(path, at, bytes)
  local d = self.project.data
  d.art_links = d.art_links or {}
  local hash = love.data.encode("string", "hex", love.data.hash("md5", bytes))
  for _, l in ipairs(d.art_links) do
    if l.path == path then l.at, l.hash = at, hash; projects.save_data(self.project); return end
  end
  table.insert(d.art_links, { path = path, at = at, hash = hash })
  projects.save_data(self.project)
end

function Workspace:filedropped(file)
  local path = file:getFilename()
  local ext = (path:match("%.(%w+)$") or ""):lower()
  if ext == "zip" then
    -- someone's project: it becomes a new project (find it on the home screen)
    file:open("r")
    local bytes = file:read()
    file:close()
    local p, why = history.import_zip(bytes, path:match("[^/\\]+$"))
    self:say(p and ("Added the project \"" .. (p.data.name or p.id) .. "\": it's on the home screen") or ("Couldn't open it: " .. why))
    return
  end
  if ext == "kpack" then
    -- an asset pack: kept in the packs folder, and the Library opens on it
    file:open("r")
    local bytes = file:read()
    file:close()
    local name = (path:match("([^/\\]+)%.kpack$") or "pack"):gsub("[^%w_%-]", "-")
    love.filesystem.createDirectory("packs")
    love.filesystem.write("packs/" .. name .. ".kpack", bytes)
    LibraryWindow.open(self, "packs")
    self:say("Got the pack \"" .. name .. "\": press Add to this project to use it")
    return
  end
  if SOUND[ext] then
    -- a sound file: copied into sounds/, played in games with sound("name")
    file:open("r")
    local bytes = file:read()
    file:close()
    local name = (path:match("([^/\\]+)%.%w+$") or "sound"):gsub("[^%w_%-]", "_")
    love.filesystem.createDirectory(self.project.dir .. "/sounds")
    love.filesystem.write(self.project.dir .. "/sounds/" .. name .. "." .. ext, bytes)
    if self.tab ~= "sfx" then self:set_tab("sfx") end
    self:say(('Added %s.%s. In your game: sound("%s")'):format(name, ext, name))
    return
  end
  if not ART[ext] then self:say("Kotatsu can import .aseprite, .ase and .png pictures, and .wav, .ogg, .mp3 sounds"); return end
  if self.player then self:stop() end
  file:open("r")
  local bytes = file:read()
  file:close()
  if self.tab ~= "sprites" then self:set_tab("sprites") end
  local msg, info = self.sprites:import_art(bytes, path)
  if not msg then self:say(info); return end
  self:link_art(path, info.at, bytes)
  self:say(msg)
end

-- look for linked art files that changed (called every second or so while the Sprites tab is open)
function Workspace:check_art_links()
  for _, l in ipairs(self.project.data.art_links or {}) do
    local f = io.open(l.path, "rb")
    if f then
      local bytes = f:read("*a")
      f:close()
      local hash = love.data.encode("string", "hex", love.data.hash("md5", bytes))
      if hash ~= l.hash then
        local name = l.path:match("[^/\\]+$")
        local msg = self.sprites:import_art(bytes, l.path, { at = l.at })
        l.hash = hash
        projects.save_data(self.project)
        self:say(msg and ("Updated from " .. name) or ("Couldn't update from " .. name))
      end
    end
  end
end

-- runs before text boxes see the key
function Workspace:prekey(key)
  if keys.is("palette", key) then
    if self.palette.open then self.palette:close() else self:stop(); self.settings = false; self.palette:show() end
    return true
  end
  if self.palette.open then return self.palette:keypressed(key, self) end
  return false
end

function Workspace:editor()
  if self.tab == "code" then return self.code end
  if self.tab == "sprites" then return self.sprites end
  if self.tab == "map" then return self.map end
  if self.tab == "sfx" then return self.sfx end
  if self.tab == "music" then return self.music end
  if self.tab == "events" then return self.events end
end

function Workspace:dirty()
  for _, ed in pairs(self.editors) do if ed.dirty then return true end end
  return self.sprites.dirty or self.map.dirty or self.sfx.dirty or self.music.dirty or self.events.dirty
end

function Workspace:save_all(quiet)
  local any = false
  for _, ed in pairs(self.editors) do any = ed:save() or any end
  any = self.sprites:save() or any
  any = self.map:save() or any
  any = self.sfx:save() or any
  any = self.music:save() or any
  any = self.events:save() or any
  if any and not quiet then self:say("Saved") end
  -- the time machine keeps a copy (Ctrl+S: at most every 30 s; saving by itself: every 5 minutes)
  if any then pcall(history.snapshot, self.project, quiet and "auto" or "saved", quiet and history.AUTO_GAP or 30) end
  if any and self.player and self.play_mode == "beside" and not quiet then
    if self.player:reload_code() then self:say("Saved, and your running game picked up the new code") end
  end
end

-- keep a game that's running beside the editors up to date with what you change
function Workspace:live_sync(dt)
  local p = self.player
  self.sync_t = (self.sync_t or 0) + dt
  if self.sync_t < 0.2 then return end
  self.sync_t = 0
  -- sprites: copy the editor's pixels into the game's sheet (cheap), flags and animations too
  if p.sheet:getWidth() == self.sprites.data:getWidth() and p.sheet:getHeight() == self.sprites.data:getHeight() then
    p.sheet:replacePixels(self.sprites.data)
  end
  p.flags, p.anims = self.sprites.flags, self.sprites.anims
  -- map: a fresh copy whenever it changes (the game may change its own copy with mset)
  local m = self.map
  if p.scene and p.scene ~= m.scene then return end     -- (the game is in another scene than the one being edited)
  if m.version ~= self.map_version or (self.tab == "map" and ui.down) then
    self.map_version = m.version
    local copy = { width = m.map.width, height = m.map.height, layers = {}, objects = m.map.objects, terrains = m.map.terrains,
                   collision = {} }
    for k, v in ipairs(m.map.collision or {}) do copy.collision[k] = v end
    for i, l in ipairs(m.map.layers) do
      local t = {}
      for k = 1, #l.tiles do t[k] = l.tiles[k] end
      copy.layers[i] = { name = l.name, tiles = t }
    end
    p.map = copy
    if p.maps then p.maps[p.scene or "main"] = copy end
  end
end

-- recording a GIF of the game: every 3rd frame (20 a second), up to 15 seconds, saved in recordings/
function Workspace:start_recording()
  if not self.player then return end
  self.recording = { frames = {}, last = self.player.frame }
  self:say("Recording a GIF... (" .. keys.label_for("record") .. " or the button again to stop)")
end

function Workspace:stop_recording()
  local r = self.recording
  self.recording = nil
  if not r or #r.frames == 0 then return end
  love.filesystem.createDirectory("recordings")
  local name = ("recordings/%s-%s.gif"):format(self.project.id, os.date("%Y%m%d-%H%M%S"))
  local frames_in, results = love.thread.newChannel(), love.thread.newChannel()
  local th = love.thread.newThread([[
    local frames_in, results, w, h, pal = ...
    require("love.filesystem")
    local gif = require("lib.gif")
    local frames = {}
    while true do
      local f = frames_in:demand()
      if f == "END" then break end
      frames[#frames + 1] = f
    end
    local data = gif.encode(frames, w, h, pal, 5, 2, function(p) results:push(p) end)
    results:push({ done = true, data = data })
  ]])
  th:start(frames_in, results, self.player and self.player.W or r.w, self.player and self.player.H or r.h, r.pal)
  for _, f in ipairs(r.frames) do frames_in:push(f) end
  frames_in:push("END")
  self.gif_job = { thread = th, results = results, name = name, progress = 0 }
end

function Workspace:update_gif_job()
  local j = self.gif_job
  if not j then return end
  while true do
    local msg = j.results:pop()
    if msg == nil then break end
    if type(msg) == "number" then j.progress = msg
    elseif type(msg) == "table" and msg.done then
      love.filesystem.write(j.name, msg.data)
      self.gif_job = nil
      self.last_capture = j.name
      self:say(("GIF saved: %s (%d KB). \"Open captures folder\" in the command palette."):format(j.name, #msg.data / 1024))
      return
    end
  end
  local err = j.thread:getError()
  if err then self.gif_job = nil; self:say("Couldn't make the GIF: " .. err) end
end

function Workspace:screenshot()
  if not self.player then return end
  love.filesystem.createDirectory("screenshots")
  local name = ("screenshots/%s-%s.png"):format(self.project.id, os.date("%Y%m%d-%H%M%S"))
  self.player:screenshot(name, 3)
  self.last_capture = name
  self:say("Screenshot saved: " .. name)
end

function Workspace:set_tab(id)
  if self.tab == "music" and id ~= "music" then self.music:stop() end
  if id == "events" then self.events:refresh_assets() end
  if self.tab == "events" and id ~= "events" then self.events:save() end
  if self.tab == "sprites" and id == "map" then self.map:reload_sheet(self.sprites.data) end
  self.tab = id
  if self.play_mode ~= "beside" then self:stop() end
end

-- play / stop ----------------------------------------------------------------------
-- how big is everything? (used by the budget meter and the limits)
function Workspace:budget()
  local b = { tokens = self.tokens, chars = self.code_chars or 0 }
  local used = 0
  local data, size = self.sprites.data, self.sprites.size
  for n = 0, self.sprites:count() - 1 do
    local ox, oy = (n % self.sprites:cols()) * size, math.floor(n / self.sprites:cols()) * size
    local any = false
    for yy = oy, oy + size - 1, 2 do
      for xx = ox, ox + size - 1, 2 do
        local _, _, _, a = data:getPixel(xx, yy)
        if a > 0 then any = true; break end
      end
      if any then break end
    end
    if any then used = used + 1 end
  end
  b.sprites, b.sprites_max = used, self.sprites:count()
  local tiles = 0
  for _, layer in ipairs(self.map.map.layers) do
    for _, n in ipairs(layer.tiles) do if n ~= 0 then tiles = tiles + 1 end end
  end
  b.tiles, b.objects, b.layers = tiles, #self.map.map.objects, #self.map.map.layers
  local bytes = 0
  for _, f in ipairs(love.filesystem.getDirectoryItems(self.project.dir)) do
    local info = love.filesystem.getInfo(self.project.dir .. "/" .. f)
    if info and info.size then bytes = bytes + info.size end
  end
  b.bytes = bytes
  return b
end

function Workspace:over_limit()
  local lim = self.project.data.limits or {}
  if lim.enabled and self.tokens > (lim.tokens or 8192) then
    return ("Over the token limit (%d / %d). Trim your code, or turn the limit off in Settings."):format(
      self.tokens, lim.tokens or 8192)
  end
end

-- mode: "full" (the game fills the workspace) or "beside" (the game runs next to the editors, and picks
-- up changes to your code, sprites and map while it keeps running)
function Workspace:play(mode)
  self.settings = false
  self.music:stop()
  local over = self:over_limit()
  if over then self:say(over); return end
  self:save_all(true)
  if self.recording then self:stop_recording() end
  if self.player then self.player:stop_audio(); self.player:set_profiling(false) end
  self.player = Player.new(self.project)
  self.player.focused = true
  if self.show_speed then self.player:set_profiling(true) end
  self.play_mode = mode or self.play_mode or "full"
  if self.play_mode ~= "beside" then self.play_mode = "full" end
  self.sync_t, self.map_version = 0, self.map.version
  self.show_vars = self.show_vars or false
end

-- watch the last run again: the same random numbers and the same presses, so the game does exactly the
-- same thing. to_error: pause one frame before it broke (then Step shows it happen, with Variables open)
function Workspace:replay(to_error)
  local old = self.player
  if not old then return end
  local tape = old.tape
  local stop_at = to_error and old.error and math.max(1, old.frame - 1) or nil
  old:stop_audio()
  old:set_profiling(false)
  self:save_all(true)
  self.player = Player.new(self.project, { replay = tape, pause_at = stop_at })
  self.player.focused = true
  if self.show_speed then self.player:set_profiling(true) end
  if stop_at then
    self.show_vars = true
    self:say(("Replaying to frame %d, just before the error. Press Step (%s) to watch it happen."):format(
      stop_at, keys.label_for("step")))
  else
    self:say("Replaying what you just did. Press any button when it ends to carry on yourself.")
  end
end

function Workspace:stop()
  if self.recording then self:stop_recording() end
  local p = self.player
  if p then
    p:stop_audio()
    p:set_profiling(false)
    -- a little picture of the game for the home screen (when it ran for a moment without errors)
    if not p.error and p.frame > 30 then pcall(p.screenshot, p, self.project.dir .. "/thumb.png", 1) end
  end
  self.player = nil
end

function Workspace:say(msg)
  self.toast, self.toast_t = msg, 2.5
end

function Workspace:update(dt)
  -- someone edited a script outside Kotatsu (in another editor)?
  self.check_t = self.check_t + dt
  if self.check_t > 0.4 then
    self.check_t = 0
    for path, ed in pairs(self.editors) do
      local r = ed:check_external()
      if r == "reloaded" then
        self.token_cache[path] = nil
        if self.player and self.play_mode == "beside" then
          self.player:reload_code(); self:say(path .. " changed: reloaded into the running game")
        elseif self.player then self:play(); self:say(path .. " changed: restarted")
        else self:say(path .. " reloaded") end
      elseif r == "conflict" then
        self:say(path .. " changed on disk, but you have unsaved edits here (Ctrl+S keeps yours)")
      end
    end
    -- new scripts made outside Kotatsu show up too
    if self.tab == "code" then self.files:refresh() end
  end
  if self.code.dirty then self:count_tokens() end
  if self.player then
    self.player:update(dt)
    if self.play_mode == "beside" then self:live_sync(dt) end
    -- a GIF frame every 3 game frames
    local r = self.recording
    if r and self.player.frame - r.last >= 3 then
      r.last = self.player.frame
      self.player:render()
      local f, pal = self.player:capture_indices()
      r.frames[#r.frames + 1], r.pal, r.w, r.h = f, pal, self.player.W, self.player.H
      if #r.frames >= 300 then self:stop_recording() end
    end
  end
  self:update_gif_job()
  self:update_web_job()
  -- the map's arrow keys move the map view, but not while the game has the keyboard
  local game_has_keys = (self.player and (self.play_mode ~= "beside" or self.player.focused)) or self:example_has_keys()
  if self.tab == "map" and not game_has_keys then
    self.map:update(dt)
  elseif self.tab == "sprites" and not self.player and self.project.data.art_links then
    self.art_t = (self.art_t or 0) + dt
    if self.art_t > 1 then self.art_t = 0; self:check_art_links() end
  end
  if self.toast_t > 0 then self.toast_t = self.toast_t - dt end
end

-- drawing ----------------------------------------------------------------------
function Workspace:draw_topbar(W)
  ui.rect("panel", 0, 0, W, TOP)
  ui.rect("line", 0, TOP - 1, W, 1)
  if ui.button("Home", 10, 8, 70, 32, { style = "ghost", tip = "Back to your projects (saves first)" }) then
    self:save_all(true)
    self.app:go_home()
    return
  end
  -- the tabs sit in the middle; the project name gets whatever room is left on the left
  local right_w = 378   -- (Library, Guide, ◧ play beside, Settings, Play)
  local tw = math.max(70, math.min(96, math.floor((W - 92 - 120 - right_w) / #TABS)))
  local tx = math.floor((W - tw * #TABS) / 2)
  if tx < 92 + 120 then tx = 92 + 120 end
  if tx + tw * #TABS > W - right_w then tx = W - right_w - tw * #TABS end
  local nf = theme.font("bold", 16)
  local name = theme.fit(self.project.data.name or self.project.id, nf, tx - 92 - 24)
  ui.text(name, 92, 14, "text", nf)
  if self:dirty() then
    local nx = 92 + nf:getWidth(name) + 10
    theme.set("accent"); love.graphics.circle("fill", nx + 4, 24, 4)
  end

  self.tabs_rect = { tx, 0, tw * #TABS, TOP }
  for i, t in ipairs(TABS) do
    if ui.button(t.label, tx + (i - 1) * tw, 0, tw, TOP, { style = "tab",
        active = self.tab == t.id and (not self.player or self.play_mode == "beside"),
        tip = t.label .. " (Ctrl+" .. i .. ")" }) then
      self:set_tab(t.id)
    end
  end

  if ui.icon_button("library", W - 366, 8, 32, 32, { style = self.lib and "accent" or "ghost",
      tip = "Library: every sprite, sound and song, with names, where they're used, packs and templates (" ..
        keys.label_for("library") .. ")" }) then
    if self.lib then self.lib = nil else LibraryWindow.open(self) end
  end
  if ui.button("Guide", W - 328, 8, 66, 32, { style = self.show_guide and "accent" or "ghost",
      tip = "The guide, lessons, jam ideas and this project's notes (" .. keys.label_for("guide") .. ")" }) then
    self.show_guide = not self.show_guide
  end
  if not self.player and ui.button("◧", W - 254, 8, 32, 32, { style = "ghost",
      tip = "Play beside the editors (" .. keys.label_for("play_beside") .. "): change code, sprites and the map while the game runs" }) then
    self:play("beside")
  end
  if ui.button("Settings", W - 220, 8, 100, 32, { style = self.settings and "accent" or "ghost",
      tip = "Code limit, budget meter and exporting your game" }) then
    self.settings = not self.settings
    if self.settings then self.budget_info = self:budget() end
  end
  if self.player then
    if ui.button("Stop", W - 110, 8, 100, 32) then self:stop() end
  else
    if ui.button("Play", W - 110, 8, 100, 32, { style = "accent", tip = "Save and run your game (" .. keys.label_for("play") .. "). Esc stops it." }) then self:play("full") end
  end
end

function Workspace:draw_coming(id, x, y, w, h)
  ui.rect("bg", x, y, w, h)
  local info = COMING[id]
  local cw, ch = 520, 200
  local cx, cy = x + (w - cw) / 2, y + (h - ch) / 2 - 20
  ui.rect("panel", cx, cy, cw, ch, 14)
  ui.text(info[1], cx, cy + 34, "text", theme.font("bold", 24), "center", cw)
  ui.text("coming in " .. info[2], cx, cy + 74, "accent", theme.font("bold", 14), "center", cw)
  ui.text(info[3], cx + 30, cy + 110, "dim", theme.font("sans", 15), "center", cw - 60)
end

-- the buttons above the game: pause, step, screenshot, record, variables, and how busy the game is
function Workspace:draw_play_toolbar(x, y, w)
  local p = self.player
  local f = theme.font("sans", 12)
  ui.rect("panel", x, y, w, 34)
  ui.rect("line", x, y + 33, w, 1)
  local bx = x + 8
  -- icons always; their words too when there's room
  local roomy = w >= 560
  local function btn(icon, label, tip, active)
    local bw = roomy and (f:getWidth(label) + 44) or 34
    if bx + bw > x + w - 4 then return false end   -- no room left: leave it out (its key still works)
    local hit = ui.icon_button(icon, bx, y + 4, bw, 26, { label = roomy and label or nil, tip = tip, font = f,
      style = active and "accent" or "normal" })
    bx = bx + bw + 6
    return hit
  end
  if btn(p.paused and "play" or "pause", p.paused and "Resume" or "Pause",
      "Pause or resume the game (" .. keys.label_for("pause") .. ")", p.paused) then
    p:set_paused(not p.paused)
  end
  if btn("step", "Step", "Run exactly one frame, then pause again (" .. keys.label_for("step") .. ")") then p:step() end
  if btn("camera", "Screenshot", "Save a picture of the game (" .. keys.label_for("screenshot") .. ")") then self:screenshot() end
  local rec_label = self.recording and ("Stop (" .. math.floor(#self.recording.frames / 20) .. "s)") or
    (self.gif_job and ("GIF " .. math.floor(self.gif_job.progress * 100) .. "%") or "Record GIF")
  if btn(self.recording and "stop" or "record", rec_label,
      "Record the game as an animated GIF, up to 15 seconds (" .. keys.label_for("record") .. ")", self.recording ~= nil)
      and not self.gif_job then
    if self.recording then self:stop_recording() else self:start_recording() end
  end
  if btn("rotate", p.replaying and "Replaying…" or "Replay", "Watch this run again from the start: the same presses and the " ..
      "same random numbers, so it plays out exactly the same (handy for bugs that are hard to make happen twice)",
      p.replaying ~= nil) and not p.replaying then
    self:replay(false)
    return
  end
  if btn("eye", "Variables", "Show your game's variables, changing live", self.show_vars) then self.show_vars = not self.show_vars end
  if btn("gauge", "Speed", "The speed report: how long each frame takes, memory, and the lines of your code that " ..
      "take the most time", self.show_speed) then
    self.show_speed = not self.show_speed
    p:set_profiling(self.show_speed)
  end
  if btn("grid", "Debug", "Debug view (" .. keys.label_for("debug") .. "): boxes around things with x and y, with their names, " ..
      "and the collision you painted", self.show_debug) then
    self.show_debug = not self.show_debug
  end
  -- how much of each frame the game uses (100% = it can't keep up)
  local pct = math.floor(p.cpu * 100 + 0.5)
  local col = pct > 90 and "bad" or (pct > 60 and "accent" or "good")
  local meter = ("speed %d%%"):format(pct)
  if bx + f:getWidth(meter) + 90 < x + w then
    ui.text(meter, x + w - 86, y + 10, col, f)
    ui.tip("How much of each frame your game uses. Under 100% means it runs at full speed.", x + w - 90, y, 90, 34)
  end
end

-- the game's variables, live
function Workspace:draw_variables(x, y, w, h)
  ui.rect("panel", x, y, w, h)
  ui.rect("line", x, y, 1, h)
  local f, fm = theme.font("bold", 12), theme.font("mono", 12)
  ui.text("Variables", x + 12, y + 8, "accent2", f)
  local vars = self.player:variables()
  if #vars == 0 then ui.text("none yet", x + 12, y + 30, "faint", fm) end
  local ry = y + 30
  for _, v in ipairs(vars) do
    if ry > y + h - 18 then ui.text(("…and %d more"):format(#vars - _ + 1), x + 12, ry, "faint", fm); break end
    ui.text(theme.fit(v.name, fm, w * 0.4), x + 12, ry, "fn", fm)
    ui.text(theme.fit(v.text, fm, w * 0.6 - 24), x + 12 + w * 0.4, ry, "text", fm)
    ry = ry + 17
  end
end

-- the speed report
function Workspace:draw_speed(x, y, w, h)
  local p = self.player
  ui.rect("panel", x, y, w, h)
  ui.rect("line", x, y, 1, h)
  ui.rect("line", x, y, w, 1)
  local f, fm, fb = theme.font("sans", 12), theme.font("mono", 12), theme.font("bold", 12)
  ui.text("Speed", x + 12, y + 8, "accent2", fb)
  local ms = function(sec)
    local v = (sec or 0) * 1000
    return (v < 1 and "%.2f ms" or "%.1f ms"):format(v)
  end
  local worst = 0
  for _, t in pairs(p.times or {}) do worst = math.max(worst, t) end
  local rows = {
    { "update", ms(p.update_time) }, { "draw", ms(p.draw_time) },
    { "slowest (2 s)", ms(worst), worst > 1 / 60 and "bad" or "text" },
    { "memory", ("%.1f MB"):format(collectgarbage("count") / 1024) },
  }
  local ry = y + 30
  for _, r in ipairs(rows) do
    ui.text(r[1], x + 12, ry, "dim", f)
    ui.text(r[2], x + 12, ry, r[3] or "text", fm, "right", w - 24)
    ry = ry + 18
  end
  ui.text("a frame has 16.7 ms", x + 12, ry, "faint", f)
  ry = ry + 26
  ui.text("Busiest lines of your code", x + 12, ry, "dim", fb)
  ry = ry + 20
  local prof = p.profile
  if not prof or prof.total < 20 then
    ui.text("measuring…", x + 12, ry, "faint", f)
    return
  end
  local list = {}
  for k, n in pairs(prof.lines) do list[#list + 1] = { k = k, n = n } end
  table.sort(list, function(a, b) return a.n > b.n end)
  for i = 1, math.min(#list, 8) do
    if ry > y + h - 26 then break end
    local it = list[i]
    local file, line = it.k:match("^(.*):(%d+)$")
    local pct = math.floor(it.n * 100 / prof.total + 0.5)
    local label = ("%3d%%  %s line %s"):format(pct, file == "main.lua" and "" or (file .. " "), line):gsub("  +line", "  line")
    if ui.button(theme.fit(label, fm, w - 40), x + 8, ry, w - 16, 22, { style = "ghost", font = fm, align = "left",
        tip = "Open " .. file .. " at line " .. line }) then
      if self.play_mode ~= "beside" then self:stop() end
      self:open_script(file, tonumber(line))
      return
    end
    ry = ry + 24
  end
  if ry < y + h - 40 and ui.button("Start counting again", x + 8, y + h - 34, w - 16, 26, { font = f }) then
    prof.lines, prof.total = {}, 0
  end
end

function Workspace:draw_game(x, y, w, h)
  ui.rect("deep", x, y, w, h)
  local p = self.player
  local beside = self.play_mode == "beside"
  self:draw_play_toolbar(x, y, w)
  y, h = y + 34, h - 34
  if self.show_vars or self.show_speed then
    -- the side panel: Variables, the speed report, or both (one above the other)
    local function panels(px, py, pw, ph)
      if self.show_vars and self.show_speed then
        local half = math.floor(ph / 2)
        self:draw_variables(px, py, pw, half)
        self:draw_speed(px, py + half, pw, ph - half)
      elseif self.show_vars then self:draw_variables(px, py, pw, ph)
      else self:draw_speed(px, py, pw, ph) end
    end
    if beside then
      local vh = math.floor(h * 0.45)
      panels(x, y + h - vh, w, vh)
      h = h - vh
    else
      panels(x + w - 300, y, 300, h)
      w = w - 300
    end
  end
  -- (beside the editors: click the game to give it the keyboard; click the editors to take it back)
  if beside and ui.pressed then p.focused = ui.inside(x, y, w, h) end
  p:render()
  p:present(x + 12, y + 12, w - 24, h - 40)
  if self.show_debug then p:draw_debug() end
  if beside then
    ui.border(p.focused and "accent" or "line", x + 4, y + 4, w - 8, h - 30, 6)
    local hint = p.focused and "the game has the keyboard  ·  click the editors to take it back  ·  " .. keys.label_for("save") .. " reloads your code"
      or "click the game to play  ·  changes to sprites and the map show up live"
    ui.text(theme.fit(hint, theme.font("sans", 12), w - 24), x + 12, y + h - 22, p.focused and "accent2" or "faint", theme.font("sans", 12))
  else
    local hint = ("%s restart  ·  Esc stop  ·  %s pause  ·  %s step  ·  %s screenshot  ·  %s record"):format(
      keys.label_for("play"), keys.label_for("pause"), keys.label_for("step"), keys.label_for("screenshot"), keys.label_for("record"))
    ui.text(theme.fit(hint, theme.font("sans", 12), w - 32), x + 16, y + h - 22, "faint", theme.font("sans", 12))
  end
  if p.error then
    self.last_error = { file = p.error.file or "main.lua", line = p.error.line }
    local cw, ch = math.min(640, w - 40), 190
    local cx, cy = x + (w - cw) / 2, y + (h - ch) / 2
    ui.rect(theme.a("errbg", 0.97), cx, cy, cw, ch, 12)
    ui.border("bad", cx, cy, cw, ch, 12)
    ui.text("Oops! Your game hit an error", cx + 24, cy + 20, "bad", theme.font("bold", 18))
    local where = p.error.line and ((p.error.file and p.error.file ~= "main.lua" and (p.error.file .. " ") or "")
      .. "line " .. p.error.line .. ": ") or ""
    where = where:gsub("^l", "L")
    ui.text(where .. p.error.message, cx + 24, cy + 56, "text", theme.font("mono", 14), "left", cw - 48)
    if #p.error.where > 1 then
      ui.text("called from " .. table.concat(p.error.where, " < ", 2), cx + 24, cy + 104, "dim",
              theme.font("sans", 12), "left", cw - 48)
    end
    if p.error.line and ui.button("Show in code", cx + 24, cy + ch - 50, 150, 34, { style = "accent" }) then
      self:stop()
      self:open_script(self.last_error.file, self.last_error.line)
    end
    local rx = p.error.line and cx + 186 or cx + 24
    if ui.button("Restart", rx, cy + ch - 50, 110, 34) then self:play() end
    if ui.icon_button("rotate", rx + 122, cy + ch - 50, 170, 34, { label = "Watch it again",
        tip = "Replay this run up to just before the error, then step into it one frame at a time" }) then
      self:replay(true)
    end
  end
end

function Workspace:draw_status(W, H)
  local y = H - STATUS
  ui.rect("panel", 0, y, W, STATUS)
  ui.rect("line", 0, y, W, 1)
  local lim = self.project.data.limits or {}
  local tok = ("%d tokens"):format(self.tokens)
  if lim.enabled then tok = ("%d / %d tokens%s"):format(self.tokens, lim.tokens or 8192,
    self.tokens > (lim.tokens or 8192) and "  (over!)" or "") end
  local left = ("%s  ·  %d lines  ·  %s"):format(self.code.name or "main.lua", #self.code.lines, tok)
  if self.tab == "code" and not self.player then
    left = left .. ("  ·  line %d, col %d"):format(self.code.cy, self.code.cx + 1)
  end
  ui.text(left, 14, y + 6, "dim", theme.font("sans", 13))
  local right = ("%dx%d  ·  limits %s  ·  Kotatsu %s"):format(self.project.data.width, self.project.data.height,
          lim.enabled and "on" or "off", projects.VERSION)
  local jam = self.project.data.jam
  if jam and jam.ends then
    -- the jam timer
    local secs = jam.ends - os.time()
    right = (secs > 0 and ("jam: %d:%02d left"):format(math.floor(secs / 3600), math.floor(secs / 60) % 60)
      or "jam: time's up! ✦") .. "  ·  " .. right
  end
  ui.text(right, 0, y + 6, "faint", theme.font("sans", 13), "right", W - 14)
  if self.toast and self.toast_t > 0 then
    local f = theme.font("bold", 13)
    local msg = theme.fit(self.toast, f, W - 80)
    local tw = f:getWidth(msg) + 28
    ui.rect("accent", (W - tw) / 2, y - 40, tw, 30, 8)
    ui.text(msg, (W - tw) / 2, y - 33, "on_accent", f, "center", tw)
  end
end

local function bar(x, y, w, frac, over)
  ui.rect("bg", x, y, w, 10, 5)
  ui.rect(over and "bad" or "accent", x, y, math.max(4, math.min(1, frac) * w), 10, 5)
end

-- Settings: one small page at a time (Game, Code & budget, Share, Safety), picked on the left
local SETTINGS_PAGES = {
  { "game", "Game" }, { "budget", "Code & budget" }, { "share", "Share" }, { "safety", "Safety" },
}

function Workspace:draw_settings(W, H)
  local cw, ch = math.min(680, W - 40), math.min(470, H - 30)
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  ui.text("Project settings", x + 24, y + 20, "text", theme.font("bold", 20))
  if ui.icon_button("close", x + cw - 50, y + 16, 32, 32, { tip = "Close (Esc)" }) then self.settings = false end
  -- the pages, on the left
  self.settings_page = self.settings_page or "game"
  local nav_w = 160
  for i, pg in ipairs(SETTINGS_PAGES) do
    if ui.button(pg[2], x + 16, y + 64 + (i - 1) * 38, nav_w, 32,
        { style = self.settings_page == pg[1] and "accent" or "ghost", font = theme.font("sans", 14) }) then
      self.settings_page = pg[1]
    end
  end
  ui.rect("line", x + nav_w + 28, y + 64, 1, ch - 84)
  local px, pw = x + nav_w + 48, cw - nav_w - 72
  local py = y + 64
  local page = self.settings_page
  if page == "game" then self:settings_game(px, py, pw)
  elseif page == "budget" then self:settings_budget(px, py, pw, ch - 84)
  elseif page == "share" then self:settings_share(px, py, pw)
  else self:settings_safety(px, py, pw) end
end

local function para(text, x, y, w, colour)
  local f = theme.font("sans", 13)
  ui.text(text, x, y, colour or "dim", f, "left", w)
  local _, lines = f:getWrap(text, w)
  return y + #lines * f:getHeight() + 10
end

function Workspace:settings_game(x, y, w)
  local d = self.project.data
  local f, fb = theme.font("sans", 14), theme.font("bold", 14)
  local f12 = theme.font("sans", 12)
  ui.text("Screen", x, y, "accent2", fb)
  y = para(("%d x %d pixels, sprites %d x %d."):format(d.width, d.height, d.sprite_size, d.sprite_size), x, y + 24, w)
  local fl = ui.flow(x, y, w, 28, 6)
  for _, sc in ipairs(projects.SCREENS) do
    local bw = f12:getWidth(sc[3]) + 18
    local bx, by = fl:place(bw)
    if ui.button(sc[3], bx, by, bw, 28, { font = f12, style = (d.width == sc[1] and d.height == sc[2]) and "accent" or "normal",
        tip = sc[4] .. ". Your art and map stay as they are; only the game's window changes." }) then
      d.width, d.height = sc[1], sc[2]
      projects.save_data(self.project)
      self.map.screen_w, self.map.screen_h = d.width, d.height
    end
  end
  y = fl:bottom() + 14
  ui.text("Colours", x, y, "accent2", fb)
  y = para("Every colour number keeps working; it just looks different. (A copy goes in the time machine first.)", x, y + 24, w)
  fl = ui.flow(x, y, w, 28, 6)
  local current = "custom"
  for _, pr in ipairs(require("runtime.palette").PRESETS) do
    local same = true
    for i = 1, 32 do
      local want = (pr.colors and pr.colors[i]) or require("runtime.palette").DEFAULT[i]
      local have = (d.colors and d.colors[i]) or require("runtime.palette").DEFAULT[i]
      if want ~= have then same = false; break end
    end
    if same then current = pr.id end
  end
  for _, pr in ipairs(require("runtime.palette").PRESETS) do
    local bw = f12:getWidth(pr.name) + 18
    local bx, by = fl:place(bw)
    if ui.button(pr.name, bx, by, bw, 28, { font = f12, style = current == pr.id and "accent" or "normal", tip = pr.about })
        and current ~= pr.id then
      self:save_all(true)
      pcall(history.snapshot, self.project, "before_colours", 0)
      self.sprites:apply_colors(pr.colors)
      projects.save_data(self.project)
      self:save_all(true)
      self:say("Colours: " .. pr.name)
    end
  end
  y = fl:bottom() + 14
  if ui.button(d.crt and "TV look: on" or "TV look: off", x, y, 150, 32,
      { style = d.crt and "accent" or "normal", font = f,
        tip = "An old-TV look for your game: soft lines between pixel rows and darker corners" }) then
    d.crt = not d.crt or nil
    projects.save_data(self.project)
  end
  y = y + 52
  ui.text("Files", x, y, "accent2", fb)
  local b = self.budget_info or self:budget()
  y = para(("Saved in %s (%.1f KB). Plain files you can open with other tools too."):format(self.project.dir, b.bytes / 1024),
           x, y + 24, w)
  if ui.button("Open project folder", x, y, 180, 32, { font = f }) then
    projects.open_in_os(love.filesystem.getSaveDirectory() .. "/" .. self.project.dir)
  end
end

function Workspace:settings_budget(x, y, w, h)
  local d = self.project.data
  d.limits = d.limits or { enabled = false, tokens = 8192 }
  local lim = d.limits
  local f, fb = theme.font("sans", 14), theme.font("bold", 14)
  ui.text("Code limit", x, y, "accent2", fb)
  y = para("A PICO-8-style challenge for your code. Sprites, maps and sound stay unlimited.", x, y + 24, w)
  local fl = ui.flow(x, y, w, 30, 6)
  local bx, by = fl:place(140)
  if ui.button(lim.enabled and "Limit: on" or "Limit: off", bx, by, 140, 30, { style = lim.enabled and "accent" or "normal", font = f }) then
    lim.enabled = not lim.enabled
    projects.save_data(self.project)
  end
  for _, n in ipairs({ 2048, 4096, 8192, 16384, 32768 }) do
    bx, by = fl:place(62)
    if ui.button(tostring(n), bx, by, 62, 30, { style = lim.tokens == n and "accent" or "normal",
        font = theme.font("sans", 13), tip = n .. " tokens" .. (n == 8192 and " (like PICO-8)" or "") }) then
      lim.tokens = n
      projects.save_data(self.project)
    end
  end
  y = fl:bottom() + 20
  ui.text("Budget", x, y, "accent2", fb)
  y = y + 28
  local b = self.budget_info or self:budget()
  local rows = {
    { "Code tokens", self.tokens, lim.enabled and lim.tokens or nil },
    { "Code characters", b.chars, nil },
    { "Sprites drawn", b.sprites, b.sprites_max },
    { "Map tiles placed", b.tiles, nil, b.layers .. " layer(s)" },
    { "Map objects", b.objects, nil },
  }
  local rowh = h < 400 and 26 or 30
  for _, r in ipairs(rows) do
    ui.text(r[1], x, y, "text", f)
    local val = r[3] and ("%d / %d"):format(r[2], r[3]) or tostring(r[2])
    if r[4] then val = val .. "  ·  " .. r[4] end
    ui.text(val, x + 150, y, (r[3] and r[2] > r[3]) and "bad" or "dim", f)
    if r[3] and w > 330 then bar(x + 290, y + 5, w - 290, r[2] / r[3], r[2] > r[3]) end
    y = y + rowh
  end
end

function Workspace:settings_share(x, y, w)
  local f, fb = theme.font("sans", 14), theme.font("bold", 14)
  ui.text("Share your game", x, y, "accent2", fb)
  y = para("Players don't need Kotatsu: these make a game anyone can play. (Your editors aren't included.)", x, y + 24, w)
  local bw = math.floor((w - 8) / 2)
  local function big(label, tip, col, row)
    return ui.button(label, x + col * (bw + 8), y + row * 42, bw, 34, { style = "accent", tip = tip, font = f })
  end
  if export.windows_available() and big("Windows app", "A folder with your game's .exe: zip it and share it. Nothing to install.", 0, 0) then
    self:save_all(true)
    local ok, dir, exe = pcall(export.windows_app, self.project)
    self.exported = ok and ("Made %s/%s. Zip that folder to share it: no install needed."):format(dir, exe)
      or ("Export failed: " .. tostring(dir))
  end
  local web_label = self.web_job and "Getting love.js…" or "For the web (itch.io)"
  if big(web_label, "A version that plays in a web browser, with a .zip ready to upload to itch.io. " ..
      "The first time, Kotatsu downloads LÖVE for browsers (about 5 MB).", export.windows_available() and 1 or 0, 0)
      and not self.web_job then
    self:export_web()
  end
  if ui.button(".love file", x, y + 42, bw, 34, { font = f, tip = "Runs anywhere LÖVE 11.5 is installed" }) then
    self:save_all(true)
    local ok, path, size = pcall(export.love_file, self.project)
    self.exported = ok and ("Saved %s (%.0f KB). Runs anywhere LÖVE 11.5 is installed."):format(path, size / 1024)
      or ("Export failed: " .. tostring(path))
  end
  if ui.button("Open exports folder", x + bw + 8, y + 42, bw, 34, { font = f }) then
    love.filesystem.createDirectory("exports")
    projects.open_in_os(love.filesystem.getSaveDirectory() .. "/exports")
  end
  y = y + 92
  if self.exported then para(self.exported, x, y, w, "good") end
end

function Workspace:settings_safety(x, y, w)
  local f, fb = theme.font("sans", 14), theme.font("bold", 14)
  ui.text("Time machine", x, y, "accent2", fb)
  y = para("Every save keeps a copy of your project. Go back to any of them, and your newest version is kept too.", x, y + 24, w)
  if ui.button("Open the time machine", x, y, 220, 34, { style = "accent", font = f }) then
    self.settings = false
    self:open_time_machine()
  end
  y = y + 56
  ui.text("A copy you can send", x, y, "accent2", fb)
  y = para("The whole project in one .zip file. Drop it on Kotatsu (on any computer) to open it.", x, y + 24, w)
  if ui.button("Save project as .zip", x, y, 220, 34, { font = f }) then
    self:save_all(true)
    local ok, path = pcall(history.export_zip, self.project)
    self.exported = ok and ("Saved %s."):format(path) or ("Couldn't make it: " .. tostring(path))
  end
  if self.exported then para(self.exported, x, y + 44, w, "good") end
end

-- snippets: your own code for every project, and Kotatsu's recipes ------------------------------------
function Workspace:put_code(code, name)
  self:set_tab("code")
  if self.code.readonly then self:say("This script is read-only (code-free mode)"); return end
  self.code:insert_block(code)
  self:say("Added " .. name .. " (Ctrl+Z takes it out)")
end

-- new_code: open in "save a new snippet" mode with this code
function Workspace:open_snippets(new_code)
  self.snips = { search = { text = "" }, sel = nil, new = new_code and { code = new_code, name = { text = "" } } or nil }
  if self.snips.new then ui.focus = self.snips.new.name end
end

function Workspace:draw_snippets(W, H)
  local sn = self.snips
  local cw, ch = math.min(820, W - 40), math.min(520, H - 30)
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  local mono = theme.font("mono", 12)
  ui.text(sn.new and "Save as a snippet" or "Snippets", x + 24, y + 20, "text", theme.font("bold", 20))
  if ui.icon_button("close", x + cw - 50, y + 16, 32, 32, { tip = "Close (Esc)" }) then self.snips = nil; return end

  -- saving a new one: a name, a look at the code, Save
  if sn.new then
    local n = sn.new
    ui.text("Name it (you'll type this name and press Tab to use it)", x + 24, y + 64, "dim", f12)
    ui.textbox(n.name, x + 24, y + 84, cw - 48, 34, "e.g. screen_shake")
    local code_y = y + 132
    local code_h = ch - 132 - 74
    ui.rect("bg", x + 24, code_y, cw - 48, code_h, 8)
    ui.scissor(x + 28, code_y + 4, cw - 56, code_h - 8)
    local i = 0
    for line in (n.code .. "\n"):gmatch("(.-)\n") do
      ui.text(line, x + 36, code_y + 8 + i * 16, "text", mono)
      i = i + 1
    end
    ui.scissor()
    if n.why then ui.text(n.why, x + 24, y + ch - 56, "bad", f12, "left", cw - 220) end
    if ui.button("Save snippet", x + cw - 184, y + ch - 60, 160, 36, { style = "accent" }) or n.name.committed then
      n.name.committed = false
      local name, why = snippets.save(n.name.text, n.code)
      if name then
        self.snips = { search = { text = "" }, sel = name }
        self:say("Saved " .. name .. ": type it in any project and press Tab")
      else
        n.why = why
      end
    end
    return
  end

  -- the list: yours first, then Kotatsu's recipes
  local lw = math.floor((cw - 72) * 0.38)
  local lx, ly = x + 24, y + 64
  ui.textbox(sn.search, lx, ly, lw, 30, "find a snippet…")
  ly = ly + 40
  local q = sn.search.text:lower()
  local rows = {}
  local mine = snippets.list()
  rows[#rows + 1] = { head = "MY SNIPPETS" }
  local n_mine = 0
  for _, s in ipairs(mine) do
    if q == "" or s.name:lower():find(q, 1, true) or s.code:lower():find(q, 1, true) then
      rows[#rows + 1] = { name = s.name, code = s.code, mine = true }
      n_mine = n_mine + 1
    end
  end
  if n_mine == 0 then rows[#rows + 1] = { note = #mine == 0 and "None yet: select code, right-click, Save" or "None match" } end
  rows[#rows + 1] = { head = "KOTATSU RECIPES" }
  for _, r in ipairs(recipes) do
    if q == "" or r.name:lower():find(q, 1, true) or r.about:lower():find(q, 1, true) then
      rows[#rows + 1] = { name = r.name, code = r.code, about = r.about }
    end
  end
  local list_h = y + ch - 70 - ly
  sn.scroll = sn.scroll or 0
  if ui.inside(lx, ly, lw, list_h) and ui.wheel ~= 0 then sn.scroll = sn.scroll - ui.wheel * 30 end
  sn.scroll = math.max(0, math.min(sn.scroll, #rows * 28 - list_h))
  ui.scissor(lx, ly, lw, list_h)
  ui.clip(lx, ly, lw, list_h)
  local chosen
  for i, r in ipairs(rows) do
    local ry = ly + (i - 1) * 28 - sn.scroll
    if r.head then
      ui.text(r.head, lx + 4, ry + 8, "accent", theme.font("bold", 11))
    elseif r.note then
      ui.text(theme.fit(r.note, f12, lw - 8), lx + 8, ry + 6, "faint", f12)
    else
      local on = sn.sel == r.name
      if on then chosen = r end
      if on or ui.inside(lx, ry, lw, 26) then ui.rect(on and "panel2" or "hover", lx, ry, lw, 26, 6) end
      if on then ui.rect("accent", lx, ry + 4, 3, 18, 2) end
      ui.text(theme.fit(r.name, f, lw - 20), lx + 10, ry + 4, on and "text" or "dim", f)
      if ui.clicked(lx, ry, lw, 26) then sn.sel = r.name end
    end
  end
  ui.scissor()
  ui.clip()
  if ui.icon_button("folder", lx, y + ch - 58, lw, 34, { label = "Open snippets folder", style = "normal",
      tip = "Your snippets are plain .lua files here: send one to a friend, or drop theirs in" }) then
    love.filesystem.createDirectory(snippets.DIR)
    projects.open_in_os(love.filesystem.getSaveDirectory() .. "/" .. snippets.DIR)
  end

  -- the chosen one
  local rx = lx + lw + 24
  local rw = x + cw - 24 - rx
  if not chosen then
    ui.text("Pick a snippet to see it. Type a snippet's name in your code and press Tab to put it in.",
            rx, y + 70, "faint", f, "left", rw)
    return
  end
  ui.text(chosen.name, rx, y + 66, "text", theme.font("bold", 16))
  local cy = y + 96
  if chosen.about then
    ui.text(chosen.about, rx, cy, "dim", f12, "left", rw)
    local _, lines = f12:getWrap(chosen.about, rw)
    cy = cy + #lines * f12:getHeight() + 8
  end
  local code_h = y + ch - 70 - cy
  ui.rect("bg", rx, cy, rw, code_h, 8)
  ui.scissor(rx + 4, cy + 4, rw - 8, code_h - 8)
  local i = 0
  for line in (chosen.code .. "\n"):gmatch("(.-)\n") do
    ui.text(line, rx + 12, cy + 8 + i * 16, "text", mono)
    i = i + 1
  end
  ui.scissor()
  local by = y + ch - 58
  if ui.button("Put in my code", rx, by, 150, 34, { style = "accent", tip = "Adds it to the script you have open" }) then
    self.snips = nil
    self:put_code(chosen.code, chosen.name)
    return
  end
  if chosen.mine then
    sn.rename = sn.rename or { text = "" }
    if sn.renaming then
      ui.textbox(sn.rename, rx + 160, by + 2, rw - 160 - 80, 30, "new name")
      if ui.button("OK", rx + rw - 70, by, 70, 34) or sn.rename.committed then
        sn.rename.committed = false
        local new, why = snippets.rename(chosen.name, sn.rename.text)
        if new then sn.sel, sn.renaming = new, nil else self:say(why) end
      end
    else
      if ui.icon_button("trash", rx + rw - 40, by, 40, 34, { style = "normal", tip = "Delete this snippet" }) then
        snippets.delete(chosen.name)
        sn.sel = nil
        self:say("Deleted " .. chosen.name)
      end
      if ui.button("Rename", rx + rw - 140, by, 92, 34) then
        sn.renaming = true
        sn.rename.text = chosen.name
        ui.focus = sn.rename
      end
    end
  end
end

-- bringing scripts in from another project ---------------------------------------------------------
function Workspace:open_importer()
  self:save_all(true)
  local list = {}
  for _, p in ipairs(projects.list()) do
    if p.id ~= self.project.id then
      local paths = scripts.paths(p.dir)
      if #paths > 0 then list[#list + 1] = { p = p, paths = paths } end
    end
  end
  self.importer = { list = list, pick = nil, ticks = {}, search = { text = "" }, scroll = 0 }
end

function Workspace:draw_importer(W, H)
  local im = self.importer
  local cw, ch = math.min(720, W - 40), math.min(480, H - 30)
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  ui.text("Bring in scripts", x + 24, y + 20, "text", theme.font("bold", 20))
  if ui.icon_button("close", x + cw - 50, y + 16, 32, 32, { tip = "Close (Esc)" }) then self.importer = nil; return end
  if #im.list == 0 then
    ui.text("Your other projects don't have any scripts yet.", x + 24, y + 70, "dim", f)
    return
  end
  -- left: your other projects
  local lw = math.floor((cw - 72) * 0.42)
  local lx, ly = x + 24, y + 64
  ui.text("From which project?", lx, ly, "accent2", theme.font("bold", 13))
  ly = ly + 24
  local shown = im.list
  if #im.list > 6 then
    ui.textbox(im.search, lx, ly, lw, 28, "find a project…")
    ly = ly + 36
    local q = im.search.text:lower()
    if q ~= "" then
      shown = {}
      for _, e in ipairs(im.list) do if (e.p.data.name or e.p.id):lower():find(q, 1, true) then shown[#shown + 1] = e end end
    end
  end
  local list_h = y + ch - 24 - ly
  ui.scissor(lx, ly, lw, list_h)
  ui.clip(lx, ly, lw, list_h)
  for i, e in ipairs(shown) do
    local ry = ly + (i - 1) * 32
    if ry < y + ch then
      local on = im.pick == e
      if on or ui.inside(lx, ry, lw, 28) then ui.rect(on and "panel2" or "hover", lx, ry, lw, 28, 6) end
      if on then ui.rect("accent", lx, ry + 4, 3, 20, 2) end
      ui.text(theme.fit(e.p.data.name or e.p.id, f, lw - 60), lx + 10, ry + 5, on and "text" or "dim", f)
      ui.text(#e.paths .. "", lx, ry + 7, "faint", f12, "right", lw - 10)
      if ui.clicked(lx, ry, lw, 28) then im.pick, im.ticks = e, {} end
    end
  end
  ui.scissor()
  ui.clip()
  -- right: its scripts, to tick
  local rx = lx + lw + 24
  local rw = x + cw - 24 - rx
  local ry = y + 64
  if not im.pick then
    ui.text("Pick a project on the left to see its scripts.", rx, ry, "faint", f, "left", rw)
    return
  end
  ui.text("Which scripts?", rx, ry, "accent2", theme.font("bold", 13))
  ry = ry + 24
  for _, path in ipairs(im.pick.paths) do
    if ry + 28 > y + ch - 110 then ui.text("…", rx, ry, "faint", f); break end
    local on = im.ticks[path]
    ui.rect(on and "accent" or "bg", rx, ry + 5, 18, 18, 4)
    if on then ui.text("✓", rx, ry + 4, "on_accent", theme.font("bold", 13), "center", 18) end
    ui.text(theme.fit(path, f, rw - 30), rx + 28, ry + 5, on and "text" or "dim", f)
    if ui.clicked(rx, ry, rw, 28) then im.ticks[path] = not on or nil end
    ry = ry + 30
  end
  local n = 0
  for _ in pairs(im.ticks) do n = n + 1 end
  local note = "If they use sprites, sounds or the map, copy those too (or draw your own): only the code comes across."
  ui.text(note, rx, y + ch - 110, "faint", f12, "left", rw)
  if ui.button(n > 0 and ("Bring in %d script%s"):format(n, n == 1 and "" or "s") or "Tick some scripts", rx, y + ch - 60, rw, 36,
      { style = n > 0 and "accent" or "normal" }) and n > 0 then
    local brought = {}
    for _, path in ipairs(im.pick.paths) do
      if im.ticks[path] then
        local got = scripts.import(self.project.dir, im.pick.p.dir, path)
        if got then brought[#brought + 1] = got end
      end
    end
    self.importer = nil
    self.files:refresh()
    if brought[1] then self:open_script(brought[1]) end
    self:say(("Brought in %s. Use them with include(\"%s\")"):format(table.concat(brought, ", "),
      (brought[1] or ""):gsub("%.lua$", "")))
  end
end

-- a sound or the song as a .wav file (in the captures folder), for videos or other tools
function Workspace:save_wav(what)
  local audio = require("runtime.audio")
  local music = require("runtime.music")
  local data, name
  if what == "sfx" then
    local def = self.sfx.bank[self.sfx.slot]
    if not def or audio.length(def) == 0 then self:say("This sound is empty"); return end
    data, name = audio.render(def), "sfx" .. self.sfx.slot
  else
    local m = self.music.m
    local order = what == "pattern" and { self.music.pattern } or m.song
    if #order == 0 then self:say("The song is empty: add patterns to it first"); return end
    data, name = music.render(m, order), what == "pattern" and ("pattern" .. self.music.pattern) or "song"
  end
  love.filesystem.createDirectory("recordings")
  local path = ("recordings/%s-%s.wav"):format(self.project.id, name)
  love.filesystem.write(path, require("lib.wav").encode(data))
  self.last_capture = path
  self:say("Saved " .. path .. "  (palette: Open captures folder)")
  return path
end

-- the web version: downloads love.js the first time (in the background), then builds
function Workspace:export_web()
  self:save_all(true)
  if web_export.ready() then
    local ok, dir, zipf = pcall(web_export.build, self.project)
    local msg = ok and dir and ("Made %s and %s (upload the .zip to itch.io as an HTML game)."):format(dir, zipf)
      or ("Web export didn't work: " .. tostring(ok and zipf or dir))
    self.exported = msg
    self:say(ok and dir and "Web version ready (see Settings)" or msg)
  else
    self.web_job = web_export.download()
    self:say("Getting LÖVE for browsers (once, about 5 MB)…")
  end
end

function Workspace:update_web_job()
  if not self.web_job then return end
  local r = web_export.poll(self.web_job)
  if r == nil then return end
  self.web_job = nil
  if r == true then self:export_web() else self.exported = "Web export: " .. r; self:say(self.exported) end
end

-- the time machine: every saved copy of this project, newest first
function Workspace:open_time_machine()
  self:save_all(true)
  self.timemachine = { list = history.list(self.project), scroll = 0 }
end

local function when_text(t)
  local now = os.time()
  local d = now - t
  if d < 60 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if os.date("%Y%m%d", t) == os.date("%Y%m%d", now) then return "today " .. os.date("%H:%M", t) end
  return os.date("%b %d, %H:%M", t)
end

function Workspace:draw_time_machine(W, H)
  local tm = self.timemachine
  local cw, ch = math.min(520, W - 40), math.min(520, H - 40)
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  ui.text("Time machine", x + 24, y + 20, "text", theme.font("bold", 20))
  ui.text("Each save keeps a copy. Going back keeps your current version too, so nothing is ever lost.",
          x + 24, y + 52, "dim", theme.font("sans", 12), "left", cw - 48)
  if ui.button("Close", x + cw - 100, y + 18, 76, 30) then self.timemachine = nil; return end
  local f = theme.font("sans", 13)
  local ly, rowh = y + 92, 40
  local view = ch - 110
  if ui.inside(x, ly, cw, view) and ui.wheel ~= 0 then tm.scroll = math.max(0, tm.scroll - ui.wheel * rowh) end
  tm.scroll = math.min(tm.scroll, math.max(0, #tm.list * rowh - view))
  if #tm.list == 0 then ui.text("No copies yet: they appear when you save (Ctrl+S).", x + 24, ly + 10, "faint", f) end
  ui.scissor(x, ly, cw, view)
  ui.clip(x, ly, cw, view)
  for i, e in ipairs(tm.list) do
    local ry = ly + (i - 1) * rowh - tm.scroll
    if ry > ly + view then break end
    if ry + rowh > ly then
      ui.rect(i % 2 == 0 and "panel2" or "panel", x + 12, ry, cw - 24, rowh - 4, 6)
      local label = ({ saved = "saved", auto = "saved by itself", before_going_back = "before going back" })[e.reason] or e.reason
      ui.text(when_text(e.time), x + 24, ry + 10, "text", f)
      ui.text(("%s  ·  %.0f KB"):format(label, e.size / 1024), x + 190, ry + 11, "faint", theme.font("sans", 12))
      if tm.confirm == i then
        if ui.button("Yes, go back", x + cw - 214, ry + 5, 110, 26, { style = "accent", font = theme.font("sans", 12) }) then
          history.restore(self.project, e.file)
          self:reload_everything()
          self.timemachine = nil
          self:say("Went back to " .. when_text(e.time) .. ". (Your version from before is in the time machine too.)")
          ui.clip(); ui.scissor()
          return
        end
        if ui.button("No", x + cw - 98, ry + 5, 70, 26, { font = theme.font("sans", 12) }) then tm.confirm = nil end
      elseif ui.button("Go back to this", x + cw - 160, ry + 5, 132, 26, { font = theme.font("sans", 12) }) then
        tm.confirm = i
      end
    end
  end
  ui.clip()
  ui.scissor()
end

-- after going back in time: load every editor again from the files
function Workspace:reload_everything()
  self.editors, self.open_tabs, self.token_cache = {}, {}, {}
  self.code = nil
  self.files:refresh()
  self:open_script("main.lua")
  self.sprites = SpriteEditor.new(self.project)
  self.map = MapEditor.new(self.project)
  self.sfx = SfxEditor.new(self.project)
  self.music = MusicEditor.new(self.project)
  self.events = EventsEditor.new(self.project, function() self.editors["main.lua"]:load() end)
  require("runtime.palette").apply(self.project.data.colors)
  self:count_tokens()
end

function Workspace:draw()
  local W, H = ui.width(), ui.height()
  -- (the code editor uses Tab for indenting, so keyboard navigation uses Ctrl+Tab there)
  ui.wants_tab = self.tab == "code" and not self.player and not (self.settings or self.timemachine or self.importer
    or self.snips or self.lib or self.tour or self.palette.open or shortcuts.open)
  ui.disabled = (self.settings or self.timemachine or self.importer or self.snips or self.lib or self.tour or self.palette.open or shortcuts.open)
    and true or false
  ui.rect("bg", 0, 0, W, H)
  local x, y, w, h = 0, TOP, W, H - TOP - STATUS
  if self.player and self.play_mode ~= "beside" then
    self:draw_game(x, y, w, h)
  else
    -- room is shared out so the editors always keep at least EDITOR_MIN: the game beside them shrinks first,
    -- and when the window is too small for the guide as well, the guide floats on top instead of squeezing
    local most = math.max(320, math.floor(w * 0.4))
    self.guide_w.w = math.max(320, math.min(self.guide_w.w, most))
    local gw = self.guide_w.w
    local game_min = self.player and 240 or 0
    local floating = self.show_guide and (w - gw - game_min < EDITOR_MIN)
    if self.show_guide and not floating then
      self.guide:draw(x + w - gw, y, gw, h)
      ui.resize_edge(self.guide_w, x + w - gw, y, h, "left", 320, most)
      w = w - gw
    end
    if floating then ui.cover(x + w - gw - 8, y, gw + 8, h) end
    if self.player then
      -- the game sits on the right; the editors get the rest
      self.game_w = self.game_w or { w = math.floor(w * 0.42) }
      local game_most = math.max(240, w - EDITOR_MIN)
      self.game_w.w = math.max(240, math.min(self.game_w.w, game_most))
      local pw = self.game_w.w
      self:draw_game(x + w - pw, y, pw, h)
      ui.resize_edge(self.game_w, x + w - pw, y, h, "left", 240, game_most)
      w = w - pw
    end
    self:draw_editors(x, y, w, h)
    if floating then
      ui.uncover()
      local fx = x + W - gw
      ui.rect(theme.hex("000000", 0.28), fx - 8, y, 8, h)
      self.guide:draw(fx, y, gw, h)
    end
  end
  self:draw_status(W, H)
  self:draw_topbar(W)
  ui.disabled = false
  if self.settings then self:draw_settings(W, H) end
  if self.timemachine then self:draw_time_machine(W, H) end
  if self.importer then self:draw_importer(W, H) end
  if self.snips then self:draw_snippets(W, H) end
  if self.lib then LibraryWindow.draw(self, W, H) end
  if self.tour then tour.draw(self, W, H) end
  self.palette:draw(W, H, self)
  shortcuts.draw(W, H)
end

function Workspace:draw_editors(x, y, w, h)
  if self.tab == "code" then
    -- the script list on the left (Ctrl+B hides it)
    if self.show_files then
      local fw = self.files_w.w
      self.files:draw(x, y, fw, h, self.code.name)
      if ui.collapse_button(false, x + fw - 28, y + 6, true, "Hide the script list (" .. keys.label_for("scripts") .. ")") then self.show_files = false end
      ui.resize_edge(self.files_w, x + fw, y, h, "right", 170, math.min(420, w * 0.4))
      x, w = x + fw, w - fw
    else
      -- folded away: a thin strip with a » to bring it back
      ui.rect("panel", x, y, 26, h)
      ui.rect("line", x + 25, y, 1, h)
      if ui.collapse_button(true, x + 2, y + 6, true, "Show the script list (" .. keys.label_for("scripts") .. ")") then self.show_files = true end
      x, w = x + 26, w - 26
    end
    local err_line = self.last_error and self.last_error.file == self.code.name and self.last_error.line or nil
    -- tabs for the scripts you have open
    if #self.open_tabs > 1 then
      self:draw_script_tabs(x, y, w)
      y, h = y + 30, h - 30
    end
    self.code.readonly = self.project.data.mode == "events" and self.code.name == "main.lua"
    if self.code.readonly then
      ui.rect("panel2", x, y, w, 40)
      ui.text("This code is written by the Events tab, so it's read-only here. Read along to see how each block works.",
              x + 16, y + 12, "text", theme.font("sans", 13))
      if ui.button("Switch to code", x + w - 160, y + 6, 146, 28, { style = "accent" }) then
        self.project.data.mode = "code"
        projects.save_data(self.project)
      end
      self.code:draw(x, y + 40, w, h - 40, err_line)
    else
      self.code:draw(x, y, w, h, err_line)
    end
  elseif self.tab == "sprites" then
    self.sprites:draw(x, y, w, h)
  elseif self.tab == "map" then
    self.map.anims = self.sprites.anims
    self.map:draw(x, y, w, h)
  elseif self.tab == "sfx" then
    self.sfx:draw(x, y, w, h)
  elseif self.tab == "music" then
    self.music:draw(x, y, w, h)
  elseif self.tab == "events" then
    self.events:draw(x, y, w, h, self)
  else
    self:draw_coming(self.tab, x, y, w, h)
  end
end

-- is a guide example (Run ▸) holding the keyboard?
function Workspace:example_has_keys()
  local r = self.show_guide and self.guide and self.guide.running
  return r and r.focus and not r.player.error
end

function Workspace:keypressed(key)
  if self.tour then return tour.keypressed(self, key) end
  if self.timemachine and key ~= "escape" then return end
  if self:example_has_keys() then
    if key == "escape" then self.guide.running.focus = false end
    return
  end
  local ctrl = ui.ctrl()
  local p = self.player
  local beside = p and self.play_mode == "beside"
  if keys.is("play_beside", key) then
    self:play("beside")
  elseif keys.is("play", key) then
    self:play(beside and "beside" or "full")
  elseif p and keys.is("screenshot", key) then self:screenshot()
  elseif p and keys.is("pause", key) then p:set_paused(not p.paused)
  elseif p and keys.is("step", key) then p:step()
  elseif p and keys.is("debug", key) then
    self.show_debug = not self.show_debug
  elseif p and keys.is("record", key) then
    if self.recording then self:stop_recording() elseif not self.gif_job then self:start_recording() end
  elseif key == "escape" and beside and p.focused then
    p.focused = false
  elseif key == "escape" and p and not beside then
    self:stop()
  elseif key == "escape" and self.timemachine then
    self.timemachine = nil
  elseif self.importer then
    if key == "escape" then self.importer = nil end
  elseif keys.is("library", key) and not p and not self.settings then
    if self.lib then LibraryWindow.keypressed(self, "escape") else LibraryWindow.open(self) end
  elseif self.lib then
    LibraryWindow.keypressed(self, key)
  elseif self.snips then
    if key == "escape" then self.snips = nil end
  elseif key == "escape" and self.settings then
    self.settings = false
  elseif keys.is("guide", key) then
    self.show_guide = not self.show_guide
  elseif keys.is("save", key) then
    self:save_all()
  elseif keys.is("scripts", key) and self.tab == "code" then
    self.show_files = not self.show_files
  elseif ctrl and tonumber(key) and TABS[tonumber(key)] then
    self:set_tab(TABS[tonumber(key)].id)
  elseif not p or (beside and not p.focused) then
    if self.tab == "code" then self.last_error = nil end
    local ed = self:editor()
    if ed and ed.keypressed then ed:keypressed(key) end
  end
end

function Workspace:textinput(t)
  if self.player and (self.play_mode ~= "beside" or self.player.focused) then return end
  if self:example_has_keys() then return end
  local ed = self:editor()
  if ed and ed.textinput then ed:textinput(t) end
end

return Workspace
