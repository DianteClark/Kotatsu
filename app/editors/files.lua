-- The list of scripts on the left of the Code tab (Ctrl+B hides it).
--
-- Click a script to open it. Click a folder to open or close it.
-- "+ Script" and "+ Folder" make new ones (inside the folder you picked).
-- Pick something, then Rename or Delete at the bottom. Renaming to "enemies/slime" moves it into a folder.
-- Or drag a script (or a folder) onto a folder to move it there; drag it to empty space for the top level.

local ui = require("ui.ui")
local theme = require("ui.theme")
local scripts = require("app.scripts")

local Files = {}
Files.__index = Files

Files.WIDTH = 240
local ROW = 24

-- hooks: before() (save everything first), open(path), moved(map of old -> new), removed(list), is_dirty(path), say(msg)
function Files.new(dir, hooks)
  local self = setmetatable({ dir = dir, hooks = hooks, closed = {}, sel = "main.lua", scroll = 0 }, Files)
  self:refresh()
  return self
end

function Files:refresh() self.list = scripts.list(self.dir) end

-- the folder a new thing should go in, based on what's picked
function Files:target_folder()
  local s = self.sel
  if not s then return "" end
  for _, e in ipairs(self.list) do
    if e.path == s and e.folder then return s .. "/" end
  end
  local p = s:match("^(.*)/[^/]+$")
  return p and (p .. "/") or ""
end

function Files:start(kind)
  local text = ""
  if kind == "file" or kind == "folder" then text = self:target_folder() end
  if kind == "rename" then text = self.sel:gsub("%.lua$", "") end
  self.ask = { kind = kind, box = { text = text } }
  ui.focus = self.ask.box
end

function Files:finish()
  local a = self.ask
  self.ask = nil
  local say = self.hooks.say
  if a.kind == "file" or a.kind == "folder" then
    local name, why = scripts.clean_name(a.box.text, a.kind == "folder")
    if not name then say(why); return end
    local ok, err
    if a.kind == "file" then ok, err = scripts.create(self.dir, name) else ok, err = scripts.create_folder(self.dir, name) end
    if not ok then say(err); return end
    self:refresh()
    -- make sure the folders it's in are open, and open the new script
    local p = name
    while p do p = p:match("^(.*)/[^/]+$"); if p then self.closed[p] = nil end end
    self.sel = name
    if a.kind == "file" then self.hooks.open(name); say("Made " .. name) else say("Made folder " .. name) end
  elseif a.kind == "rename" then
    local is_folder = self:is_folder(self.sel)
    local name, why = scripts.clean_name(a.box.text, is_folder)
    if not name then say(why); return end
    self.hooks.before()
    local moved, err = scripts.rename(self.dir, self.sel, name)
    if not moved then say(err); return end
    self:refresh()
    self.sel = name
    self.hooks.moved(moved)
    say("Renamed to " .. name)
  end
end

function Files:is_folder(path)
  for _, e in ipairs(self.list) do if e.path == path then return e.folder end end
  return false
end

function Files:delete_selected()
  self.hooks.before()
  local removed, err = scripts.delete(self.dir, self.sel)
  if not removed then self.hooks.say(err); return end
  self.hooks.say("Deleted " .. self.sel)
  self:refresh()
  self.sel = "main.lua"
  self.hooks.removed(removed)
end

-- is this row hidden inside a closed folder?
function Files:hidden(e)
  local p = e.path:match("^(.*)/[^/]+$")
  while p do
    if self.closed[p] then return true end
    p = p:match("^(.*)/[^/]+$")
  end
  return false
end

-- dragging a script or folder to another folder
function Files:update_drag(x, top, w, bottom, drop, drop_y)
  local d = self.drag
  if not d then return end
  if ui.down then
    if not d.started and (math.abs(ui.mx - d.x0) > 6 or math.abs(ui.my - d.y0) > 6) then d.started = true end
    if d.started then
      ui.hand = true
      -- below the last row (or above the first) means the top level
      if not drop and ui.inside(x, top, w, bottom - top) then drop = "" end
      d.drop = drop
      if drop and drop_y then ui.border("accent", x + 4, drop_y, w - 8, ROW, 5)
      elseif drop == "" then ui.border("accent", x + 4, top, w - 8, bottom - top, 5) end
      local name = d.path:match("[^/]+$")
      local f = theme.font("sans", 13)
      ui.rect("panel2", ui.mx + 12, ui.my + 4, f:getWidth(name) + 16, 24, 6)
      ui.text(name, ui.mx + 20, ui.my + 8, "text", f)
    end
    return
  end
  -- let go
  self.drag = nil
  if not d.started then
    if d.folder then self.closed[d.path] = not self.closed[d.path] end
    return
  end
  local into = d.drop
  if into == nil then return end
  local parent = d.path:match("^(.*)/[^/]+$") or ""
  if into == parent or into == d.path then return end
  local base = d.path:match("[^/]+$")
  local to = into == "" and base or (into .. "/" .. base)
  local name, why = scripts.clean_name(to, d.folder)
  if not name then self.hooks.say(why); return end
  self.hooks.before()
  local moved, err = scripts.rename(self.dir, d.path, name)
  if not moved then self.hooks.say(err); return end
  self:refresh()
  if into ~= "" then self.closed[into] = nil end
  self.sel = name
  self.hooks.moved(moved)
  self.hooks.say(("Moved %s to %s"):format(base, into == "" and "the top" or into))
end

function Files:draw(x, y, w, h, open_path)
  ui.rect("panel", x, y, w, h)
  ui.rect("line", x + w - 1, y, 1, h)
  local f, fs = theme.font("sans", 13), theme.font("sans", 11)
  ui.text("SCRIPTS", x + 12, y + 10, "faint", theme.font("bold", 11))
  -- (the right 30 pixels of the header are kept for the « button that folds this list away)
  if ui.button("+ Script", x + w - 166, y + 6, 64, 22, { font = fs, tip = "Make a new script (in the folder you picked)" }) then self:start("file") end
  if ui.button("+ Folder", x + w - 98, y + 6, 62, 22, { font = fs, tip = "Make a new folder to keep scripts tidy" }) then self:start("folder") end

  -- the list (scrolls with the wheel)
  local top, bottom = y + 36, y + h - (self.sel and self.sel ~= "main.lua" and 80 or 46)
  if ui.inside(x, top, w, bottom - top) and ui.wheel ~= 0 then self.scroll = self.scroll - ui.wheel * ROW * 2 end
  local shown = {}
  for _, e in ipairs(self.list) do if not self:hidden(e) then shown[#shown + 1] = e end end
  self.scroll = math.max(0, math.min(self.scroll, #shown * ROW - (bottom - top)))
  ui.scissor(x, top, w, bottom - top)
  ui.clip(x, top, w, bottom - top)
  local drop, drop_y
  for i, e in ipairs(shown) do
    local ry = top + (i - 1) * ROW - self.scroll
    if ry > bottom then break end
    local ix = x + 10 + e.depth * 14
    local active = e.path == open_path
    local picked = e.path == self.sel
    local hover = ui.inside(x + 4, ry, w - 8, ROW)
    if active then ui.rect("bg", x + 4, ry, w - 8, ROW, 5)
    elseif picked or hover then ui.rect("hover", x + 4, ry, w - 8, ROW, 5) end
    if hover then ui.hand = true end
    if active then ui.rect("accent", x + 4, ry + 4, 3, ROW - 8, 1) end
    local label = e.name
    local colour = active and "text" or "dim"
    if e.folder then
      ui.text(self.closed[e.path] and "▸" or "▾", ix, ry + 4, "faint", f)
      ui.text(theme.fit(e.name, f, w - (ix - x) - 30), ix + 14, ry + 4, "accent2", f)
    else
      local dirty = self.hooks.is_dirty(e.path)
      label = theme.fit(label, f, w - (ix - x) - 30)
      ui.text(label, ix, ry + 4, colour, f)
      if dirty then theme.set("accent"); love.graphics.circle("fill", x + w - 16, ry + ROW / 2, 3.5) end
    end
    if ui.clicked(x + 4, math.max(ry, top), w - 8, ROW) then
      self.sel = e.path
      self.ask = nil
      -- (a folder opens or closes when you let go, so it can be dragged too)
      if not e.folder then self.hooks.open(e.path) end
      if e.path ~= "main.lua" then self.drag = { path = e.path, folder = e.folder, x0 = ui.mx, y0 = ui.my } end
    end
    -- where a dragged thing would land: in this folder, or in the folder this script is in
    if self.drag and self.drag.started and hover then
      drop = e.folder and e.path or (e.path:match("^(.*)/[^/]+$") or "")
      drop_y = ry
    end
  end
  ui.scissor()
  ui.clip()
  self:update_drag(x, top, w, bottom, drop, drop_y)

  -- bottom: a name box while making / renaming, or Rename / Delete for the picked thing
  local by = y + h - 44
  if self.ask then
    local a = self.ask
    local hint = ({ file = "new script name, then Enter", folder = "new folder name, then Enter",
                    rename = "new name, then Enter" })[a.kind]
    ui.text(hint .. "  (Esc cancels)", x + 10, by - 18, "faint", fs)
    ui.textbox(a.box, x + 8, by, w - 16, 34)
    if a.box.committed then a.box.committed = nil; self:finish()
    elseif ui.focus ~= a.box then self.ask = nil end
  elseif self.sel and self.sel ~= "main.lua" then
    if self.confirm == self.sel then
      local n = self:is_folder(self.sel) and scripts.count_in(self.dir, self.sel) or 0
      ui.text(n > 0 and ("Delete it and the %d script(s) inside?"):format(n) or "Delete it for good?",
              x + 10, by - 26, "bad", fs, "left", w - 20)
      if ui.button("Yes, delete", x + 8, by, (w - 24) / 2, 30, { font = fs }) then
        self.confirm = nil
        self:delete_selected()
      end
      if ui.button("Keep it", x + 16 + (w - 24) / 2, by, (w - 24) / 2, 30, { font = fs }) then self.confirm = nil end
    else
      ui.text(theme.fit(self.sel, fs, w - 20), x + 10, by - 26, "faint", fs)
      if ui.button("Rename", x + 8, by, (w - 24) / 2, 30, { font = fs }) then self:start("rename") end
      if ui.button("Delete", x + 16 + (w - 24) / 2, by, (w - 24) / 2, 30, { font = fs }) then self.confirm = self.sel end
    end
  else
    ui.text("Split your game into scripts and\nrun them with include(\"name\")", x + 10, by - 78, "faint", fs)
    if self.hooks.snippets and ui.icon_button("book", x + 8, by - 34, w - 16, 30, { label = "Snippets", style = "normal",
        tip = "Your own bits of code for every project, and Kotatsu's recipes" }) then
      self.hooks.snippets()
    end
    if self.hooks.import and ui.icon_button("copy", x + 8, by + 4, w - 16, 30, { label = "Bring in a script…", style = "normal",
        tip = "Copy scripts from one of your other projects into this one" }) then
      self.hooks.import()
    end
  end
end

return Files
