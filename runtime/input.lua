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
  return setmetatable({ held = {}, frames = {} }, Input)
end

local function pad_down(i)
  for _, js in ipairs(love.joystick.getJoysticks()) do
    if js:isGamepad() then
      if js:isGamepadDown(PAD[i]) then return true end
      local ax, ay = js:getGamepadAxis("leftx"), js:getGamepadAxis("lefty")
      if (i == 0 and ax < -0.5) or (i == 1 and ax > 0.5) or (i == 2 and ay < -0.5) or (i == 3 and ay > 0.5) then
        return true
      end
    end
  end
  return false
end

-- call once per game frame
function Input:update(enabled)
  for i = 0, 5 do
    local down = false
    if self.fake then
      down = self.fake[i] == true      -- pretend presses (used by lesson checks and tests)
    elseif enabled then
      for _, k in ipairs(KEYS[i]) do
        if love.keyboard.isDown(k) then down = true end
      end
      down = down or pad_down(i)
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
