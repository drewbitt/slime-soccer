-- Headless run of the TIC-80 cart against a stub API.
-- Checks that the 2x blit is pixel-exact against the core's buffer, plays a
-- short two-player rally, and refreshes media/tic80.png.
package.path = "mock/?.lua;" .. package.path
local T = require("tic")

dofile("build/cart.lua")                          -- defines BOOT and TIC

local S = Soccer
local V = S.V
local ram = S.ram()
local SCALE, OX, OY = 2, 24, 4
local function say(...) io.write(table.concat({ ... }, " "), "\n") end

local function check_blit(tag)
  local bad = 0
  for y = 0, 63 do
    local base = S.PLOT + y * 12
    for x = 0, 95 do
      local on = (ram[base + (x >> 3)] & (0x80 >> (x & 7))) ~= 0
      for dy = 0, 1 do
        for dx = 0, 1 do
          if (T.pixel(OX + x * SCALE + dx, OY + y * SCALE + dy) == 1) ~= on then
            bad = bad + 1
          end
        end
      end
    end
  end
  assert(bad == 0, ("%s: %d mismatched pixels"):format(tag, bad))
end

local function write_png(path)
  local f = io.open("/tmp/tic_frame.ppm", "wb")
  f:write(("P6\n%d %d\n255\n"):format(T.W, T.H))
  for y = 0, T.H - 1 do
    for x = 0, T.W - 1 do
      local v = T.pixel(x, y) == 1 and 20 or 226
      f:write(string.char(v, v, v))
    end
  end
  f:close()
  os.execute(("python3 -c \"from PIL import Image;i=Image.open('/tmp/tic_frame.ppm');i.resize((i.width*3,i.height*3)).save('%s')\""):format(path))
end

BOOT()
for _ = 1, 3 do TIC(); T.after_frame() end       -- paint the serve
check_blit("boot")

-- input mapping: each player drives their own slime, on their own button ids
do
  local function hold(id, frames)
    for _ = 1, frames do T.press(id); TIC(); T.after_frame() end
    T.release(id)
  end
  local p1x, p2x = ram[V.p1x], ram[V.p2x]
  hold(0, 4); local l1 = ram[V.p1x]; assert(l1 < p1x, "P1 left did not move")
  hold(1, 6); assert(ram[V.p1x] > l1, "P1 right did not move")
  hold(8, 4); local l2 = ram[V.p2x]; assert(l2 < p2x, "P2 left did not move")
  hold(9, 6); assert(ram[V.p2x] > l2, "P2 right did not move")
  hold(10, 1); assert((ram[V.jump2] or 0) > 0, "P2 up did not jump")
  say("input: P1 and P2 both map")

  -- A flips between two players and the AI, B restarts the match
  T.press(4); TIC(); T.after_frame(); T.release(4)
  assert(ram[V.aigame] == 1, "A did not switch to the AI")
  T.press(4); TIC(); T.after_frame(); T.release(4)
  assert(ram[V.aigame] == 0, "A did not switch back to two players")
  ram[V.score] = 2
  T.press(5); TIC(); T.after_frame(); T.release(5)
  assert(ram[V.score] == 5, "B did not restart the match")
  say("buttons: A toggles the AI, B restarts")
end

local t0 = os.clock()
for i = 1, 600 do
  if i == 20 then T.press(1) end                  -- P1 steps right
  if i == 32 then T.release(1) end
  if i == 25 then T.press(8) end                  -- P2 steps left
  if i == 37 then T.release(8) end
  TIC()
  T.after_frame()
  if i == 5 then check_blit("frame 5") end
  if i == 120 then
    check_blit("frame 120")
    write_png("../media/tic80.png")               -- mid-rally, players apart
  end
end
local dt = os.clock() - t0

check_blit("final")

say(("600 frames in %.2fs (%.0f/s with the stub's per-pixel canvas)"):format(dt, 600 / dt))
say(("state: ball=(%d,%d) p1=(%d,%d) p2=(%d,%d) score=%d ai=%d"):format(
  ram[V.ballx], ram[V.bally], ram[V.p1x], ram[V.p1y], ram[V.p2x], ram[V.p2y],
  ram[V.score], ram[V.aigame]))
say("blit verification: exact at 2x")
