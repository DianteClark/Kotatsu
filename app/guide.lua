-- The Guide inside Kotatsu: reads docs/GUIDE.md and splits it into chapters you can read beside your work.
-- Also: searching the guide, and jam ideas (a random theme + twist + limit to get you started).
--
-- A chapter is { title = "4. Deciding: if, then, else", part = "Part 1: Lua from zero", blocks = {...}, text = "..." }.
-- Blocks are the pieces of a chapter, in order:
--   { kind = "p", text = "..." }            a paragraph
--   { kind = "li", text = "...", n = "1." } a list item (n is set for numbered lists)
--   { kind = "h", text = "..." }            a small heading inside a chapter (### ...)
--   { kind = "quote", text = "..." }        a > note
--   { kind = "code", text = "...", lang = "lua", snippet = true }   (```lua snippet: a piece of a bigger game, no Run)
--   { kind = "table", rows = { { "a", "b" }, ... } }   (the first row is the header)
--   { kind = "hr" }

local guide = {}

guide.FILE = "docs/GUIDE.md"

-- the app's fonts don't have emoji, so swap the guide's few emoji for symbols they do have
-- (written as byte codes, so this file only holds characters the app can draw)
local EMOJI = {
  ["\240\159\167\161"] = "♥", ["\240\159\142\174"] = "▸", ["\226\152\149"] = "☺", ["\226\173\144"] = "★", ["\226\156\168"] = "✦", ["\240\159\146\161"] = "★",
  ["\226\154\160\239\184\143"] = "!", ["\226\154\160"] = "!", ["\226\156\133"] = "✓", ["\226\157\140"] = "✗", ["\240\159\145\137"] = "→", ["\240\159\142\137"] = "✦",
}

function guide.clean(s)
  for k, v in pairs(EMOJI) do s = s:gsub(k, v) end
  s = s:gsub("\239\184\143", "")                     -- the invisible "show as emoji" mark
  s = s:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "")  -- any other emoji: leave it out
  return s
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- turn the whole guide into a list of chapters
function guide.parse(md)
  md = guide.clean(md:gsub("\r\n", "\n"))
  local chapters = {}
  local part = nil
  local ch = { title = "Welcome", part = nil, blocks = {} }
  local para = nil
  local function flush()
    if para then table.insert(ch.blocks, { kind = "p", text = trim(para) }); para = nil end
  end
  local function new_chapter(title)
    flush()
    if #ch.blocks > 0 then table.insert(chapters, ch) end
    ch = { title = title, part = part, blocks = {} }
  end
  local lines = {}
  for line in (md .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local i = 1
  while i <= #lines do
    local line = lines[i]
    local fence, extra = line:match("^```(%w*)%s*(%w*)")
    if fence then
      flush()
      local code = {}
      i = i + 1
      while i <= #lines and not lines[i]:match("^```") do code[#code + 1] = lines[i]; i = i + 1 end
      table.insert(ch.blocks, { kind = "code", text = table.concat(code, "\n"), lang = fence ~= "" and fence or nil,
        snippet = extra == "snippet" or nil })
    elseif line:match("^# ") then
      if line:match("^# Part") or line:match("^# Appendix") then
        flush()
        part = trim(line:sub(3))
      elseif #chapters > 0 or #ch.blocks > 0 then   -- (the guide's own title at the top is skipped)
        new_chapter(trim(line:sub(3)))
      end
    elseif line:match("^## ") then
      new_chapter(trim(line:sub(4)))
    elseif line:match("^###+ ") then
      flush()
      table.insert(ch.blocks, { kind = "h", text = trim(line:gsub("^#+ ", "")) })
    elseif line:match("^%-%-%-+%s*$") then
      flush()
      table.insert(ch.blocks, { kind = "hr" })
    elseif line:match("^|") then
      flush()
      local rows = {}
      while i <= #lines and lines[i]:match("^|") do
        local l = lines[i]
        if not l:match("^|[%s%-:|]+|%s*$") then   -- skip the |---|---| line
          local row = {}
          for cell in l:gsub("^|", ""):gsub("|%s*$", ""):gmatch("([^|]*)") do
            if cell ~= "" or #row == 0 then row[#row + 1] = trim(cell) end
          end
          rows[#rows + 1] = row
        end
        i = i + 1
      end
      i = i - 1
      table.insert(ch.blocks, { kind = "table", rows = rows })
    elseif line:match("^%s*[-*] ") or line:match("^%s*%d+%. ") then
      flush()
      local n = line:match("^%s*(%d+%.) ")
      local text = n and line:gsub("^%s*%d+%. ", "") or line:gsub("^%s*[-*] ", "")
      -- a list item can carry on over the next lines
      while i < #lines and lines[i + 1]:match("^%s%s+%S") and not lines[i + 1]:match("^%s*[-*] ")
        and not lines[i + 1]:match("^%s*%d+%. ") do
        i = i + 1
        text = text .. " " .. trim(lines[i])
      end
      table.insert(ch.blocks, { kind = "li", text = trim(text), n = n, indent = #line:match("^(%s*)") > 1 })
    elseif line:match("^>") then
      flush()
      local text = trim(line:gsub("^>%s?", ""))
      while i < #lines and lines[i + 1]:match("^>") do
        i = i + 1
        text = text .. " " .. trim(lines[i]:gsub("^>%s?", ""))
      end
      table.insert(ch.blocks, { kind = "quote", text = text })
    elseif trim(line) == "" then
      flush()
    else
      para = (para and (para .. " ") or "") .. trim(line)
    end
    i = i + 1
  end
  new_chapter("")
  -- plain text of every chapter, for searching
  for n, c in ipairs(chapters) do
    c.n = n
    local all = { c.title }
    for _, b in ipairs(c.blocks) do
      if b.rows then
        for _, r in ipairs(b.rows) do all[#all + 1] = table.concat(r, " ") end
      elseif b.text then
        all[#all + 1] = b.text
      end
    end
    c.text = table.concat(all, "\n"):lower()
  end
  return chapters
end

local cached
function guide.chapters()
  if cached then return cached end
  local raw = love.filesystem.getInfo(guide.FILE) and love.filesystem.read(guide.FILE)
  cached = raw and guide.parse(raw) or {
    { n = 1, title = "The guide is missing", blocks = { { kind = "p",
      text = "This copy of Kotatsu doesn't have its guide. You can read it online in the docs folder of the project." } },
      text = "" } }
  return cached
end

-- inline styles: **bold**, `code`, *soft*, [a link](url). Returns runs: { { text, style }, ... }
function guide.runs(text)
  local runs = {}
  local i = 1
  local function add(t, style)
    if t ~= "" then runs[#runs + 1] = { t, style } end
  end
  while i <= #text do
    local s, e, kind
    local cs, ce = text:find("`[^`]+`", i)
    local bs, be = text:find("%*%*.-%*%*", i)
    local ls, le = text:find("%[[^%]]+%]%([^%)]+%)", i)
    local is, ie = text:find("%*[^%*%s][^%*]-%*", i)
    for _, c in ipairs({ { cs, ce, "code" }, { bs, be, "bold" }, { ls, le, "link" }, { is, ie, "soft" } }) do
      if c[1] and (not s or c[1] < s) then s, e, kind = c[1], c[2], c[3] end
    end
    if not s then add(text:sub(i), "plain"); break end
    add(text:sub(i, s - 1), "plain")
    local inner = text:sub(s, e)
    if kind == "code" then
      add(inner:sub(2, -2), "code")
    elseif kind == "bold" then
      -- bold can hold code: **`x += 1`**
      add((inner:sub(3, -3):gsub("`", "")), "bold")
    elseif kind == "link" then
      local label, url = inner:match("^%[(.-)%]%((.-)%)$")
      runs[#runs + 1] = { label, "link", url }
    else
      add(inner:sub(2, -2), "soft")
    end
    i = e + 1
  end
  return runs
end

-- chapters that mention a word, best first (title matches count most)
function guide.search(query)
  query = trim(query or ""):lower()
  if query == "" then return guide.chapters() end
  local found = {}
  local words = {}
  for w in query:gmatch("%S+") do words[#words + 1] = w end
  for _, c in ipairs(guide.chapters()) do
    local score = 0
    for _, w in ipairs(words) do
      local plain_w = w:gsub("%p", "%%%0")
      local hits = select(2, c.text:gsub(plain_w, ""))
      if hits == 0 then score = -1; break end
      score = score + hits + (c.title:lower():find(w, 1, true) and 50 or 0)
    end
    if score > 0 then found[#found + 1] = { c = c, score = score } end
  end
  table.sort(found, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.c.n < b.c.n end)
  local list = {}
  for _, f in ipairs(found) do list[#list + 1] = f.c end
  return list
end

-- jam ideas ---------------------------------------------------------------------------------------
guide.JAM = {
  theme = {
    "a lost sock", "the last train home", "a tiny garden", "moving house", "a sleepy dragon", "rain",
    "a lighthouse", "the night shift", "a picnic", "under the bed", "a haunted bakery", "too many cats",
    "the bottom of the sea", "a snow day", "a robot's first day", "the library after closing",
    "growing up", "a borrowed bike", "the moon is falling", "a very small planet", "a postcard",
    "the kotatsu", "a broken clock", "fireflies", "a balloon", "the market", "a long walk", "echoes",
  },
  twist = {
    "you can only move when the music plays", "everything you touch changes colour",
    "the floor is slowly disappearing", "you are the enemy", "you can't jump, only bounce",
    "the screen wraps around", "time goes backwards when you stand still", "you grow every time you eat",
    "one button only", "you can swap places with things", "gravity flips every 10 seconds",
    "everything is a little bit wobbly", "you have to protect something, not yourself",
    "you are very, very slow", "the lights go out sometimes", "you can't stop moving",
    "two players share one character", "you leave a trail behind you", "the map is made by a dice roll",
    "every hit makes you smaller", "you can only see near you", "nothing fights back",
  },
  limit = {
    "only 4 colours", "one screen, no scrolling", "no words at all", "a one-minute game",
    "no more than 3 sprites", "made in an hour", "only sounds you make in the SFX tab, no music",
    "use the 8x8 sprite size", "it has to be finishable in one sitting", "make it with Events only (no code)",
    "only use circles", "under 500 tokens", "use every button: arrows, Z and X", "it ends with a surprise",
  },
}

-- one idea: { theme = ..., twist = ..., limit = ... }. keep = an idea to keep parts of (any part set to true stays)
function guide.jam_idea(old, keep, rand)
  rand = rand or love.math.random
  local idea = {}
  for _, k in ipairs({ "theme", "twist", "limit" }) do
    if old and keep and keep[k] then
      idea[k] = old[k]
    else
      local list = guide.JAM[k]
      local pick = list[rand(#list)]
      -- try not to show the same one twice in a row
      for _ = 1, 5 do
        if not (old and pick == old[k]) then break end
        pick = list[rand(#list)]
      end
      idea[k] = pick
    end
  end
  return idea
end

function guide.jam_text(idea)
  return ("Theme: %s\nTwist: %s\nLimit: %s"):format(idea.theme, idea.twist, idea.limit)
end

return guide
