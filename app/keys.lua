-- Keyboard shortcuts you can change (Home → Shortcuts, or the command palette).
--
-- Each action has one or more key combos, written like "ctrl+shift+f5". Your changes are kept in
-- Kotatsu's settings.json (keys = { play = "f10" }). The editors' own keys (Ctrl+Z, Ctrl+C...) stay as they are.

local ui = require("ui.ui")

local keys = {}

keys.ACTIONS = {
  { id = "play", label = "Play the game", default = { "f5", "ctrl+r" } },
  { id = "play_beside", label = "Play beside the editors", default = { "shift+f5", "ctrl+shift+r" } },
  { id = "save", label = "Save everything", default = { "ctrl+s" } },
  { id = "guide", label = "Open / close the guide", default = { "f1" } },
  { id = "palette", label = "Command palette", default = { "ctrl+shift+p" } },
  { id = "scripts", label = "Show / hide the script list", default = { "ctrl+b" } },
  { id = "library", label = "Library (sprites, sounds, songs, packs)", default = { "ctrl+l" } },
  { id = "screenshot", label = "Screenshot (while playing)", default = { "f6" } },
  { id = "pause", label = "Pause / resume (while playing)", default = { "f7" } },
  { id = "step", label = "Step one frame (while playing)", default = { "f8" } },
  { id = "record", label = "Record a GIF (while playing)", default = { "f9" } },
  { id = "debug", label = "Debug view (while playing)", default = { "f10" } },
}

local BY_ID = {}
for _, a in ipairs(keys.ACTIONS) do BY_ID[a.id] = a end

-- keys the editors already use, so they can't be taken
keys.TAKEN = {
  ["ctrl+z"] = "Undo", ["ctrl+y"] = "Redo", ["ctrl+shift+z"] = "Redo", ["ctrl+c"] = "Copy", ["ctrl+v"] = "Paste",
  ["ctrl+x"] = "Cut", ["ctrl+a"] = "Select all", ["ctrl+f"] = "Find", ["ctrl+h"] = "Replace", ["ctrl+d"] = "Edit all copies",
  ["ctrl+/"] = "Comment", ["ctrl+="] = "UI bigger", ["ctrl+-"] = "UI smaller", ["escape"] = "Stop / close",
  ["f3"] = "Find next", ["f12"] = "Go to definition",
}
for i = 1, 6 do keys.TAKEN["ctrl+" .. i] = "Switch tab" end

local MODS = { lctrl = true, rctrl = true, lshift = true, rshift = true, lalt = true, ralt = true, lgui = true, rgui = true }

-- the combo being pressed right now, e.g. "ctrl+shift+f5" (nil for a modifier on its own)
function keys.combo(key)
  if MODS[key] then return nil end
  local m = ui.mods or {}
  local parts = {}
  if ui.ctrl() then parts[#parts + 1] = "ctrl" end
  if m.lalt or m.ralt then parts[#parts + 1] = "alt" end
  if ui.shift() then parts[#parts + 1] = "shift" end
  parts[#parts + 1] = key
  return table.concat(parts, "+")
end

local function saved()
  local projects = require("app.projects")
  return projects.settings().keys or {}
end

-- the combos for an action (yours if you changed it, otherwise the usual ones)
function keys.get(id)
  local mine = saved()[id]
  if mine then return { mine } end
  return BY_ID[id] and BY_ID[id].default or {}
end

-- is this key press the shortcut for an action?
function keys.is(id, key)
  local c = keys.combo(key)
  if not c then return false end
  for _, k in ipairs(keys.get(id)) do
    if k == c then return true end
  end
  return false
end

-- "ctrl+shift+f5" -> "Ctrl+Shift+F5"
function keys.label(combo)
  if not combo or combo == "" then return "" end
  local out = {}
  for part in combo:gmatch("[^+]+") do
    out[#out + 1] = part:sub(1, 1):upper() .. part:sub(2)
  end
  if combo:sub(-1) == "+" then out[#out + 1] = "+" end
  return table.concat(out, "+")
end

function keys.label_for(id)
  return keys.label(keys.get(id)[1])
end

-- a key that types something (a letter, space...) can't be a shortcut without Ctrl or Alt
local function types_something(combo)
  if combo:find("ctrl+", 1, true) or combo:find("alt+", 1, true) then return false end
  local key = combo:gsub("^shift%+", "")
  if key:match("^f%d+$") then return false end
  return #key == 1 or key == "space" or key == "return" or key == "backspace" or key == "tab" or key == "delete"
    or key == "up" or key == "down" or key == "left" or key == "right" or key == "home" or key == "end"
end

-- change an action's key. Returns true, or false and why not.
function keys.set(id, combo)
  if types_something(combo) then
    return false, ("%s types in the code editor. Add Ctrl or Alt, or use an F key."):format(keys.label(combo))
  end
  if keys.TAKEN[combo] then return false, ("%s is already %s."):format(keys.label(combo), keys.TAKEN[combo]) end
  for _, a in ipairs(keys.ACTIONS) do
    if a.id ~= id then
      for _, k in ipairs(keys.get(a.id)) do
        if k == combo then return false, ("%s is already \"%s\"."):format(keys.label(combo), a.label) end
      end
    end
  end
  local projects = require("app.projects")
  local s = projects.settings()
  s.keys = s.keys or {}
  s.keys[id] = combo
  -- the same as the usual key? then just forget the change
  if BY_ID[id].default[1] == combo and #BY_ID[id].default == 1 then s.keys[id] = nil end
  projects.save_settings(s)
  return true
end

function keys.reset()
  local projects = require("app.projects")
  local s = projects.settings()
  s.keys = nil
  projects.save_settings(s)
end

function keys.changed(id) return saved()[id] ~= nil end

return keys
