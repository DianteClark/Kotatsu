-- Buttons for games, PICO-8 style:
--   0 left  1 right  2 up  3 down  4 "O" (Z / C / N)  5 "X" (X / V / M)
-- Gamepads work too (d-pad / left stick, A / B).

local Input = {}
Input.__index = Input

local KEYS = {
  [0] = { "left" }, [1] = { "right" }, [2] = { "up" }, [3] = { "down" },
  [4] = { "z", "c", "n" }, [5] = { "x", "v", "m" },
}
local PAD = { [0] = "dpleft", [1] = "dpright", [2] = "dpup", [3] = "dpdown", [4] = "a", [5] = "b" }
local NAMES = { left = 0, right = 1, up = 2, down = 3, o = 4, x = 5, a = 4, b = 5 }

Input.NAMES = NAMES

function Input.new()
  local keys = {}
  for i = 0, 5 do keys[i] = { unpack(KEYS[i]) } end
  return setmetatable({ held = {}, frames = {}, keys = keys, last = "keyboard" }, Input)
end

-- which kind of gamepad is it? (for showing the right button names)
local function kind_of(js)
  local name = (js:getName() or ""):lower()
  if name:find("xbox") or name:find("x%-box") or name:find("xinput") then return "xbox" end
  if name:find("playstation") or name:find("dualshock") or name:find("dualsense") or name:find("ps%d")
      or name:find("sony") then return "playstation" end
  if name:find("nintendo") or name:find("switch") or name:find("joy%-con") then return "switch" end
  return "gamepad"
end
Input.kind_of = kind_of

local function pad_down(i)
  for _, js in ipairs(love.joystick.getJoysticks()) do
    if js:isGamepad() then
      if js:isGamepadDown(PAD[i]) then return true, js end
      local ax, ay = js:getGamepadAxis("leftx"), js:getGamepadAxis("lefty")
      if (i == 0 and ax < -0.5) or (i == 1 and ax > 0.5) or (i == 2 and ay < -0.5) or (i == 3 and ay > 0.5) then
        return true, js
      end
    end
  end
  return false
end

-- change which keyboard keys press button i (games can let players pick their own keys)
function Input:set_keys(i, list)
  if not self.keys[i] then error("there's no button " .. tostring(i) .. " (buttons are 0 to 5)", 3) end
  for _, k in ipairs(list) do
    if not pcall(love.keyboard.isDown, k) then error(("\"%s\" isn't a key name Kotatsu knows"):format(tostring(k)), 3) end
  end
  self.keys[i] = { unpack(list) }
end

-- call once per game frame
function Input:update(enabled)
  for i = 0, 5 do
    local down = false
    if self.fake then
      down = self.fake[i] == true      -- pretend presses (used by lesson checks and tests)
    elseif enabled then
      for _, k in ipairs(self.keys[i]) do
        if love.keyboard.isDown(k) then down = true; self.last = "keyboard" end
      end
      if not down then
        local pad, js = pad_down(i)
        if pad then down, self.last = true, kind_of(js) end
      end
    end
    self.held[i] = down
    self.frames[i] = down and (self.frames[i] or 0) + 1 or 0
  end
end

local function index(i)
  if type(i) == "string" then return NAMES[i:lower()] end
  return i
end

function Input:btn(i)
  if i == nil then
    local bits = 0
    for b = 0, 5 do if self.held[b] then bits = bits + 2 ^ b end end
    return bits
  end
  return self.held[index(i)] == true
end

-- true on the first frame, then repeats after 15 frames every 4 frames (like PICO-8)
function Input:btnp(i)
  local f = self.frames[index(i)] or 0
  return f == 1 or (f > 15 and (f - 15) % 4 == 1)
end

return Input
