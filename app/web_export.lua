-- Exporting a game for the web: it plays in a browser, ready to upload to itch.io.
--
-- This uses love.js (LÖVE turned into WebAssembly, MIT licence, github.com/Davidobot/love.js). It's about
-- 5 MB, so instead of making every Kotatsu download bigger, Kotatsu fetches it the first time you export
-- for the web and keeps it in the save folder (web-runtime/). After that it works offline.
--
-- What the export makes (exports/<game>-web/ and a matching .zip for itch.io):
--   index.html  the page (a cozy one, made by Kotatsu)
--   love.js, love.wasm   LÖVE for browsers
--   game.js     tells love.js where the game is inside game.data
--   game.data   the game itself (the same .love file as "Export .love", made for LÖVE 11.4)

local json = require("lib.json")
local zip = require("lib.zip")
local export = require("app.export")
local updater = require("app.updater")

local web = {}
web.VERSION = "11.4.1"
web.URL = "https://registry.npmjs.org/love.js/-/love.js-" .. web.VERSION .. ".tgz"
web.DIR = "web-runtime"
local NEEDED = { "love.js", "love.wasm", "game.js" }

function web.ready()
  for _, f in ipairs(NEEDED) do
    if not love.filesystem.getInfo(web.DIR .. "/" .. f) then return false end
  end
  return true
end

-- pull the three files we need out of the downloaded .tgz (a gzip'd tar file)
function web.unpack(tgz)
  local ok, tar = pcall(love.data.decompress, "string", "gzip", tgz)
  if not ok then return false, "the download was broken" end
  local want = {
    ["package/src/compat/love.js"] = "love.js",
    ["package/src/compat/love.wasm"] = "love.wasm",
    ["package/src/game.js"] = "game.js",
  }
  local pos, found = 1, 0
  love.filesystem.createDirectory(web.DIR)
  while pos + 512 <= #tar do
    local header = tar:sub(pos, pos + 511)
    local name = header:sub(1, 100):gsub("%z.*$", "")
    if name == "" then break end
    local prefix = header:sub(346, 500):gsub("%z.*$", "")
    if prefix ~= "" then name = prefix .. "/" .. name end
    local size = tonumber((header:sub(125, 136):gsub("%z.*$", ""):gsub("%s", "")), 8) or 0
    local data_start = pos + 512
    if want[name] then
      love.filesystem.write(web.DIR .. "/" .. want[name], tar:sub(data_start, data_start + size - 1))
      found = found + 1
    end
    pos = data_start + math.ceil(size / 512) * 512
  end
  return found == 3, (found ~= 3) and "the download didn't have love.js in it" or nil
end

-- start downloading love.js (once). Returns a job to poll with web.poll()
function web.download()
  love.filesystem.createDirectory(web.DIR)
  local out = love.filesystem.getSaveDirectory() .. "/" .. web.DIR .. "/lovejs.tgz"
  return updater.fetch(web.URL, out)
end

-- nil while downloading, then true or an error message
function web.poll(job)
  local r = updater.poll(job)
  if r == nil then return nil end
  if r ~= true then return "couldn't download love.js (offline?)" end
  local tgz = love.filesystem.read(web.DIR .. "/lovejs.tgz")
  local ok, why = web.unpack(tgz or "")
  love.filesystem.remove(web.DIR .. "/lovejs.tgz")
  return ok and true or why
end

-- a friendly little page around the game
local PAGE = [[<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%TITLE%</title>
<style>
  html, body { margin: 0; height: 100%; background: #1e1a24; color: #f4e9d8; font-family: sans-serif; }
  body { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 12px; }
  canvas { image-rendering: pixelated; image-rendering: crisp-edges; border-radius: 6px; outline: none; }
  #loading { color: #ffcf8a; }
  .foot { color: #6f6577; font-size: 12px; }
  .foot a { color: #a89cae; }
</style>
</head>
<body>
<div id="loading">loading %TITLE%…</div>
<canvas id="canvas" width="%W%" height="%H%" oncontextmenu="event.preventDefault()" tabindex="1"></canvas>
<div class="foot">made with <a href="https://github.com/DianteClark/Kotatsu">Kotatsu</a> · click the game, then play · F11: full screen</div>
<script>
  window.addEventListener("keydown", function (e) {
    if ([32, 37, 38, 39, 40].indexOf(e.keyCode) > -1) e.preventDefault();   // arrows and space are for the game
  }, false);
  var Module = {
    arguments: ["./game.love"],
    INITIAL_MEMORY: %MEMORY%,
    printErr: console.error.bind(console),
    canvas: document.getElementById("canvas"),
    setStatus: function (text) {
      document.getElementById("loading").textContent = text || "";
      if (!text) document.getElementById("loading").style.display = "none";
    },
    totalDependencies: 0,
    monitorRunDependencies: function (left) {
      this.totalDependencies = Math.max(this.totalDependencies, left);
    },
  };
  window.onerror = function (msg) { document.getElementById("loading").textContent = "Oops: " + msg; };
</script>
<script src="game.js"></script>
<script async src="love.js" onload="Love(Module)"></script>
</body>
</html>
]]

-- make the web version of a project. Returns the folder, the zip, or nil + why
function web.build(project)
  if not web.ready() then return nil, "love.js isn't downloaded yet" end
  local data = export.build_love(project, "11.4")
  local name = project.id .. "-web"
  local dir = "exports/" .. name
  love.filesystem.createDirectory(dir)
  -- game.js: love.js's loader, told where game.love sits inside game.data
  local meta = json.encode({
    package_uuid = ("%08x-kotatsu-%d"):format(math.random(0, 0x7fffffff), os.time()),
    remote_package_size = #data,
    files = { { filename = "/game.love", crunched = 0, start = 0, ["end"] = #data, audio = false } },
  })
  local loader = love.filesystem.read(web.DIR .. "/game.js")
  loader = loader:gsub("{{{create_file_paths}}}", ""):gsub("{{{metadata}}}", function() return meta end)
  local w, h = (project.data.width or 480) * 2, (project.data.height or 270) * 2
  local title = (project.data.name or project.id):gsub("[<>&\"%%]", "")
  local fill = { TITLE = title, W = tostring(w), H = tostring(h), MEMORY = tostring(math.max(64 * 1024 * 1024, #data * 4)) }
  local page = PAGE:gsub("%%(%u+)%%", function(k) return fill[k] end)
  local files = {
    { name = "index.html", data = page },
    { name = "game.js", data = loader },
    { name = "game.data", data = data },
    { name = "love.js", data = love.filesystem.read(web.DIR .. "/love.js") },
    { name = "love.wasm", data = love.filesystem.read(web.DIR .. "/love.wasm") },
  }
  for _, f in ipairs(files) do love.filesystem.write(dir .. "/" .. f.name, f.data) end
  -- the same files in one .zip: itch.io wants exactly this ("index.html" at the top)
  love.filesystem.write("exports/" .. name .. ".zip", zip.build(files))
  return dir, "exports/" .. name .. ".zip"
end

return web
