-- Little helpers that save games a lot of typing (they run inside the game, like the rest of the API).
--
--   overlap(a, b)                 do two things touch? (each has x, y and maybe w, h)
--   tile_at(x, y)                 which sprite is on the map at this pixel
--   flag_at(x, y, [f])            is flag f (0 if left out) on for the tile at this pixel? (walls!)
--   after(frames, fn)             run fn later (60 frames = 1 second)
--   every(frames, fn)             run fn again and again
--   tween(t, { x = 200 }, frames, [ease])   slide t's numbers smoothly to new values
--   fade_out(frames, [colour]) / fade_in(frames)   cover the screen with a dithered colour, or uncover it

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
