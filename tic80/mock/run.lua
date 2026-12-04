-- Verify the TIC-80 controls and 2x buffer. Run from tic80/.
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

local function update()
  TIC()
  T.after_frame()
end

BOOT()
for _ = 1, 2 do update() end
assert(ram[V.bally] == 35, "two updates should finish the three serve copies")
update()
assert(ram[V.bally] == 36, "third update should reach the first rally tick")
check_blit("boot")

-- input mapping: each player drives their own slime, on their own button ids
do
  local function hold(id, frames)
    for _ = 1, frames do T.press(id); update() end
    T.release(id)
  end
  local p1x, p2x = ram[V.p1x], ram[V.p2x]
  hold(2, 4); local l1 = ram[V.p1x]; assert(l1 < p1x, "P1 left did not move")
  hold(3, 6); assert(ram[V.p1x] > l1, "P1 right did not move")
  hold(10, 4); local l2 = ram[V.p2x]; assert(l2 < p2x, "P2 left did not move")
  hold(11, 6); assert(ram[V.p2x] > l2, "P2 right did not move")
  hold(8, 1); assert((ram[V.jump2] or 0) > 0, "P2 up did not jump")
  say("input: P1 and P2 both map")

  local function tap(id)
    T.press(id)
    update()
    T.release(id)
  end
  tap(6)
  assert(ram[V.aigame] == 1, "X did not switch to the AI")
  tap(7)
  assert(ram[V.aipause] == 0xBB, "Y did not select AI level 3")
  tap(6)
  assert(ram[V.aigame] == 0, "X did not switch back to two players")

  for _ = 1, 3 do update() end
  ram[V.ballx], ram[V.bally], ram[V.ballcury] = 86, 40, 40
  for _ = 1, 60 do update() end
  assert(S.waiting and S.score() == 4, "expected a goal and serve wait")
  check_blit("after goal")
  tap(4)
  assert(not S.waiting and S.score() == 4, "A did not continue the same match")
  tap(5)
  assert(S.score() == 5, "B did not restart")
end

for i = 1, 300 do
  if i == 20 then T.press(3) end
  if i == 32 then T.release(3) end
  if i == 25 then T.press(10) end
  if i == 37 then T.release(10) end
  update()
  if i == 5 or i == 120 or i == 300 then check_blit("frame " .. i) end
end

say("TIC-80 input, tick cadence, AI level, goal wait and 2x blit verified")
