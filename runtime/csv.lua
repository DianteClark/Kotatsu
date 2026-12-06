-- Reading and writing CSV (the plain table format every spreadsheet can open). Used for text.csv, the
-- translations table: the first row names the columns (key, then one column per language).

local csv = {}

-- text -> list of rows, each a list of cells
function csv.parse(text)
  local rows, row, cell = {}, {}, {}
  local i, n = 1, #text
  local quoted = false
  while i <= n do
    local ch = text:sub(i, i)
    if quoted then
      if ch == '"' then
        if text:sub(i + 1, i + 1) == '"' then cell[#cell + 1] = '"'; i = i + 1
        else quoted = false end
      else
        cell[#cell + 1] = ch
      end
    elseif ch == '"' then
      quoted = true
    elseif ch == "," then
      row[#row + 1] = table.concat(cell); cell = {}
    elseif ch == "\n" or ch == "\r" then
      if ch == "\r" and text:sub(i + 1, i + 1) == "\n" then i = i + 1 end
      row[#row + 1] = table.concat(cell); cell = {}
      rows[#rows + 1] = row; row = {}
    else
      cell[#cell + 1] = ch
    end
    i = i + 1
  end
  if #cell > 0 or #row > 0 then
    row[#row + 1] = table.concat(cell)
    rows[#rows + 1] = row
  end
  -- (blank lines are skipped)
  local out = {}
  for _, r in ipairs(rows) do
    if not (#r == 1 and r[1] == "") then out[#out + 1] = r end
  end
  return out
end

local function cell(s)
  s = tostring(s or "")
  if s:find('[,"\r\n]') or s:match("^%s") or s:match("%s$") then return '"' .. s:gsub('"', '""') .. '"' end
  return s
end

-- list of rows -> text
function csv.write(rows)
  local lines = {}
  for _, r in ipairs(rows) do
    local cells = {}
    for i, c in ipairs(r) do cells[i] = cell(c) end
    lines[#lines + 1] = table.concat(cells, ",")
  end
  return table.concat(lines, "\n") .. "\n"
end

-- text.csv -> { langs = { "en", "fr" }, keys = { "hello", ... }, text = { en = { hello = "hi" }, ... } }
function csv.texts(raw)
  local rows = csv.parse(raw or "")
  local out = { langs = {}, keys = {}, text = {} }
  local head = rows[1]
  if not head then return out end
  for c = 2, #head do
    local lang = head[c]:gsub("^%s+", ""):gsub("%s+$", "")
    if lang ~= "" then out.langs[#out.langs + 1] = lang; out.text[lang] = {} end
  end
  for r = 2, #rows do
    local key = (rows[r][1] or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if key ~= "" then
      out.keys[#out.keys + 1] = key
      for c, lang in ipairs(out.langs) do
        local v = rows[r][c + 1]
        if v and v ~= "" then out.text[lang][key] = v end
      end
    end
  end
  return out
end

return csv
