-- The "Keyboard shortcuts" window: click a key, press the new one. Used by the home screen and the workspace.

local ui = require("ui.ui")
local theme = require("ui.theme")
local keys = require("app.keys")

local D = { open = false, waiting = nil, msg = nil }

function D.show() D.open, D.waiting, D.msg = true, nil, nil end

-- returns true when the window used the key (so nothing else reacts to it)
function D.keypressed(key)
  if not D.open then return false end
  if D.waiting then
    if key == "escape" then D.waiting = nil; return true end
    local combo = keys.combo(key)
    if not combo then return true end           -- just Ctrl or Shift so far: wait for the real key
    local ok, why = keys.set(D.waiting, combo)
    D.msg = (not ok) and why or nil
    D.waiting = nil
    return true
  end
  if key == "escape" then D.open = false end
  return true
end

function D.draw(W, H)
  if not D.open then return end
  local rowh = H < 640 and 30 or 36
  local cw, ch = math.min(560, W - 40), 130 + #keys.ACTIONS * rowh + 24
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  ui.text("Keyboard shortcuts", x + 24, y + 20, "text", theme.font("bold", 20))
  if ui.button("Close", x + cw - 100, y + 18, 76, 30) then D.open = false; D.waiting = nil end
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  local info = D.msg or (D.waiting and "Press the new key (Esc to cancel)…" or "Click a key to change it.")
  ui.text(info, x + 24, y + 58, D.msg and "bad" or "dim", f12, "left", cw - 48)
  local ry = y + 84
  for _, a in ipairs(keys.ACTIONS) do
    ui.text(theme.fit(a.label, f, cw - 230), x + 24, ry + (rowh - f:getHeight()) / 2, "text", f)
    local label = D.waiting == a.id and "press a key…" or keys.label_for(a.id)
    local extra = #keys.get(a.id) > 1 and ("  (or " .. keys.label(keys.get(a.id)[2]) .. ")") or ""
    if ui.button(label, x + cw - 190, ry + 3, 166, rowh - 6, { style = D.waiting == a.id and "accent" or "normal",
        font = theme.font(keys.changed(a.id) and "bold" or "sans", 13),
        tip = "Click, then press the key you'd like" .. extra }) then
      D.waiting, D.msg = a.id, nil
    end
    ry = ry + rowh
  end
  if ui.button("Back to the usual keys", x + 24, y + ch - 46, 190, 30, { font = f12 }) then
    keys.reset()
    D.msg, D.waiting = nil, nil
  end
end

return D
