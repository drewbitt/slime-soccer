-- Headless checks over the core. Run: lua test.lua
package.path = "core/?.lua;" .. package.path
local S = require("core")
local data = require("data")

local ram = S.ram()
for i = 1, #data.data do ram[data.base + i - 1] = data.data:byte(i) end

local V, PLOT = S.V, S.PLOT
local function g(k) return ram[V[k]] or 0 end
local fails = 0

local function check(name, ok, detail)
  if ok then
    print("ok    " .. name)
  else
    fails = fails + 1
    print("FAIL  " .. name .. (detail and (": " .. detail) or ""))
  end
end

-- 1. the field draws: bars, goals, both players, ball
S.start()
local function row_solid(y)
  for by = 0, 11 do
    if ram[PLOT + y * 12 + by] ~= 0xFF then return false end
  end
  return true
end
check("top bar solid above the score ticks", row_solid(0) and row_solid(2) and row_solid(6))
local holes = 0
for x = 0, 95 do
  if (ram[PLOT + 3 * 12 + (x >> 3)] & (0x80 >> (x & 7))) == 0 then holes = holes + 1 end
end
check("5 ticks per side at score 5", holes == 30, holes .. " clear pixels in row 3")
check("bottom bar is solid over rows 55-63", (function()
  for y = 55, 63 do
    for by = 0, 11 do
      if (ram[PLOT + y * 12 + by] ~= 0xFF) then return false end
    end
  end
  return true
end)())
check("serve position", g("ballx") == 48 and g("bally") == 35, g("ballx") .. "," .. g("bally"))
check("blank mid-field", (function()
  for y = 10, 34 do
    for by = 0, 11 do
      if (ram[PLOT + y * 12 + by] ~= 0) then return false end
    end
  end
  return true
end)())

-- 2. one jump goes up 14 rows and comes back to the same row
do
  S.start()
  S.frame({ { 0xFE, 3 } })
  local lo, hi = 200, 0
  for _ = 1, 200 do
    S.frame({})
    lo = math.min(lo, g("p1y")); hi = math.max(hi, g("p1y"))
  end
  check("jump peaks 14 rows up", lo == 35, "min y " .. lo)
  check("jump lands where it started", g("p1y") == 49, "y " .. g("p1y"))
end

-- 3. idle ball stays on the field and bounces off the floor
do
  S.start()
  local lo, hi, flips, prev = 200, 0, 0, nil
  for _ = 1, 600 do
    S.frame({})
    local y, v = g("bally"), g("ballyv")
    lo = math.min(lo, y); hi = math.max(hi, y)
    if prev and v ~= prev then flips = flips + 1 end
    prev = v
  end
  check("ball stays inside the playfield", lo >= 9 and hi <= 55, lo .. ".." .. hi)
  check("ball bounces", flips >= 1, "direction changes " .. flips)
end

-- 4. an AI match completes points and never loses a player off the floor
do
  S.start()
  ram[V.aigame] = 1
  ram[V.aipause] = ram[0xA4DA + 5 + 2]          -- AI level 3
  local goals, p2lo, p2hi = 0, 200, 0
  for _ = 1, 3000 do
    S.frame({})
    p2lo = math.min(p2lo, g("p2y")); p2hi = math.max(p2hi, g("p2y"))
    if g("playflag") == 0 then
      goals = goals + 1
      S.resolve_goal()
      ram[V.aipause] = ram[0xA4DA + 5 + 2]
    end
  end
  check("AI match scores", goals > 0, goals .. " goals in 3000 frames")
  check("second player stays on the floor", p2lo >= 30 and p2hi <= 55, p2lo .. ".." .. p2hi)
  check("score stays in range", g("score") >= 0 and g("score") <= 10, "score " .. g("score"))
end

-- 5. same input, same result: determinism
do
  local function run()
    S.start()
    local acc = 0
    for i = 1, 300 do
      S.frame(i % 90 < 45 and { { 0xFE, 2 } } or {})
      acc = (acc + g("ballx") * 7 + g("bally")) & 0xFFFF
    end
    return acc
  end
  local a, b = run(), run()
  check("deterministic", a == b, a .. " vs " .. b)
end

print(fails == 0 and "all checks passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
