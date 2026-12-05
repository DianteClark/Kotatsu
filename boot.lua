-- Starting an updated Kotatsu (only in the downloaded app; see app/updater.lua).
--
-- If updates/current.txt names a newer kotatsu-<version>.love, we put that file in front of the built-in
-- one and start its main.lua instead. If the last update never reached the home screen, we go back to the
-- built-in version so a broken download can never lock you out.
-- Returns true when the updated version has been started.

local function newer(a, b)
  local function parts(v) local t = {}; for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end; return t end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    if (pa[i] or 0) ~= (pb[i] or 0) then return (pa[i] or 0) > (pb[i] or 0) end
  end
  return false
end

return function()
  if KOTATSU_UPDATED or not love.filesystem.isFused() then return false end
  local fs = love.filesystem
  if fs.getInfo("updates/booting") then
    -- the update didn't start properly last time: forget it
    local broken = fs.read("updates/current.txt")
    fs.remove("updates/booting")
    fs.remove("updates/current.txt")
    if broken then fs.remove("updates/" .. broken:gsub("%s+", "")) end
    fs.write("updates/rolled-back.txt", "yes")
    return false
  end
  local file = fs.read("updates/current.txt")
  if not file then return false end
  file = file:gsub("%s+", "")
  local version = file:match("^kotatsu%-([%d%.]+)%.love$")
  local built_in = (fs.read("app/projects.lua") or ""):match('VERSION = "([%d%.]+)"')
  if not (version and built_in and newer(version, built_in)) then return false end
  if not fs.mount("updates/" .. file, "", false) then return false end
  KOTATSU_UPDATED = version
  fs.write("updates/booting", version)
  -- if the new version crashes before it reaches the home screen, go back and restart by ourselves
  local default_handler = love.errorhandler or love.errhand
  love.errorhandler = function(msg)
    if fs.getInfo("updates/booting") then
      fs.remove("updates/booting")
      fs.remove("updates/current.txt")
      fs.write("updates/rolled-back.txt", tostring(msg))
      fs.unmount("updates/" .. file)
      fs.remove("updates/" .. file)
      return function() return "restart" end
    end
    return default_handler(msg)
  end
  local ok, err = pcall(function() fs.load("main.lua")() end)
  if not ok then error(err, 0) end
  return true
end
