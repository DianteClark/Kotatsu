-- The tidy side panel every tab uses: fold it away (« »), drag its edge to resize it, scroll it with the
-- wheel, and split it into sections that fold open and closed. Kotatsu remembers how you left them
-- (in settings.json, through ui.panel_store, which main.lua sets up).
--
--   local panel = Panel.new("sprites", 300)
--   local pw = panel:width(w)                     -- how much room it takes (26 when folded)
--   panel:draw(x + w - pw, y, pw, h, function(cx, cy, cw)
--     local open; open, cy = panel:section("sheet", "Sheet", cx, cy, cw)
--     if open then cy = cy + draw_the_sheet(cx, cy, cw) end
--     return cy                                   -- the bottom of everything (for scrolling)
--   end)

local ui = require("ui.ui")
local theme = require("ui.theme")

local Panel = {}
Panel.__index = Panel

local function store_get(key)
  return ui.panel_store and ui.panel_store.get(key)
end
local function store_set(key, value)
  if ui.panel_store then ui.panel_store.set(key, value) end
end

function Panel.new(id, default_w, min_w)
  local self = setmetatable({ id = id, min_w = min_w or 240, scroll = 0 }, Panel)
  self.size = { w = store_get(id .. ".w") or default_w or 300 }
  self.hidden = store_get(id .. ".hidden") == true
  self.open = {}
  return self
end

-- the room the panel takes inside an area this wide
function Panel:width(avail)
  if self.hidden then return 26 end
  self.most = math.max(self.min_w, math.floor(avail * 0.45))
  self.size.w = math.max(self.min_w, math.min(self.size.w, self.most))
  return self.size.w
end

function Panel:set_hidden(on)
  self.hidden = on
  store_set(self.id .. ".hidden", on or nil)
end

-- a section header (▾ Title). Returns open, and the y just below the header.
function Panel:section(key, title, x, y, w, opts)
  local full = self.id .. "." .. key
  if self.open[key] == nil then
    local saved = store_get(full)
    if saved == nil then self.open[key] = not (opts and opts.closed) else self.open[key] = saved end
  end
  local before = self.open[key]
  local open, below = ui.section(self.open, key, title, x, y, w, opts)
  if open ~= before then store_set(full, open) end
  return open, below
end

function Panel:draw(x, y, w, h, content)
  ui.rect("panel", x, y, w, h)
  ui.rect("line", x, y, 1, h)
  if self.hidden then
    if ui.collapse_button(true, x + 2, y + 6, false, "Show this panel") then self:set_hidden(false) end
    return
  end
  local was = self.size.dragging
  ui.resize_edge(self.size, x, y, h, "left", self.min_w, self.most or w)
  if was and not self.size.dragging then store_set(self.id .. ".w", self.size.w) end
  if ui.collapse_button(false, x + w - 28, y + 8, false, "Fold this panel away (more room to work)") then
    self:set_hidden(true)
    return
  end
  -- the content scrolls when it's taller than the panel
  local top = y + 6
  if ui.inside(x, y, w, h) and ui.wheel ~= 0 then self.scroll = self.scroll - ui.wheel * 40 end
  self.scroll = math.max(0, math.min(self.scroll, math.max(0, (self.content_h or 0) - (h - 12))))
  local sx, sy, sw, sh = love.graphics.getScissor()
  ui.intersect_scissor(x + 1, y, w - 1, h)
  local old_clip = ui.clip_rect
  ui.clip(x + 1, y, w - 1, h)
  -- (the first row leaves room for the » button)
  self.first_row_w = w - 24 - 34
  local bottom = content(x + 12, top - self.scroll, w - 24)
  self.content_h = (bottom or top) + self.scroll - top
  ui.clip_rect = old_clip
  love.graphics.setScissor(sx, sy, sw, sh)
  if self.content_h > h - 12 then
    local bh = math.max(30, (h - 12) * (h - 12) / self.content_h)
    local by = y + 6 + (h - 12 - bh) * self.scroll / (self.content_h - (h - 12))
    ui.rect(theme.a("dim", 0.35), x + w - 6, by, 4, bh, 2)
  end
end

return Panel
