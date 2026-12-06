-- Little helpers that save games a lot of typing (they run inside the game, like the rest of the API).
--
--   overlap(a, b)                 do two things touch? (each has x, y and maybe w, h)
--   tile_at(x, y)                 which sprite is on the map at this pixel
--   flag_at(x, y, [f])            is flag f (0 if left out) on for the tile at this pixel? (walls!)
--   after(frames, fn)             run fn later (60 frames = 1 second)
--   every(frames, fn)             run fn again and again
--   tween(t, { x = 200 }, frames, [ease])   slide t's numbers smoothly to new values
--   fade_out(frames, [colour]) / fade_in(frames)   cover the screen with a dithered colour, or uncover it
--
-- Collision (painted in the Map tab with the Collision button; if none is painted, flag 0 means solid):
--   is_solid(x, y)                is there a wall at this pixel?
--   collision(x, y)               "solid", "platform", "ladder", "hazard" or nil at this pixel
--   cget(tx, ty) / cset(tx, ty, kind)   read or change a map cell's collision (kind nil clears it)
--   touching(thing, kind)         is any part of thing (x, y, w, h) on that kind? e.g. touching(p, "ladder")
--   move(thing, dx, dy)           move thing, stopping at walls (and landing on platforms when falling).
--                                 Returns what it hit: { left, right, up, down }; also sets thing.on_ground

local helpers = {}

-- easing: how a tween speeds up and slows down (k goes from 0 to 1)
local EASE = {
  linear = function(k) return k end,
  ["in"] = function(k) return k * k end,
  out = function(k) return 1 - (1 - k) * (1 - k) end,
  inout = function(k) return k < 0.5 and 2 * k * k or 1 - (-2 * k + 2) ^ 2 / 2 end,
  bounce = function(k)
    local n, d = 7.5625, 2.75
    if k < 1 / d then return n * k * k
    elseif k < 2 / d then k = k - 1.5 / d; return n * k * k + 0.75
    elseif k < 2.5 / d then k = k - 2.25 / d; return n * k * k + 0.9375
    else k = k - 2.625 / d; return n * k * k + 0.984375 end
  end,
}

function helpers.install(env, player)
  local floor = math.floor
  local jobs = {}          -- timers and tweens, run every frame before _update
  player.fade = { amount = 0, target = 0, speed = 0, colour = 0 }

  function env.overlap(a, b)
    local ts = player.sprite_size
    local aw, ah, bw, bh = a.w or ts, a.h or ts, b.w or ts, b.h or ts
    return a.x < b.x + bw and b.x < a.x + aw and a.y < b.y + bh and b.y < a.y + ah
  end

  function env.tile_at(x, y)
    local ts = player.sprite_size
    return env.mget(floor(x / ts), floor(y / ts))
  end

  function env.flag_at(x, y, f)
    return env.fget(env.tile_at(x, y), f or 0)
  end

  -- collision -----------------------------------------------------------------------------------
  local KINDS = { "solid", "platform", "ladder", "hazard" }
  local KIND = { solid = 1, platform = 2, ladder = 3, hazard = 4 }
  local function cell(tx, ty)
    local m = player.map
    if tx < 0 or ty < 0 or tx >= m.width or ty >= m.height then return 0 end
    return (m.collision and m.collision[ty * m.width + tx + 1]) or 0
  end
  local function painted()
    local m = player.map
    if m.collision_painted == nil then m.collision_painted = require("runtime.assets").has_collision(m) end
    return m.collision_painted
  end

  function env.cget(tx, ty)
    return KINDS[cell(floor(tx), floor(ty))]
  end

  function env.cset(tx, ty, kind)
    local m = player.map
    tx, ty = floor(tx), floor(ty)
    if tx < 0 or ty < 0 or tx >= m.width or ty >= m.height then return end
    if kind ~= nil and kind ~= false and not KIND[kind] then
      error("collision kinds are \"solid\", \"platform\", \"ladder\" and \"hazard\"", 2)
    end
    m.collision = m.collision or {}
    m.collision[ty * m.width + tx + 1] = KIND[kind] or 0
    m.collision_painted = nil
  end

  function env.collision(x, y)
    local ts = player.sprite_size
    return KINDS[cell(floor(x / ts), floor(y / ts))]
  end

  function env.is_solid(x, y)
    local ts = player.sprite_size
    local m = player.map
    local tx, ty = floor(x / ts), floor(y / ts)
    if tx < 0 or ty < 0 or tx >= m.width or ty >= m.height then return false end
    if painted() then return cell(tx, ty) == 1 end
    return env.fget(env.mget(tx, ty), 0)         -- (nothing painted: walls are tiles with flag 0)
  end

  -- every map cell a box covers
  local function cells_of(x, y, w, h)
    local ts = player.sprite_size
    return floor(x / ts), floor(y / ts), floor((x + w - 0.001) / ts), floor((y + h - 0.001) / ts)
  end

  function env.touching(t, kind)
    local ts = player.sprite_size
    local x0, y0, x1, y1 = cells_of(t.x, t.y, t.w or ts, t.h or ts)
    for ty = y0, y1 do
      for tx = x0, x1 do
        if kind == "solid" then
          if env.is_solid(tx * ts, ty * ts) then return true end
        elseif cell(tx, ty) == KIND[kind] then
          return true
        end
      end
    end
    return false
  end

  -- does a box overlap a wall? (platforms only count when falling onto their top)
  local function blocked(x, y, w, h, falling_from)
    local ts = player.sprite_size
    local x0, y0, x1, y1 = cells_of(x, y, w, h)
    for ty = y0, y1 do
      for tx = x0, x1 do
        if env.is_solid(tx * ts, ty * ts) then return true end
        if falling_from and cell(tx, ty) == 2 and falling_from <= ty * ts and y + h > ty * ts then return true end
      end
    end
    return false
  end

  function env.move(t, dx, dy)
    local ts = player.sprite_size
    local w, h = t.w or ts, t.h or ts
    local hit = { left = false, right = false, up = false, down = false }
    -- sideways, a pixel at a time so nothing slips through walls
    local left = dx or 0
    while left ~= 0 do
      local step = math.max(-1, math.min(1, left))
      if blocked(t.x + step, t.y, w, h) then
        if step < 0 then hit.left = true else hit.right = true end
        break
      end
      t.x = t.x + step
      left = left - step
    end
    -- up and down
    left = dy or 0
    while left ~= 0 do
      local step = math.max(-1, math.min(1, left))
      local from = step > 0 and (t.y + h) or nil
      if blocked(t.x, t.y + step, w, h, from) then
        if step < 0 then hit.up = true else hit.down = true end
        break
      end
      t.y = t.y + step
      left = left - step
    end
    -- standing on something? (checked even when not moving down)
    t.on_ground = hit.down or blocked(t.x, t.y + 1, w, h, t.y + h)
    return hit
  end

  function env.after(frames, fn)
    local job = { t = frames, fn = fn }
    jobs[#jobs + 1] = job
    return job
  end

  function env.every(frames, fn)
    local job = { t = frames, fn = fn, again = frames }
    jobs[#jobs + 1] = job
    return job
  end

  -- stop a timer or tween you got back from after / every / tween
  function env.cancel(job) if job then job.dead = true end end

  function env.tween(t, to, frames, ease)
    local from = {}
    for k in pairs(to) do from[k] = t[k] or 0 end
    local job = { tween = t, from = from, to = to, n = 0, frames = math.max(1, frames or 30),
                  ease = EASE[ease or "out"] or EASE.out }
    jobs[#jobs + 1] = job
    return job
  end

  function env.fade_out(frames, colour)
    local f = player.fade
    f.target, f.colour = 1, colour or 0
    f.speed = 1 / math.max(1, frames or 30)
  end

  function env.fade_in(frames)
    local f = player.fade
    f.target = 0
    f.speed = 1 / math.max(1, frames or 30)
  end

  -- called by the player every frame, before _update
  return function()
    local i = 1
    while i <= #jobs do
      local j = jobs[i]
      local remove = j.dead
      if not remove then
        if j.tween then
          j.n = j.n + 1
          local k = j.ease(math.min(1, j.n / j.frames))
          for key, v in pairs(j.to) do j.tween[key] = j.from[key] + (v - j.from[key]) * k end
          remove = j.n >= j.frames
        else
          j.t = j.t - 1
          if j.t <= 0 then
            j.fn()
            if j.again then j.t = j.again else remove = true end
          end
        end
      end
      if remove then table.remove(jobs, i) else i = i + 1 end
    end
    local f = player.fade
    if f.amount < f.target then f.amount = math.min(f.target, f.amount + f.speed)
    elseif f.amount > f.target then f.amount = math.max(f.target, f.amount - f.speed) end
  end
end

return helpers
