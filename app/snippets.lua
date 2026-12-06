-- My snippets: your own pieces of code, kept in Kotatsu's folder so every project can use them.
--
-- Each snippet is a plain file: snippets/<name>.lua (share it by sending the file; drop it in that
-- folder to add one). Use them from the Snippets window (bottom of the script list), the command
-- palette, or by typing the name in the code editor and pressing Tab.

local snippets = {}

snippets.DIR = "snippets"

-- a name that works as a file name and can be typed: letters, numbers and _
function snippets.clean_name(name)
  name = (name or ""):gsub("%.lua$", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("[%s%-]+", "_"):gsub("[^%w_]", "")
  if name == "" then return nil, "Give it a name (letters, numbers and _)" end
  if #name > 40 then return nil, "That name is a bit long (40 letters at most)" end
  return name
end

function snippets.list()
  local out = {}
  love.filesystem.createDirectory(snippets.DIR)
  for _, f in ipairs(love.filesystem.getDirectoryItems(snippets.DIR)) do
    local name = f:match("^(.+)%.lua$")
    if name then
      local code = love.filesystem.read(snippets.DIR .. "/" .. f) or ""
      out[#out + 1] = { name = name, code = code, about = code:match("^%-%-%s*([^\n]+)") or "" }
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

function snippets.get(name)
  local path = snippets.DIR .. "/" .. name .. ".lua"
  if not love.filesystem.getInfo(path) then return nil end
  return love.filesystem.read(path)
end

-- returns the name it was saved as, or nil and why
function snippets.save(name, code, replace)
  local clean, why = snippets.clean_name(name)
  if not clean then return nil, why end
  if not code or code:match("^%s*$") then return nil, "There's no code to save (select some first)" end
  love.filesystem.createDirectory(snippets.DIR)
  if not replace and snippets.get(clean) then return nil, clean .. " already exists" end
  love.filesystem.write(snippets.DIR .. "/" .. clean .. ".lua", (code:gsub("\n*$", "")) .. "\n")
  return clean
end

function snippets.delete(name)
  return love.filesystem.remove(snippets.DIR .. "/" .. name .. ".lua")
end

function snippets.rename(old, new)
  local code = snippets.get(old)
  if not code then return nil, "can't find " .. old end
  local clean, why = snippets.clean_name(new)
  if not clean then return nil, why end
  if clean == old then return clean end
  if snippets.get(clean) then return nil, clean .. " already exists" end
  snippets.save(clean, code)
  snippets.delete(old)
  return clean
end

-- the code to put in at a cursor: every line after the first gets the line's indent
function snippets.indented(code, indent)
  code = code:gsub("\n*$", "")
  if indent == "" then return code end
  return (code:gsub("\n", "\n" .. indent))
end

return snippets
