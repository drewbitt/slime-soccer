-- Minimal stand-in for the TIC-80 Lua API: a 240x136 screen and buttons.
-- Loads as the globals a cart expects (cls, rect, print, btn, btnp) and returns
-- a table for the harness.

local T = {}

local W, H = 240, 136
T.W, T.H = W, H
T.px = {}
for i = 0, W * H - 1 do T.px[i] = 0 end

local held, edge = {}, {}
T.held, T.edge = held, edge
T.texts = {}

function cls(c)
  local v = (c == 0) and 1 or 0
  for i = 0, W * H - 1 do T.px[i] = v end
end

function rect(x, y, w, h, c)
  if c ~= 0 then return end                      -- only the ink pass matters here
  for yy = math.max(0, y), math.min(H - 1, y + h - 1) do
    for xx = math.max(0, x), math.min(W - 1, x + w - 1) do
      T.px[yy * W + xx] = 1
    end
  end
end

function print(str, x, y, c)
  T.texts[#T.texts + 1] = ("%s @%d,%d"):format(str, x, y)
end

function btn(id) return held[id] == true end
function btnp(id) return edge[id] == true end

function T.pixel(x, y) return T.px[y * W + x] end
function T.press(id) held[id] = true; edge[id] = true end
function T.release(id) held[id] = nil end
function T.after_frame() for k in pairs(edge) do edge[k] = nil end end

return T
