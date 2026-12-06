-- The game kit: ready-made pieces most games need, so you can spend your time on the fun part.
--
--   say(text, [opts])            a dialogue box that types itself out. O (Z) goes on. text can be a list of lines.
--                                opts: name ("Owl"), colour (box colour), top (true = at the top), speed, done (fn)
--   ask(question, choices, fn)   a question with choices; fn(number, label) is called with the one picked
--   talking()                    true while a dialogue box is open (skip your own button checks then)
--   menu(items, [opts])          a menu: m:update() returns the picked label (and its number); m:draw([x], [y])
--                                items are labels, or { label = "Quit", action = function() ... end }
--   machine(states, [first])     a state machine: m:go("play"), m:update(), m:draw(), m.state, m.time
--                                each state can have enter, update, draw and exit functions
--   path(sx, sy, tx, ty, [free]) the shortest way between two map cells, round walls: a list of { x, y } cells
--                                (free(x, y) says if a cell is walkable; by default, cells without a wall)
--   save_game(slot, data) / load_game(slot) / save_info(slot) / delete_save(slot)    save slots
--   rumble([strength], [frames]) shake the gamepad      controller()  "keyboard", "xbox", "playstation"...
--   button_name(b)               what button b is called on what the player is holding ("Z", "A", "Cross"...)
--   btn_keys(b, keys)            change which keyboard keys press button b
--   t(key, ...)                  a line of text in the player's language (from the Text page in the Library);
--                                {1}, {2}... in the text are filled with the extra values
--   language([code]) / languages()   choose the language / list them

local csv = require("runtime.csv")

local kit = {}

function kit.install(env, player)
  local function btnp(b) return player.input:btnp(b) end

  -- dialogue ------------------------------------------------------------------------------------------
  local lines = {}       -- queued { text, name, colour, top, speed, done, choices, pick }
  local shown, sel = 0, 1

  local function fi() return require("runtime.font").info[player.font_name] or require("runtime.font").info.default end

  -- wrap text into lines that fit `chars` letters
  local function wrap(text, chars)
    local out = {}
    for para in (tostring(text) .. "\n"):gmatch("(.-)\n") do
      local line = ""
      for word in para:gmatch("%S+") do
        if line == "" then line = word
        elseif #line + 1 + #word <= chars then line = line .. " " .. word
        else out[#out + 1] = line; line = word end
        while #line > chars do out[#out + 1] = line:sub(1, chars); line = line:sub(chars + 1) end
      end
      out[#out + 1] = line
    end
    return out
  end

  function env.say(text, opts)
    opts = opts or {}
    local list = type(text) == "table" and text or { text }
    for i, s in ipairs(list) do
      lines[#lines + 1] = { text = tostring(s), name = opts.name, colour = opts.colour or 1, top = opts.top,
                            speed = opts.speed or 1, done = i == #list and opts.done or nil }
    end
  end

  function env.ask(question, choices, fn)
    lines[#lines + 1] = { text = tostring(question), choices = choices, pick = fn, colour = 1, speed = 1 }
  end

  function env.talking() return #lines > 0 end

  local function dialogue_update()
    local cur = lines[1]
    if not cur then return end
    local total = #cur.text
    if shown < total then
      shown = math.min(total, shown + cur.speed)
      if btnp(4) or btnp(5) then shown = total end
      return
    end
    if cur.choices then
      if btnp(2) then sel = sel > 1 and sel - 1 or #cur.choices end
      if btnp(3) then sel = sel < #cur.choices and sel + 1 or 1 end
    end
    if btnp(4) then
      table.remove(lines, 1)
      local n = sel
      shown, sel = 0, 1
      if cur.pick then cur.pick(n, cur.choices[n]) end
      if cur.done then cur.done() end
    end
  end

  local function dialogue_draw()
    local cur = lines[1]
    if not cur then return end
    local f = fi()
    local W, H = player.W, player.H
    local pad = 6
    local chars = math.max(8, math.floor((W - 16 - pad * 2) / f.w))
    local text = cur.text:sub(1, math.floor(shown))
    local wrapped = wrap(text, chars)
    local rows = math.max(3, #wrap(cur.text, chars)) + (cur.choices and #cur.choices or 0)
    local bh = rows * f.h + pad * 2
    local bx, by = 8, cur.top and 8 or H - bh - 8
    if cur.name then by = cur.top and by + f.h + 4 or by end
    env.rectfill(bx, by, bx + W - 17, by + bh - 1, cur.colour)
    env.rect(bx, by, bx + W - 17, by + bh - 1, 7)
    if cur.name then
      local nw = #cur.name * f.w + 8
      env.rectfill(bx, by - f.h - 4, bx + nw, by, cur.colour)
      env.rect(bx, by - f.h - 4, bx + nw, by, 7)
      env.print(cur.name, bx + 4, by - f.h - 1, 10)
    end
    for i, l in ipairs(wrapped) do env.print(l, bx + pad, by + pad + (i - 1) * f.h, 7) end
    if shown >= #cur.text then
      if cur.choices then
        local cy = by + pad + #wrap(cur.text, chars) * f.h
        for i, c in ipairs(cur.choices) do
          env.print((i == sel and "> " or "  ") .. tostring(c), bx + pad, cy + (i - 1) * f.h, i == sel and 10 or 6)
        end
      elseif math.floor(player.frame / 20) % 2 == 0 then
        env.print("v", bx + W - 17 - pad - f.w, by + bh - f.h - 2, 7)       -- (press O to go on)
      end
    end
  end

  -- menus ---------------------------------------------------------------------------------------------
  local Menu = {}
  Menu.__index = Menu

  function env.menu(items, opts)
    opts = opts or {}
    return setmetatable({ items = items, sel = 1, colour = opts.colour or 7, pick = opts.pick or 10,
                          gap = opts.gap or 0 }, Menu)
  end

  local function label(it) return type(it) == "table" and tostring(it.label) or tostring(it) end

  -- call in _update: returns the label (and number) of the item picked this frame, or nil
  function Menu:update()
    local n = #self.items
    if n == 0 then return nil end
    if btnp(2) then self.sel = self.sel > 1 and self.sel - 1 or n end
    if btnp(3) then self.sel = self.sel < n and self.sel + 1 or 1 end
    if btnp(4) then
      local it = self.items[self.sel]
      if type(it) == "table" and it.action then it.action() end
      return label(it), self.sel
    end
  end

  -- call in _draw. With no x it's centred across the screen; with no y, down the middle.
  function Menu:draw(x, y)
    local f = fi()
    local widest = 0
    for _, it in ipairs(self.items) do widest = math.max(widest, #label(it) + 2) end
    local lh = f.h + self.gap
    x = x or math.floor((player.W - widest * f.w) / 2)
    y = y or math.floor((player.H - #self.items * lh) / 2)
    for i, it in ipairs(self.items) do
      local on = i == self.sel
      env.print((on and "> " or "  ") .. label(it), x, y + (i - 1) * lh, on and self.pick or self.colour)
    end
    return widest * f.w, #self.items * lh
  end

  -- state machines ------------------------------------------------------------------------------------
  local Machine = {}
  Machine.__index = Machine

  function env.machine(states, first, ...)
    local m = setmetatable({ states = states, state = nil, time = 0 }, Machine)
    if first then m:go(first, ...) end
    return m
  end

  function Machine:go(name, ...)
    local to = self.states[name]
    if not to then error(("there's no state called \"%s\""):format(tostring(name)), 2) end
    local from = self.states[self.state]
    if from and from.exit then from.exit(self) end
    self.last, self.state, self.time = self.state, name, 0
    if to.enter then to.enter(self, ...) end
  end

  function Machine:is(name) return self.state == name end

  function Machine:update(...)
    self.time = self.time + 1
    local s = self.states[self.state]
    if s and s.update then s.update(self, ...) end
  end

  function Machine:draw(...)
    local s = self.states[self.state]
    if s and s.draw then s.draw(self, ...) end
  end

  -- pathfinding (breadth-first search over map cells) ------------------------------------------------
  local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
  local DIAG = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }

  function env.path(sx, sy, tx, ty, free, opts)
    sx, sy, tx, ty = math.floor(sx), math.floor(sy), math.floor(tx), math.floor(ty)
    if type(free) == "table" then free, opts = nil, free end
    opts = opts or {}
    local m = player.map
    local ts = player.sprite_size
    free = free or function(x, y) return not env.is_solid(x * ts + ts / 2, y * ts + ts / 2) end
    local function ok(x, y) return x >= 0 and y >= 0 and x < m.width and y < m.height and free(x, y) end
    if sx == tx and sy == ty then return {} end
    if not ok(tx, ty) then return nil end
    local W = m.width
    local from = { [sy * W + sx] = -1 }
    local qx, qy, head = { sx }, { sy }, 1
    local dirs = opts.diagonal and DIAG or DIRS
    local limit = opts.limit or 20000
    while qx[head] and head <= limit do
      local x, y = qx[head], qy[head]
      head = head + 1
      for _, d in ipairs(dirs) do
        local nx, ny = x + d[1], y + d[2]
        local k = ny * W + nx
        -- (diagonal steps can't cut the corner of a wall)
        if from[k] == nil and ok(nx, ny) and (d[1] == 0 or d[2] == 0 or (ok(x + d[1], y) and ok(x, y + d[2]))) then
          from[k] = y * W + x
          if nx == tx and ny == ty then
            local out, cur = {}, k
            while cur ~= sy * W + sx do
              table.insert(out, 1, { x = cur % W, y = math.floor(cur / W) })
              cur = from[cur]
            end
            return out
          end
          qx[#qx + 1], qy[#qy + 1] = nx, ny
        end
      end
    end
    return nil
  end

  -- save slots ----------------------------------------------------------------------------------------
  function env.save_game(slot, data)
    env.store("slot_" .. tostring(slot), { data = data, time = os.time() })
  end
  function env.load_game(slot)
    local s = env.fetch("slot_" .. tostring(slot))
    return s and s.data
  end
  -- { time = "Dec 05, 19:44", when = seconds } or nil if the slot is empty
  function env.save_info(slot)
    local s = env.fetch("slot_" .. tostring(slot))
    if not s or s.data == nil then return nil end
    return { when = s.time, time = s.time and os.date("%b %d, %H:%M", s.time) or "" }
  end
  function env.delete_save(slot) env.store("slot_" .. tostring(slot), nil) end

  -- controllers ---------------------------------------------------------------------------------------
  function env.rumble(strength, frames)
    strength = math.max(0, math.min(1, strength or 0.5))
    for _, js in ipairs(love.joystick.getJoysticks()) do
      if js:isGamepad() and js:isVibrationSupported() then js:setVibration(strength, strength, (frames or 12) / 60) end
    end
  end

  function env.controller() return player.input.last or "keyboard" end

  local PROMPTS = {
    keyboard = { [0] = "left", "right", "up", "down", "Z", "X" },
    xbox = { [0] = "left", "right", "up", "down", "A", "B" },
    playstation = { [0] = "left", "right", "up", "down", "Cross", "Circle" },
    switch = { [0] = "left", "right", "up", "down", "B", "A" },     -- (Nintendo's labels are swapped)
    gamepad = { [0] = "left", "right", "up", "down", "A", "B" },
  }
  function env.button_name(b)
    b = type(b) == "string" and require("runtime.input").NAMES[b:lower()] or b
    local dev = env.controller()
    if dev == "keyboard" then
      local keys = player.input.keys[b]
      if keys and keys[1] and b >= 4 then return keys[1]:upper() end
    end
    return (PROMPTS[dev] or PROMPTS.gamepad)[b] or tostring(b)
  end

  function env.btn_keys(b, keys)
    b = type(b) == "string" and require("runtime.input").NAMES[b:lower()] or b
    if type(keys) == "string" then keys = { keys } end
    player.input:set_keys(b, keys)
  end

  -- translations (text.csv, made on the Text page of the Library) ----------------------------------------
  local texts, lang
  local function load_texts()
    if texts then return end
    local path = player.project.dir .. "/text.csv"
    local raw = love.filesystem.getInfo(path) and love.filesystem.read(path) or ""
    texts = csv.texts(raw)
    lang = lang or texts.langs[1]
  end

  function env.t(key, ...)
    load_texts()
    local s = (texts.text[lang] or {})[key] or (texts.text[texts.langs[1]] or {})[key] or tostring(key)
    local args = { ... }
    return (s:gsub("{(%d+)}", function(n) local v = args[tonumber(n)]; return v ~= nil and tostring(v) or "" end))
  end

  function env.language(code)
    load_texts()
    if code == nil then return lang end
    if not texts.text[code] then
      error(("there's no language \"%s\" in your text (languages: %s)"):format(tostring(code),
        #texts.langs > 0 and table.concat(texts.langs, ", ") or "none yet"), 2)
    end
    lang = code
  end

  function env.languages()
    load_texts()
    local out = {}
    for i, l in ipairs(texts.langs) do out[i] = l end
    return out
  end

  return { update = dialogue_update, draw = dialogue_draw }
end

return kit
