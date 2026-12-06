-- Run buttons in the guide: a code example runs in a little sandbox, right inside the guide.
--
-- The sandbox is a throwaway folder (guide-run/ in the save folder) with a copy of your project's sprites,
-- map, sounds and music, plus the example as main.lua. So `spr(1, ...)` draws *your* sprite 1, and your
-- own project is never touched. A short example with no _draw of its own (like `circfill(60, 60, 20, 8)`)
-- is put inside one, so it shows up.

local Player = require("runtime.player")

local run = {}
run.DIR = "guide-run"

local DRAWS = { "cls", "print", "spr", "sspr", "circ", "circfill", "rect", "rectfill", "line", "pset", "map", "oval", "ovalfill" }

local function defines(code, name) return code:find("function%s+" .. name .. "%f[^%w_]") ~= nil end

-- is there anything to see if we run this? A whole game with a _draw, or drawing commands at the top level
-- (not inside a function or a class, and not a sketch with "..." standing in for code)
function run.runnable(code)
  if defines(code, "_draw") then return true end
  if code:find("%.%.%.") or defines(code, "_update") or defines(code, "_update60") then return false end
  for line in (code .. "\n"):gmatch("(.-)\n") do
    if not line:match("^%s") and not line:match("^function") and not line:match("^local%s+function") then
      for _, f in ipairs(DRAWS) do
        if line:find("%f[%w_]" .. f .. "%s*%(") then return true end
      end
    end
  end
  return false
end

-- the example as a game: unchanged if it has its own _init/_update/_draw, otherwise drawn every frame
function run.wrap(code)
  for _, f in ipairs({ "_draw", "_update", "_update60", "_init" }) do
    if defines(code, f) then return code end
  end
  local body = ("\n" .. code:gsub("\n*$", "")):gsub("\n", "\n  ")
  return "function _draw()\n  cls(1)" .. body .. "\nend\n"
end

local function clear(dir)
  for _, name in ipairs(love.filesystem.getDirectoryItems(dir)) do
    local p = dir .. "/" .. name
    if love.filesystem.getInfo(p, "directory") then clear(p) end
    love.filesystem.remove(p)
  end
end

local SKIP = { ["main.lua"] = true, ["thumb.png"] = true, ["project.json"] = true }

local function copy(from, to)
  love.filesystem.createDirectory(to)
  for _, name in ipairs(love.filesystem.getDirectoryItems(from)) do
    local src, dst = from .. "/" .. name, to .. "/" .. name
    local info = love.filesystem.getInfo(src)
    if info and info.type == "directory" then
      if name == "scenes" then copy(src, dst) end          -- (history and the like stay behind)
    elseif info and not SKIP[name] then
      local data = love.filesystem.read(src)
      if data then love.filesystem.write(dst, data) end
    end
  end
end

-- start the example: returns a Player (check player.error for a mistake in the example)
function run.start(project, code)
  love.filesystem.createDirectory(run.DIR)
  clear(run.DIR)
  if project and project.dir then copy(project.dir, run.DIR) end
  love.filesystem.write(run.DIR .. "/main.lua", run.wrap(code))
  local data = {}
  for k, v in pairs(project and project.data or {}) do data[k] = v end
  return Player.new({ id = "guide-example", dir = run.DIR, data = data, name = "guide example" })   -- (its own saves, too)
end

return run
