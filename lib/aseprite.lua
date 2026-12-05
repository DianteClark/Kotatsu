-- Reads Aseprite files (.aseprite / .ase) so you can draw in Aseprite and use the art in Kotatsu.
--
-- aseprite.read(bytes) returns:
--   { width = 16, height = 16,
--     frames = { { duration = 100, image = ImageData }, ... },   -- every visible layer flattened together
--     tags   = { { name = "walk", from = 1, to = 4 }, ... } }    -- frame numbers start at 1
--
-- Format notes: https://github.com/aseprite/aseprite/blob/main/docs/ase-file-specs.md
-- We only need the parts that make pictures: layers, cels (pieces of pictures), palettes and tags.

local aseprite = {}

-- a little reader that walks through the bytes (all numbers are little-endian)
local function reader(s, pos)
  local r = { s = s, pos = pos or 1 }
  function r.byte() local b = s:byte(r.pos); r.pos = r.pos + 1; return b or 0 end
  function r.word() local a, b = s:byte(r.pos, r.pos + 1); r.pos = r.pos + 2; return (a or 0) + (b or 0) * 256 end
  function r.short() local v = r.word(); if v >= 32768 then v = v - 65536 end; return v end
  function r.dword()
    local a, b, c, d = s:byte(r.pos, r.pos + 3)
    r.pos = r.pos + 4
    return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216
  end
  function r.skip(n) r.pos = r.pos + n end
  function r.bytes(n) local out = s:sub(r.pos, r.pos + n - 1); r.pos = r.pos + n; return out end
  function r.string() return r.bytes(r.word()) end
  return r
end

-- paint one cel's pixels onto the frame picture, mixing with what's already there
local function blend_cel(dst, cel, depth, pal, transparent, opacity)
  local W, H = dst:getWidth(), dst:getHeight()
  local px, bpp = cel.pixels, depth / 8
  for y = 0, cel.h - 1 do
    local ty = cel.y + y
    if ty >= 0 and ty < H then
      for x = 0, cel.w - 1 do
        local tx = cel.x + x
        if tx >= 0 and tx < W then
          local i = (y * cel.w + x) * bpp + 1
          local r, g, b, a
          if depth == 32 then
            r, g, b, a = px:byte(i, i + 3)
          elseif depth == 16 then
            local v
            v, a = px:byte(i, i + 1)
            r, g, b = v, v, v
          else
            local idx = px:byte(i)
            if idx == transparent then a = 0
            else
              local c = pal[idx] or { 0, 0, 0, 255 }
              r, g, b, a = c[1], c[2], c[3], c[4]
            end
          end
          a = (a or 0) / 255 * opacity
          if a > 0 then
            local dr, dg, db, da = dst:getPixel(tx, ty)
            local oa = a + da * (1 - a)
            if oa > 0 then
              dst:setPixel(tx, ty,
                (r / 255 * a + dr * da * (1 - a)) / oa,
                (g / 255 * a + dg * da * (1 - a)) / oa,
                (b / 255 * a + db * da * (1 - a)) / oa, oa)
            end
          end
        end
      end
    end
  end
end

function aseprite.read(bytes)
  local r = reader(bytes)
  r.dword()                                   -- file size
  if r.word() ~= 0xA5E0 then error("this isn't an Aseprite file", 2) end
  local nframes = r.word()
  local W, H = r.word(), r.word()
  local depth = r.word()                      -- 32 = RGBA, 16 = grey, 8 = palette colours
  local flags = r.dword()
  r.skip(2 + 4 + 4)
  local transparent = r.byte()
  r.skip(3)
  r.word()                                    -- number of colours
  r.pos = 129                                 -- the header is always 128 bytes

  local out = { width = W, height = H, frames = {}, tags = {}, layers = {} }
  local layers, pal = out.layers, {}
  local cels_by_frame = {}

  for f = 1, nframes do
    local fstart = r.pos
    local fsize = r.dword()
    if r.word() ~= 0xF1FA then error("broken Aseprite frame " .. f, 2) end
    local old_chunks = r.word()
    local duration = r.word()
    r.skip(2)
    local chunks = r.dword()
    if chunks == 0 then chunks = old_chunks end
    local cels = {}
    cels_by_frame[f] = cels
    out.frames[f] = { duration = duration > 0 and duration or 100 }

    for _ = 1, chunks do
      local cstart = r.pos
      local csize = r.dword()
      local ctype = r.word()
      if ctype == 0x2004 then                 -- layer
        local lflags = r.word()
        local ltype = r.word()
        local level = r.word()
        r.skip(4)
        local blend = r.word()
        local lop = r.byte()
        r.skip(3)
        local name = r.string()
        -- a layer inside a hidden group is hidden too
        local parent
        for i = #layers, 1, -1 do
          if layers[i].level == level - 1 and layers[i].type == 1 then parent = layers[i]; break end
          if layers[i].level < level then break end
        end
        local visible = (lflags % 2 == 1) and (not parent or parent.visible)
        layers[#layers + 1] = { name = name, type = ltype, level = level, visible = visible, blend = blend,
                                opacity = (flags % 2 == 1) and lop / 255 or 1 }
      elseif ctype == 0x2005 then             -- cel: a picture on one layer in this frame
        local cel = { layer = r.word() + 1, x = r.short(), y = r.short(), opacity = r.byte() / 255 }
        local kind = r.word()
        r.skip(2 + 5)
        if kind == 0 or kind == 2 then
          cel.w, cel.h = r.word(), r.word()
          local data = r.bytes(cstart + csize - r.pos)
          if kind == 2 then data = love.data.decompress("string", "zlib", data) end
          cel.pixels = data
          cels[#cels + 1] = cel
        elseif kind == 1 then                 -- "linked": same picture as another frame
          cel.link = r.word() + 1
          cels[#cels + 1] = cel
        end                                   -- tilemap cels (kind 3) are skipped for now
      elseif ctype == 0x2019 then             -- palette (new style)
        r.dword()
        local first, last = r.dword(), r.dword()
        r.skip(8)
        for i = first, last do
          local eflags = r.word()
          pal[i] = { r.byte(), r.byte(), r.byte(), r.byte() }
          if eflags % 2 == 1 then r.string() end
        end
      elseif ctype == 0x0004 and next(pal) == nil then  -- palette (old style)
        local packets, idx = r.word(), 0
        for _ = 1, packets do
          idx = idx + r.byte()
          local n = r.byte()
          if n == 0 then n = 256 end
          for _ = 1, n do pal[idx] = { r.byte(), r.byte(), r.byte(), 255 }; idx = idx + 1 end
        end
      elseif ctype == 0x2018 then             -- tags: named runs of frames (great for animations)
        local n = r.word()
        r.skip(8)
        for _ = 1, n do
          local from, to = r.word(), r.word()
          r.skip(1 + 2 + 6 + 3 + 1)
          out.tags[#out.tags + 1] = { from = from + 1, to = to + 1, name = r.string() }
        end
      end
      r.pos = cstart + csize
    end
    r.pos = fstart + fsize
  end

  -- flatten each frame: visible layers from bottom to top
  for f = 1, nframes do
    local img = love.image.newImageData(W, H)
    local by_layer = {}
    for _, c in ipairs(cels_by_frame[f]) do
      if c.link then
        for _, lc in ipairs(cels_by_frame[c.link] or {}) do
          if lc.layer == c.layer and lc.pixels then
            c = { layer = c.layer, x = lc.x, y = lc.y, w = lc.w, h = lc.h, pixels = lc.pixels, opacity = lc.opacity }
          end
        end
      end
      if c.pixels then by_layer[c.layer] = c end
    end
    for li, layer in ipairs(layers) do
      local c = by_layer[li]
      if c and layer.visible and layer.type == 0 then
        blend_cel(img, c, depth, pal, transparent, c.opacity * layer.opacity)
      end
    end
    out.frames[f].image = img
  end
  return out
end

return aseprite
