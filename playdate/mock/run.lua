-- Headless run of the Playdate front-end against the mock API.
-- Verifies the 3x blit is pixel-exact against the core's 1-bit buffer and
-- refreshes media/playdate.png from a real frame.
package.path = "mock/?.lua;" .. package.path
local pd = require("playdate")
playdate = pd.playdate

-- same file layout the pdx gets: main.lua beside core.lua and data.lua
local DIRS = { "../core/", "./" }
import = function(name)
  for _, d in ipairs(DIRS) do
    local f = io.open(d .. name .. ".lua")
    if f then f:close(); return dofile(d .. name .. ".lua") end
  end
  error("cannot find " .. name .. ".lua")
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
      for dy = 0, 2 do
        for dx = 0, 2 do
          local screen = pd.pixel(OX + x * 3 + dx, OY + y * 3 + dy)
          if (screen == 1) ~= set then bad = bad + 1 end
        end
      end
    end
  end
  assert(bad == 0, ("%s: %d mismatched screen pixels"):format(tag, bad))
  return true
end

local function write_png(path)
  local f = io.open("/tmp/pd_frame.ppm", "wb")
  f:write(("P6\n%d %d\n255\n"):format(pd.W, pd.H))
  for y = 0, pd.H - 1 do
    for x = 0, pd.W - 1 do
      local v = pd.pixel(x, y) == 1 and 30 or 235
      f:write(string.char(v, v, v))
    end
  end
  f:close()
  os.execute(("python3 -c \"from PIL import Image;Image.open('/tmp/pd_frame.ppm').save('%s')\""):format(path))
end

-- menu frame
playdate.update()
check_blit("menu")
write_png("/tmp/playdate_menu.png")

-- start a match
pd.tap("A")
for _ = 1, 3 do playdate.update(); pd.after_frame() end   -- paint the serve

-- input mapping: the d-pad drives player one
do
  local function hold(name, frames)
    for _ = 1, frames do pd.press(name); playdate.update(); pd.after_frame() end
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
local t0 = os.clock()
local frames = 0
for i = 1, 600 do
  playdate.update()
  pd.after_frame()
  frames = frames + 1
  if i == 5 then check_blit("play frame 5") end
  if i == 40 then pd.press("right") end
  if i == 52 then pd.release("right") end
  if i == 300 then write_png("../media/playdate.png"); check_blit("play frame 300") end
  if S.over then break end
end
local dt = os.clock() - t0
print(("ran %d frames in %.2fs (%.0f fps incl. mock canvas writes)"):format(frames, dt, frames / dt))
print(("state ok: ball=(%d,%d) p1=(%d,%d) score=%d aigame=%d aipause=0x%02X"):format(
  ram[V.ballx], ram[V.bally], ram[V.p1x], ram[V.p1y], ram[V.score], ram[V.aigame], ram[V.aipause]))
print("blit verification: exact at 3x")
