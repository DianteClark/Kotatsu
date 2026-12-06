-- The Library window (the books button in the top bar, or Ctrl+L): every sprite, sound and song in the
-- project. Pick one to name it, see where it's used, copy the code for it, or delete it safely.
-- Also: make an asset pack from a few things, add a pack, and save the project as a template.

local ui = require("ui.ui")
local theme = require("ui.theme")
local assets = require("runtime.assets")
local audio = require("runtime.audio")
local music = require("runtime.music")
local json = require("lib.json")
local library = require("app.library")
local projects = require("app.projects")
local csv = require("runtime.csv")

local LW = {}

local PAGES = {
  { "sprites", "Sprites", "sprite" },
  { "sfx", "Sounds", "wave" },
  { "music", "Songs", "note" },
  { "text", "Text", "text" },
  { "packs", "Packs", "package" },
  { "templates", "Templates", "copy" },
}
local CALL = { sprites = 'spr("%s", x, y)', sfx = 'sfx("%s")', music = 'music("%s")' }

-- read everything again (after a change, or when it opens)
function LW.refresh(ws)
  local st = ws.lib
  ws:save_all(true)
  st.items = library.items(ws.project)
  local size = ws.project.data.sprite_size or 16
  local data = assets.load_sheet_data(ws.project.dir, assets.sheet_size_for(size))
  st.sheet = love.graphics.newImage(data)
  st.sheet:setFilter("nearest", "nearest")
  st.size, st.cols = size, data:getWidth() / size
  st.used = nil
end

function LW.open(ws, page)
  ws.lib = { page = page or "sprites", search = { text = "" }, name = { text = "" }, pack_name = { text = "" },
             template_name = { text = ws.project.data.name or "" }, scroll = 0 }
  LW.refresh(ws)
end

local function close(ws)
  if ws.lib and ws.lib.source then ws.lib.source:stop() end
  ws.lib = nil
end

local function select(st, it)
  st.sel, st.used, st.confirm, st.why = it and it.n, nil, false, nil
  st.name.text = it and (it.named and it.name or "") or ""
end

local function play(st, ws, kind, n)
  if st.source then st.source:stop(); st.source = nil end
  local data
  if kind == "sfx" then
    local def = audio.load_bank(ws.project.dir, json)[n]
    data = def and audio.length(def) > 0 and audio.render(def)
  else
    local m = music.load(ws.project.dir, json)
    data = music.render(m, music.song_from(m, n))
  end
  if data then
    st.source = love.audio.newSource(data, "static")
    st.source:play()
  end
end

function LW.draw(ws, W, H)
  local st = ws.lib
  local cw, ch = math.min(980, W - 40), math.min(620, H - 30)
  local x, y = math.floor((W - cw) / 2), math.floor((H - ch) / 2)
  ui.rect(theme.hex("000000", 0.45), 0, 0, W, H)
  ui.rect("panel", x, y, cw, ch, 14)
  ui.border("line", x, y, cw, ch, 14)
  ui.text("Library", x + 24, y + 20, "text", theme.font("bold", 20))
  if ui.icon_button("close", x + cw - 50, y + 16, 32, 32, { tip = "Close (Esc)" }) then close(ws); return end

  -- the pages, down the left
  local nx, ny, nw = x + 16, y + 64, 150
  local counts = { sprites = #st.items.sprites, sfx = #st.items.sfx, music = #st.items.music }
  for i, pg in ipairs(PAGES) do
    if i == 5 then ny = ny + 14; ui.rect("line", nx + 8, ny - 8, nw - 16, 1) end
    local on = st.page == pg[1]
    local label = pg[2] .. (counts[pg[1]] and ("  " .. counts[pg[1]]) or "")
    if ui.icon_button(pg[3], nx, ny, nw, 34, { label = label, style = on and "accent" or "ghost" }) and not on then
      st.page, st.scroll = pg[1], 0
      select(st, nil)
    end
    ny = ny + 38
  end
  local bx = nx + nw + 16
  ui.rect("line", bx - 8, y + 64, 1, ch - 84)
  local bw = x + cw - 24 - bx
  if st.page == "text" then return LW.draw_text(ws, bx, y + 64, bw, ch - 84) end
  if st.page == "packs" then return LW.draw_packs(ws, bx, y + 64, bw, ch - 84) end
  if st.page == "templates" then return LW.draw_templates(ws, bx, y + 64, bw, ch - 84) end
  LW.draw_things(ws, bx, y + 64, bw, ch - 84)
end

-- sprites, sounds or songs: a list in the middle, the chosen one on the right ------------------------------
function LW.draw_things(ws, x, y, w, h)
  local st = ws.lib
  local kind = st.page
  local f, f12, fb = theme.font("sans", 14), theme.font("sans", 12), theme.font("bold", 14)
  local lw = math.floor(w * 0.56)
  local rx, rw = x + lw + 20, w - lw - 20
  ui.textbox(st.search, x, y, lw, 30, "find by name…")
  local q = st.search.text:lower()
  local list = {}
  for _, it in ipairs(st.items[kind]) do
    if q == "" or it.name:lower():find(q, 1, true) then list[#list + 1] = it end
  end
  local picking = st.pick ~= nil
  local bottom = picking and 96 or 48
  local ly, lh = y + 40, h - 40 - bottom
  -- the list (a grid of pictures for sprites, rows for sounds and songs)
  local tile, row_h = 72, kind == "sprites" and 92 or 32
  local per_row = kind == "sprites" and math.max(1, math.floor(lw / tile)) or 1
  local rows = math.ceil(#list / per_row)
  if ui.inside(x, ly, lw, lh) and ui.wheel ~= 0 then st.scroll = st.scroll - ui.wheel * 40 end
  st.scroll = math.max(0, math.min(st.scroll, rows * row_h - lh))
  ui.scissor(x, ly, lw, lh)
  ui.clip(x, ly, lw, lh)
  local chosen
  for i, it in ipairs(list) do
    local col, r = (i - 1) % per_row, math.floor((i - 1) / per_row)
    local ix, iy = x + col * tile, ly + r * row_h - st.scroll
    local iw = kind == "sprites" and tile - 6 or lw
    local on = st.sel == it.n
    if on then chosen = it end
    if iy + row_h > ly and iy < ly + lh then
      if on or ui.inside(ix, iy, iw, row_h - 4) then ui.rect(on and "panel2" or "hover", ix, iy, iw, row_h - 4, 6) end
      if on then ui.rect("accent", ix, iy + 4, 3, row_h - 12, 2) end
      local ticked = picking and st.pick[kind][it.n]
      if kind == "sprites" then
        local sw, sh = it.w * st.size, it.h * st.size
        local scale = math.min(52 / sw, 52 / sh)
        local quad = love.graphics.newQuad((it.n % st.cols) * st.size, math.floor(it.n / st.cols) * st.size, sw, sh,
          st.sheet:getDimensions())
        ui.rect("bg", ix + 7, iy + 4, 52, 52, 4)
        love.graphics.setColor(1, 1, 1)
        love.graphics.draw(st.sheet, quad, ix + 7 + (52 - sw * scale) / 2, iy + 4 + (52 - sh * scale) / 2, 0, scale, scale)
        ui.text(theme.fit(it.name, f12, iw - 6), ix + 3, iy + 62, it.named and "text" or "faint", f12, "center", iw - 6)
      else
        ui.text(theme.fit(it.name, f, iw - 80), ix + (picking and 32 or 12), iy + 6, it.named and "text" or "dim", f)
        ui.text("#" .. it.n, ix, iy + 8, "faint", f12, "right", iw - 10)
      end
      if picking then
        ui.rect(ticked and "accent" or "bg", ix + 6, iy + 6, 18, 18, 4)
        ui.border("line", ix + 6, iy + 6, 18, 18, 4)
        if ticked then ui.text("✓", ix + 6, iy + 6, "bg", theme.font("bold", 13), "center", 18) end
      end
      if ui.clicked(ix, iy, iw, row_h - 4) then
        if picking then st.pick[kind][it.n] = not st.pick[kind][it.n] or nil end
        select(st, it)
        if kind ~= "sprites" and not picking then play(st, ws, kind, it.n) end
      end
    end
  end
  if #list == 0 then
    ui.text(q ~= "" and "Nothing has that name." or ("No " .. (kind == "sprites" and "sprites" or kind == "sfx" and "sounds" or "songs") ..
      " yet. Make some in their tab and they'll be here."), x + 4, ly + 8, "faint", f12, "left", lw - 8)
  end
  ui.scissor()
  ui.clip()

  -- under the list: make a pack from some of these
  local by = y + h - bottom + 10
  if picking then
    local n = 0
    for _, k in ipairs({ "sprites", "sfx", "music" }) do for _ in pairs(st.pick[k]) do n = n + 1 end end
    ui.text(("%d picked (from any page). Name the pack:"):format(n), x, by + 2, "dim", f12)
    ui.textbox(st.pack_name, x, by + 22, lw - 190, 32, "e.g. forest tiles")
    if ui.button("Save pack", x + lw - 182, by + 22, 100, 32, { style = "accent" }) or st.pack_name.committed then
      st.pack_name.committed = false
      local name = st.pack_name.text:gsub("^%s+", ""):gsub("%s+$", "")
      if n == 0 then ws:say("Tick a few things first")
      elseif name == "" then ws:say("Give the pack a name")
      else
        local picks = { sprites = {}, sfx = {}, music = {} }
        for _, k in ipairs({ "sprites", "sfx", "music" }) do
          for num in pairs(st.pick[k]) do picks[k][#picks[k] + 1] = num end
          table.sort(picks[k])
        end
        local path = library.save_pack(ws.project, picks, name)
        st.pick = nil
        ws:say("Saved the pack " .. path:match("[^/]+$") .. ": add it to any project from Library > Packs")
        return
      end
    end
    if ui.button("Cancel", x + lw - 74, by + 22, 74, 32) then st.pick = nil end
  else
    if ui.icon_button("package", x, by, lw, 34, { label = "Make a pack from some of these…", style = "normal",
        tip = "Tick sprites, sounds and songs, then save them as a pack to add to other projects" }) then
      st.pick = { sprites = {}, sfx = {}, music = {} }
    end
  end

  -- the chosen one
  if not chosen then
    ui.text(kind == "sprites" and "Pick a sprite to name it, see where it's used, or delete it."
      or "Pick one to hear it, name it, see where it's used, or delete it.", rx, y + 6, "faint", f, "left", rw)
    return
  end
  local cy = y
  if kind == "sprites" then
    local sw, sh = chosen.w * st.size, chosen.h * st.size
    local scale = math.max(1, math.floor(math.min(96 / sw, 96 / sh)))
    ui.rect("bg", rx, cy, 104, 104, 8)
    local quad = love.graphics.newQuad((chosen.n % st.cols) * st.size, math.floor(chosen.n / st.cols) * st.size, sw, sh,
      st.sheet:getDimensions())
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(st.sheet, quad, rx + (104 - sw * scale) / 2, cy + (104 - sh * scale) / 2, 0, scale, scale)
    ui.text(("sprite %d%s"):format(chosen.n, (chosen.w > 1 or chosen.h > 1) and ("  ·  " .. chosen.w .. "×" .. chosen.h) or ""),
      rx + 116, cy + 6, "dim", f12, "left", rw - 116)
    cy = cy + 116
  else
    ui.text((kind == "sfx" and "sound %d" or "song from pattern %d"):format(chosen.n), rx, cy + 6, "dim", f12)
    if ui.icon_button("play", rx + rw - 90, cy, 90, 30, { label = "Play" }) then play(st, ws, kind, chosen.n) end
    cy = cy + 44
  end
  ui.text("Name", rx, cy, "dim", f12)
  ui.textbox(st.name, rx, cy + 18, rw - 84, 32, chosen.name)
  if ui.button("Rename", rx + rw - 76, cy + 18, 76, 32) or st.name.committed then
    st.name.committed = false
    local new = st.name.text:gsub("^%s+", ""):gsub("%s+$", "")
    if new == "" then new = assets.AUTO[kind] .. chosen.n end
    local ok, res = library.rename(ws.project, kind, chosen.n, new)
    if ok then
      ws:reload_everything()
      LW.refresh(ws)
      st.why = nil
      ws:say(res > 0 and ("Renamed, and changed %d place%s in your code"):format(res, res == 1 and "" or "s") or "Renamed")
      return
    end
    st.why = res
  end
  cy = cy + 56
  if st.why then
    ui.text(st.why, rx, cy, "bad", f12, "left", rw)
    cy = cy + 34
  end
  -- the code to use it
  local code = CALL[kind]:format(chosen.name)
  ui.rect("bg", rx, cy, rw, 32, 6)
  ui.text(theme.fit(code, theme.font("mono", 13), rw - 70), rx + 10, cy + 8, "text", theme.font("mono", 13))
  if ui.button("Copy", rx + rw - 58, cy + 3, 54, 26, { font = f12, tip = "Copy this code" }) then
    love.system.setClipboardText(code)
    ws:say("Copied")
  end
  cy = cy + 46
  -- where it's used
  st.used = st.used or library.used_by(ws.project, kind, chosen.n)
  ui.text(#st.used == 0 and "Not used anywhere yet" or "Used in", rx, cy, #st.used == 0 and "faint" or "dim", fb)
  cy = cy + 24
  local del_y = y + h - 48
  for i, u in ipairs(st.used) do
    if cy + 24 > del_y - 8 then
      ui.text(("…and %d more"):format(#st.used - i + 1), rx + 8, cy, "faint", f12)
      break
    end
    if u.file then
      if ui.button(theme.fit(u.text, f12, rw - 24) .. " ▸", rx, cy, rw, 24, { style = "ghost", font = f12, align = "left",
          tip = "Open the script at this line" }) then
        close(ws)
        ws:open_script(u.file, u.line)
        return
      end
    else
      ui.text(theme.fit(u.text, f12, rw - (u.map and 150 or 16)), rx + 8, cy + 4, "text", f12)
      if u.map and not st.cleared then
        st.cleared = true          -- (one button takes it off every scene's map)
        if ui.button("Take off the map", rx + rw - 140, cy, 140, 24, { font = f12,
            tip = "Remove every tile of this sprite from the map, in every scene (the sprite stays). Undo with the time machine." }) then
          local n = library.clear_from_map(ws.project, chosen.n)
          ws:reload_everything()
          st.used = nil
          ws:say(("Took %d tile%s off the map"):format(n, n == 1 and "" or "s"))
        end
      end
    end
    cy = cy + 26
  end
  st.cleared = nil
  -- delete (asks first if it's used somewhere)
  local label = st.confirm and "Yes, delete it" or "Delete"
  if ui.button(label, rx + rw - 140, del_y + 10, 140, 34, { style = st.confirm and "danger" or "normal",
      tip = "A copy of the project goes in the time machine first" }) then
    if #st.used > 0 and not st.confirm then
      st.confirm = true
    else
      library.delete(ws.project, kind, chosen.n)
      ws:reload_everything()
      LW.refresh(ws)
      select(st, nil)
      ws:say("Deleted (it's in the time machine if you want it back)")
      return
    end
  end
  if st.confirm then
    ui.text(("Still used in %d place%s."):format(#st.used, #st.used == 1 and "" or "s"), rx, del_y + 18, "bad", f12, "left", rw - 150)
  end
end

-- text: every line of text in the game, in every language (text.csv; t("key") in code) ------------------
local function text_rows(ws)
  local path = ws.project.dir .. "/text.csv"
  local raw = love.filesystem.getInfo(path) and love.filesystem.read(path) or nil
  local rows = raw and csv.parse(raw) or {}
  if #rows == 0 then rows = { { "key", "en" } } end
  local cols = #rows[1]
  for _, r in ipairs(rows) do for c = 1, cols do r[c] = r[c] or "" end end
  return rows
end
local function save_text(ws, rows)
  love.filesystem.write(ws.project.dir .. "/text.csv", csv.write(rows))
end

function LW.draw_text(ws, x, y, w, h)
  local st = ws.lib
  local f, f12, fb = theme.font("sans", 13), theme.font("sans", 12), theme.font("bold", 12)
  st.rows = st.rows or text_rows(ws)
  local rows = st.rows
  ui.text('Every line of text in your game, in every language. In code: t("key"). Put {1}, {2} where values go: ' ..
    't("hello", name). Opens in any spreadsheet too (text.csv).', x, y, "dim", f12, "left", w)
  local cy = y + 40
  -- add a line / a language
  if ui.icon_button("plus", x, cy, 120, 30, { label = "Line", style = "accent", tip = "Add a line of text" }) then
    local n = #rows
    local key = "line_" .. n
    local taken = {}
    for r = 2, #rows do taken[rows[r][1]] = true end
    while taken[key] do n = n + 1; key = "line_" .. n end
    local row = { key }
    for c = 2, #rows[1] do row[c] = "" end
    rows[#rows + 1] = row
    save_text(ws, rows)
    st.cell = { r = #rows, c = 1, box = { text = key } }
    ui.focus = st.cell.box
  end
  st.lang_box = st.lang_box or { text = "" }
  ui.textbox(st.lang_box, x + w - 250, cy, 140, 30, "language: fr, es…")
  if ui.icon_button("plus", x + w - 104, cy, 104, 30, { label = "Language", tip = "Add a column for another language" })
      or st.lang_box.committed then
    st.lang_box.committed = false
    local code = st.lang_box.text:gsub("[^%w_%-]", "")
    local exists = false
    for c = 2, #rows[1] do if rows[1][c] == code then exists = true end end
    if code ~= "" and not exists then
      rows[1][#rows[1] + 1] = code
      for r = 2, #rows do rows[r][#rows[1]] = "" end
      save_text(ws, rows)
      st.lang_box.text = ""
    end
  end
  cy = cy + 42
  -- the table
  local cols = #rows[1]
  local cw = math.floor((w - 30) / cols)
  local rh = 30
  for c = 1, cols do
    ui.text(theme.fit(c == 1 and "KEY" or rows[1][c]:upper(), fb, cw - 10), x + (c - 1) * cw + 6, cy, "accent", fb)
  end
  cy = cy + 20
  ui.rect("line", x, cy, w, 1)
  local top, view = cy + 4, y + h - cy - 8
  st.tscroll = st.tscroll or 0
  if ui.inside(x, top, w, view) and ui.wheel ~= 0 then st.tscroll = st.tscroll - ui.wheel * 30 end
  st.tscroll = math.max(0, math.min(st.tscroll, (#rows - 1) * rh - view))
  ui.scissor(x, top, w, view)
  ui.clip(x, top, w, view)
  if #rows == 1 then ui.text("No text yet: press + Line.", x + 6, top + 8, "faint", f) end
  for r = 2, #rows do
    local ry = top + (r - 2) * rh - st.tscroll
    if ry + rh > top and ry < top + view then
      local hover = ui.inside(x, ry, w, rh)
      if hover then ui.rect("hover", x, ry, w, rh, 4) end
      for c = 1, cols do
        local cx = x + (c - 1) * cw
        local editing = st.cell and st.cell.r == r and st.cell.c == c
        if editing then
          ui.textbox(st.cell.box, cx + 2, ry + 1, cw - 4, rh - 2)
          if st.cell.box.committed or ui.focus ~= st.cell.box then
            local v = st.cell.box.text
            if c == 1 then v = v:gsub("[^%w_%.%-]", "_") end
            if not (c == 1 and v == "") then rows[r][c] = v end
            save_text(ws, rows)
            st.cell = nil
          end
        else
          local v = rows[r][c]
          ui.text(theme.fit(v ~= "" and v or "…", c == 1 and theme.font("mono", 12) or f, cw - 12), cx + 6, ry + 7,
            v ~= "" and (c == 1 and "accent2" or "text") or "faint", c == 1 and theme.font("mono", 12) or f)
          if ui.clicked(cx, ry, cw, rh) then
            st.cell = { r = r, c = c, box = { text = v } }
            ui.focus = st.cell.box
          end
        end
      end
      if hover and ui.icon_button("trash", x + w - 28, ry + 3, 24, 24, { style = "ghost", tip = "Delete this line" }) then
        table.remove(rows, r)
        save_text(ws, rows)
        st.cell = nil
        break
      end
    end
  end
  ui.scissor()
  ui.clip()
end

-- packs ------------------------------------------------------------------------------------------------
function LW.draw_packs(ws, x, y, w, h)
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  ui.text("A pack is a few sprites, sounds and songs (with their names) to add to any project. Make one from the " ..
    "Sprites, Sounds or Songs pages. Send the .kpack file to a friend; they drop it on Kotatsu to add it.", x, y, "dim", f12, "left", w)
  local cy = y + 56
  local list = library.pack_list()
  if #list == 0 then ui.text("No packs yet.", x, cy, "faint", f) end
  for _, name in ipairs(list) do
    ui.rect("bg", x, cy, w, 44, 8)
    love.graphics.setColor(theme.c.dim)
    require("ui.icons").draw("package", x + 12, cy + 12, 20)
    ui.text(theme.fit(name, f, w - 220), x + 42, cy + 13, "text", f)
    if ui.button("Add to this project", x + w - 170, cy + 7, 160, 30, { style = "accent", font = f12 }) then
      local sum, why = library.add_pack(ws.project, library.PACKS .. "/" .. name .. ".kpack")
      if sum then
        ws:reload_everything()
        LW.refresh(ws)
        ws:say(("Added %d sprite%s, %d sound%s and %d song%s%s"):format(sum.sprites, sum.sprites == 1 and "" or "s",
          sum.sfx, sum.sfx == 1 and "" or "s", sum.music, sum.music == 1 and "" or "s",
          sum.full and " (some didn't fit: the project is full)" or ""))
      else
        ws:say(why)
      end
    end
    cy = cy + 50
    if cy > y + h - 100 then break end
  end
  if ui.icon_button("folder", x, y + h - 40, 220, 34, { label = "Open packs folder", style = "normal" }) then
    love.filesystem.createDirectory(library.PACKS)
    projects.open_in_os(love.filesystem.getSaveDirectory() .. "/" .. library.PACKS)
  end
end

-- templates --------------------------------------------------------------------------------------------
function LW.draw_templates(ws, x, y, w, h)
  local st = ws.lib
  local f, f12 = theme.font("sans", 14), theme.font("sans", 12)
  ui.text("A template is a whole project to start new ones from: your favourite setup, a platformer base, a " ..
    "jam starter. Templates show up when you make a New Project on the home screen.", x, y, "dim", f12, "left", w)
  local cy = y + 56
  ui.textbox(st.template_name, x, cy, w - 210, 34, "template name")
  if ui.button("Save as a template", x + w - 200, cy, 200, 34, { style = "accent" }) or st.template_name.committed then
    st.template_name.committed = false
    local name = st.template_name.text:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then ws:say("Give the template a name")
    else
      ws:save_all(true)
      library.save_template(ws.project, name)
      ws:say("Saved the template \"" .. name .. "\": it's in New Project on the home screen")
    end
  end
  cy = cy + 52
  local list = library.templates()
  ui.text(#list == 0 and "No templates yet." or "Your templates", x, cy, #list == 0 and "faint" or "dim", theme.font("bold", 13))
  cy = cy + 24
  for _, t in ipairs(list) do
    ui.rect("bg", x, cy, w, 40, 8)
    ui.text(theme.fit(t.name, f, w - 120), x + 14, cy + 11, "text", f)
    if ui.button("Delete", x + w - 90, cy + 5, 80, 30, { font = f12, tip = "Delete this template (your projects stay)" }) then
      library.delete_template(t.id)
    end
    cy = cy + 46
    if cy > y + h - 40 then break end
  end
end

function LW.keypressed(ws, key)
  if key == "escape" then close(ws) end
end

return LW
