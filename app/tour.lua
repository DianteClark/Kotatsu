-- The first-time tour: the first time you open a project, Kotatsu points at the main parts, one at a time.
-- Next (or Enter) goes on, Skip (or Esc) stops. "Take the tour" in the command palette shows it again.

local ui = require("ui.ui")
local theme = require("ui.theme")
local projects = require("app.projects")

local tour = {}

-- where each part is, given the window size (matches Workspace:draw_topbar)
local STEPS = {
  { title = "The parts of your game", text = "Code, sprites, the map, sound effects and music each have a tab. " ..
      "Ctrl+1 to Ctrl+6 jump between them.", rect = function(ws) return ws.tabs_rect end },
  { title = "Play", text = "Runs your game (F5 or Ctrl+R). Esc stops it. The little ◧ button plays it beside the editors, " ..
      "so you can change things while it runs.", rect = function(_, W) return { W - 112, 4, 104, 40 } end },
  { title = "The guide", text = "Read the guide, take lessons from your first line to Master Game Dev, get a jam idea, " ..
      "and keep notes for this project. F1 opens and closes it.", rect = function(_, W) return { W - 330, 4, 70, 40 } end },
  { title = "The Library", text = "Every sprite, sound and song in your project: give them names, see where they're used, " ..
      "share them as packs. Ctrl+L.", rect = function(_, W) return { W - 368, 4, 36, 40 } end },
  { title = "Settings", text = "Screen size, colours, the code limit, and exporting your game for the web, Windows or " ..
      "as a .love file.", rect = function(_, W) return { W - 222, 4, 104, 40 } end },
  { title = "Lost? Press Ctrl+Shift+P", text = "The command palette finds any command by typing a few letters of it. " ..
      "Have fun making things!", rect = nil },
}

function tour.wanted() return not projects.settings().toured end

function tour.start(ws) ws.tour = { step = 1 } end

local function finish(ws)
  ws.tour = nil
  local s = projects.settings()
  s.toured = true
  projects.save_settings(s)
end

function tour.keypressed(ws, key)
  if key == "escape" then finish(ws)
  elseif key == "return" or key == "kpenter" or key == "space" or key == "right" then
    if ws.tour.step >= #STEPS then finish(ws) else ws.tour.step = ws.tour.step + 1 end
  elseif key == "left" and ws.tour.step > 1 then ws.tour.step = ws.tour.step - 1 end
end

function tour.draw(ws, W, H)
  local t = ws.tour
  local st = STEPS[t.step]
  local r = st.rect and st.rect(ws, W, H)
  -- dim everything but the part we're talking about
  local dim = theme.hex("000000", 0.55)
  if r then
    ui.rect(dim, 0, 0, W, r[2])
    ui.rect(dim, 0, r[2] + r[4], W, H - r[2] - r[4])
    ui.rect(dim, 0, r[2], r[1], r[4])
    ui.rect(dim, r[1] + r[3], r[2], W - r[1] - r[3], r[4])
    ui.border("accent", r[1], r[2], r[3], r[4], 8)
  else
    ui.rect(dim, 0, 0, W, H)
  end
  -- the bubble: under the part (kept inside the window), or in the middle
  local bw = math.min(400, W - 40)
  local f, fb = theme.font("sans", 14), theme.font("bold", 17)
  local _, lines = f:getWrap(st.text, bw - 40)
  local bh = 70 + #lines * f:getHeight() + 50
  local bx, by
  if r then
    bx = math.max(20, math.min(W - bw - 20, r[1] + r[3] / 2 - bw / 2))
    by = r[2] + r[4] + 14
  else
    bx, by = (W - bw) / 2, (H - bh) / 2
  end
  ui.rect("panel", bx, by, bw, bh, 12)
  ui.border("accent", bx, by, bw, bh, 12)
  ui.text(st.title, bx + 20, by + 18, "text", fb)
  ui.text(st.text, bx + 20, by + 50, "dim", f, "left", bw - 40)
  local fy = by + bh - 46
  for i = 1, #STEPS do
    ui.rect(i == t.step and "accent" or "line", bx + 20 + (i - 1) * 14, fy + 12, 8, 8, 4)
  end
  local last = t.step == #STEPS
  local label = last and "Start making" or "Next"
  local nw = math.max(110, theme.font("bold", 14):getWidth(label) + 32)
  if ui.button(label, bx + bw - 20 - nw, fy, nw, 32, { style = "accent" }) then
    tour.keypressed(ws, "return")
  end
  if not last and ui.button("Skip tour", bx + bw - 20 - nw - 106, fy, 98, 32, { style = "ghost" }) then finish(ws) end
end

return tour
