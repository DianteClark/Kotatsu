-- Updates, inside Kotatsu: no website, no reinstalling.
--
-- The downloaded app is LÖVE (the engine, which rarely changes) + Kotatsu (a small .love file on top).
-- An update only downloads the newest kotatsu.love (about 1 MB) from GitHub Releases into the save folder:
--
--   updates/kotatsu-0.11.0.love   the new version
--   updates/current.txt           which file to start ("kotatsu-0.11.0.love")
--   updates/booting               written while a new version starts; if it's still there next time, that
--                                 version didn't make it to the home screen, so Kotatsu goes back to the
--                                 version that came with the app (see boot.lua)
--
-- Downloads run in a background thread so the window never freezes. Windows uses its own downloader
-- (urlmon, through LuaJIT's FFI) so no black console window pops up; Mac and Linux use curl.

local json = require("lib.json")
local projects = require("app.projects")

local updater = {}

updater.REPO = "DianteClark/Kotatsu"
updater.DIR = "updates"

-- "0.10.2" -> { 0, 10, 2 }; true when a is newer than b
function updater.newer(a, b)
  local function parts(v)
    local t = {}
    for n in tostring(v):gsub("^v", ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return t
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

-- the thread: fetch one URL into one file. Sends back true or an error message.
local FETCH = [=[
local url, out, channel = ...
local ok, err = pcall(function()
  if jit and jit.os == "Windows" then
    local ffi = require("ffi")
    ffi.cdef[[
      long URLDownloadToFileA(void *caller, const char *url, const char *file, unsigned long reserved, void *cb);
      int DeleteUrlCacheEntryA(const char *url);
    ]]
    pcall(function() ffi.load("wininet").DeleteUrlCacheEntryA(url) end)
    local hr = ffi.load("urlmon").URLDownloadToFileA(nil, url, out, 0, nil)
    if hr ~= 0 then error("download failed (" .. tostring(hr) .. ")") end
  else
    local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
    local cmd = "curl -fsSL -m 60 -o " .. q(out) .. " " .. q(url) .. " >/dev/null 2>&1"
    local r = os.execute(cmd)
    if r ~= 0 and r ~= true then error("download failed") end
  end
end)
channel:push(ok and true or tostring(err))
]=]

local function start_fetch(url, out)
  local channel = love.thread.newChannel()
  local th = love.thread.newThread(FETCH)
  th:start(url, out, channel)
  return { thread = th, channel = channel }
end

-- poll a running fetch: nil while busy, then true or an error message
local function poll(job)
  local r = job.channel:pop()
  if r ~= nil then return r end
  local err = job.thread:getError()
  if err then return err end
  return nil
end

-- (shared with the web exporter, which downloads the browser version of LÖVE the same way)
updater.fetch = start_fetch
updater.poll = poll

function updater.enabled()
  local s = projects.settings()
  return s.check_updates ~= false
end

function updater.set_enabled(on)
  local s = projects.settings()
  s.check_updates = on
  projects.save_settings(s)
end

-- only the downloaded app can update itself (running from source, you'd use git instead)
function updater.can_update()
  return love.filesystem.isFused()
end

-- state shared with the home screen:
--   status = "idle" | "checking" | "available" | "none" | "downloading" | "ready" | "error"
updater.state = { status = "idle" }

function updater.check(force)
  local st = updater.state
  if st.status == "checking" or st.status == "downloading" or st.status == "ready" then return end
  if not force then
    if not updater.enabled() then return end
    -- once a day is plenty
    local s = projects.settings()
    if s.last_update_check and os.time() - s.last_update_check < 20 * 3600 then
      if s.update_seen and updater.newer(s.update_seen.version, projects.VERSION) then
        st.status, st.version, st.url = "available", s.update_seen.version, s.update_seen.url
      end
      return
    end
  end
  love.filesystem.createDirectory(updater.DIR)
  local out = love.filesystem.getSaveDirectory() .. "/" .. updater.DIR .. "/latest.json"
  local url = "https://api.github.com/repos/" .. updater.REPO .. "/releases/latest?t=" .. os.time()
  st.status, st.job, st.kind = "checking", start_fetch(url, out), "check"
end

function updater.download()
  local st = updater.state
  if st.status ~= "available" then return end
  local name = "kotatsu-" .. st.version .. ".love"
  st.file = name
  local out = love.filesystem.getSaveDirectory() .. "/" .. updater.DIR .. "/" .. name .. ".part"
  st.status, st.job, st.kind = "downloading", start_fetch(st.url, out), "download"
end

-- read the release info GitHub sent back
local function read_release()
  local raw = love.filesystem.read(updater.DIR .. "/latest.json")
  local r = raw and json.decode(raw)
  if type(r) ~= "table" or not r.tag_name then return nil end
  for _, a in ipairs(r.assets or {}) do
    if a.name == "kotatsu.love" then return r.tag_name:gsub("^v", ""), a.browser_download_url end
  end
  return nil
end

-- is this downloaded file really Kotatsu, and the version we expect?
function updater.verify(path, version)
  local data = love.filesystem.read(path)
  if not data or data:sub(1, 2) ~= "PK" then return false end
  local mp = "update-check-" .. os.time()
  if not love.filesystem.mount(path, mp) then return false end
  local src = love.filesystem.read(mp .. "/app/projects.lua") or ""
  local has_main = love.filesystem.getInfo(mp .. "/main.lua") ~= nil
  love.filesystem.unmount(path)
  return has_main and src:find('VERSION = "' .. version .. '"', 1, true) ~= nil
end

-- call every frame while the home screen is up
function updater.update()
  local st = updater.state
  if not st.job then return end
  local r = poll(st.job)
  if r == nil then return end
  st.job = nil
  if st.kind == "check" then
    local s = projects.settings()
    s.last_update_check = os.time()
    if r ~= true then st.status, st.error = "error", "Couldn't reach GitHub (offline?)"; projects.save_settings(s); return end
    local version, url = read_release()
    if version and url and updater.newer(version, projects.VERSION) then
      st.status, st.version, st.url = "available", version, url
      s.update_seen = { version = version, url = url }
    else
      st.status = "none"
      s.update_seen = nil
    end
    projects.save_settings(s)
  else
    local part = updater.DIR .. "/" .. st.file .. ".part"
    if r ~= true or not updater.verify(part, st.version) then
      love.filesystem.remove(part)
      st.status, st.error = "error", "The download didn't work. Try again later."
      return
    end
    love.filesystem.write(updater.DIR .. "/" .. st.file, love.filesystem.read(part))
    love.filesystem.remove(part)
    love.filesystem.write(updater.DIR .. "/current.txt", st.file)
    -- tidy up older downloads
    for _, f in ipairs(love.filesystem.getDirectoryItems(updater.DIR)) do
      if f:match("^kotatsu%-.*%.love$") and f ~= st.file then love.filesystem.remove(updater.DIR .. "/" .. f) end
    end
    st.status = "ready"
  end
end

-- the new version made it to the home screen: it's safe to keep
function updater.started_ok()
  love.filesystem.remove(updater.DIR .. "/booting")
end

function updater.restart()
  love.event.quit("restart")
end

return updater
