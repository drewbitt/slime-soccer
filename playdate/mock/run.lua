-- Verify the Playdate input, tick cadence and 3x buffer. Run from playdate/.
package.path = "mock/?.lua;" .. package.path
local pd = require("playdate")
playdate = pd.playdate

import = function(name)
  if name == "CoreLibs/crank" then
    playdate.getCrankTicks = pd.getCrankTicks
    return
  end
  return dofile("../core/" .. name .. ".lua")
end

dofile("main.lua")

local S = Soccer
local V = S.V
local ram = S.ram()
local SCALE, OX, OY = 3, 56, 24

local function check_blit(tag)
  local bad = 0
  for y = 0, 63 do
    local base = S.PLOT + y * 12
    for x = 0, 95 do
      local set = (ram[base + (x >> 3)] & (0x80 >> (x & 7))) ~= 0
      for dy = 0, SCALE - 1 do
        for dx = 0, SCALE - 1 do
          local screen = pd.pixel(OX + x * SCALE + dx, OY + y * SCALE + dy)
          if (screen == 1) ~= set then bad = bad + 1 end
        end
      end
    end
  end
  assert(bad == 0, ("%s: %d mismatched screen pixels"):format(tag, bad))
end

playdate.update()
check_blit("menu")

local function update()
  playdate.update()
  pd.after_frame()
end

assert(pd.rate == 30, "expected 30 Playdate updates per second")
pd.tap("up")
update()
pd.tap("A")
update()
assert(ram[V.aipause] == 0xFB, "Up did not select AI level 4")
update()
assert(ram[V.bally] == 35, "first update should finish the three serve copies")
update()
assert(ram[V.bally] == 36, "second update should reach the rally")

-- input mapping: the d-pad drives player one
do
  local function hold(name, frames)
    for _ = 1, frames do pd.press(name); update() end
    pd.release(name)
  end
  local x0 = ram[V.p1x]
  hold("left", 4)
  local xl = ram[V.p1x]
  assert(xl < x0, "left did not move")
  hold("right", 6)
  assert(ram[V.p1x] > xl, "right did not move")
  hold("up", 1)
  assert((ram[V.jump1] or 0) > 0, "up did not jump")
  print("input: d-pad maps to player one")
end
for i = 1, 300 do
  if i == 40 then pd.press("right") end
  if i == 52 then pd.release("right") end
  update()
  if i == 5 or i == 300 then check_blit("play frame " .. i) end
end

S.start(3)
for _ = 1, 2 do update() end
ram[V.ballx], ram[V.bally], ram[V.ballcury] = 86, 40, 40
for _ = 1, 30 do update() end
assert(S.waiting and S.score() == 4, "expected a goal and serve wait")
check_blit("after goal")
pd.tap("A")
update()
assert(not S.waiting and S.score() == 4, "A did not continue the same match")
print("Playdate input, tick cadence, goal wait and 3x blit verified")
