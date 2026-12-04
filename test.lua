-- Headless checks over the core. Run: lua test.lua
package.path = "core/?.lua;" .. package.path
local S = require("core")
local data = require("data")

local ram = S.ram()
local V, PLOT = S.V, S.PLOT
local function g(k) return ram[V[k]] or 0 end

-- zeroed RAM with the sprite data loaded, then a new match
local function fresh()
  for k in pairs(ram) do ram[k] = nil end
  for i = 1, #data.data do ram[data.base + i - 1] = data.data:byte(i) end
  S.start()
end

local fails = 0
local function check(name, ok, detail)
  if ok then
    print("ok    " .. name)
  else
    fails = fails + 1
    print("FAIL  " .. name .. (detail and (": " .. detail) or ""))
  end
end

local function row_solid(y)
  for by = 0, 11 do
    if ram[PLOT + y * 12 + by] ~= 0xFF then return false end
  end
  return true
end

local function row_blank(y)
  for by = 0, 11 do
    if ram[PLOT + y * 12 + by] ~= 0 then return false end
  end
  return true
end

-- 1. the field draws: bars, ticks, goal mouths, both players, ball
fresh()
check("top bar solid above the score ticks", row_solid(0) and row_solid(2) and row_solid(6))
local holes = 0
for x = 0, 95 do
  if (ram[PLOT + 3 * 12 + (x >> 3)] & (0x80 >> (x & 7))) == 0 then holes = holes + 1 end
end
check("5 ticks per side at score 5", holes == 30, holes .. " clear pixels in row 3")
check("bottom bar is solid over rows 55-63", row_solid(55) and row_solid(63))
check("serve position", g("ballx") == 48 and g("bally") == 35, g("ballx") .. "," .. g("bally"))
check("blank mid-field", row_blank(10) and row_blank(20) and row_blank(34))

-- 2. one jump goes up 14 rows and lands back on its own row
fresh()
S.frame({ { 0xFE, 3 } })
local lo, hi = 200, 0
for _ = 1, 200 do
  S.frame({})
  lo = math.min(lo, g("p1y")); hi = math.max(hi, g("p1y"))
end
check("jump peaks 14 rows up", lo == 35, "min y " .. lo)
check("jump lands where it started", g("p1y") == 49, "y " .. g("p1y"))

-- 3. the idle ball stays on the field and bounces off the floor
fresh()
local by_lo, by_hi, flips, prev = 200, 0, 0, nil
for _ = 1, 600 do
  S.frame({})
  local y, v = g("bally"), g("ballyv")
  by_lo = math.min(by_lo, y); by_hi = math.max(by_hi, y)
  if prev and v ~= prev then flips = flips + 1 end
  prev = v
end
check("ball stays inside the playfield", by_lo >= 9 and by_hi <= 55, by_lo .. ".." .. by_hi)
check("ball bounces", flips >= 1, "direction changes " .. flips)

-- 4. an AI match completes points and keeps both players on the floor
fresh()
ram[V.aigame] = 1
ram[V.aipause] = ram[0xA4DA + 5 + 2]            -- AI level 3
local goals, p2lo, p2hi = 0, 200, 0
for _ = 1, 3000 do
  S.frame({})
  p2lo = math.min(p2lo, g("p2y")); p2hi = math.max(p2hi, g("p2y"))
  if g("playflag") == 0 and not S.over then
    goals = goals + 1
    S.resolve_goal()
    ram[V.aipause] = ram[0xA4DA + 5 + 2]
  end
end
check("AI match scores", goals > 0, goals .. " goals in 3000 frames")
check("second player stays on the floor", p2lo >= 30 and p2hi <= 55, p2lo .. ".." .. p2hi)
check("score stays in range", g("score") >= 0 and g("score") <= 10, "score " .. g("score"))

-- 5. same input, same result
local function run()
  fresh()
  local acc = 0
  for i = 1, 300 do
    S.frame(i % 90 < 45 and { { 0xFE, 2 } } or {})
    acc = (acc + g("ballx") * 7 + g("bally")) & 0xFFFF
  end
  return acc
end
local a, b = run(), run()
check("deterministic", a == b, a .. " vs " .. b)

-- 6. replay a trace recorded from the original TI binary, field for field
do
  local path = io.open("test/trace.csv") and "test/trace.csv" or "trace.csv"
  local COLS = { "ballx", "bally", "ballxv", "ballyv", "balljump", "p1x", "p1y",
                 "p2x", "p2y", "p2xv", "p2yv", "timer1", "timer2", "playflag",
                 "score", "pointsscored" }
  local REFNAME = { pointsscored = "points" }
  local ref, maxf, header = {}, 0, true
  for line in io.lines(path) do
    if header then
      header = false
    else
      local f = {}
      for v in line:gmatch("[^,]+") do f[#f + 1] = tonumber(v) end
      local t = {}
      for i, name in ipairs(COLS) do t[REFNAME[name] or name] = f[i + 1] end
      ref[f[1]] = t
      if f[1] > maxf then maxf = f[1] end
    end
  end

  -- the keys the trace was recorded with: player 1 patrols right then left every
  -- 36 frames, player 2 mirrors it half a cycle later, nobody jumps
  local function keys_at(fi)
    local half = 36
    local k = {}
    k[1] = ((fi % 72) < half) and { 0xFE, 2 } or { 0xFE, 1 }
    local gx = (fi + half) % 72
    k[2] = (gx < half) and { 0xEF, 2 } or { 0xFB, 2 }
    return k
  end

  local function diff(f)
    local r = ref[f]
    if not r then return nil end
    local bad = {}
    for _, name in ipairs(COLS) do
      local rn = REFNAME[name] or name
      if g(name) ~= r[rn] then
        bad[#bad + 1] = ("%s %d!=%d"):format(rn, g(name), r[rn])
      end
    end
    return bad
  end

  fresh()
  local cur, matched, crossed, first_bad = 3, 0, 0, nil
  while cur < maxf do
    S.frame(keys_at(cur + 1))
    if g("playflag") == 0 and not S.over then
      -- the calculator spends seven frames animating the goal, then three
      -- redrawing; find the row where it agrees with us again
      crossed = crossed + 1
      S.resolve_goal()
      local at
      for k = cur + 1, math.min(cur + 16, maxf) do
        local bad = diff(k)
        if bad and #bad == 0 then at = k; break end
      end
      if at then
        while at + 1 <= maxf do
          local bad = diff(at + 1)
          if bad and #bad == 0 then at = at + 1 else break end
        end
        cur = at
      else
        cur = maxf
      end
    else
      cur = cur + 1
      local bad = diff(cur)
      if bad and #bad == 0 then
        matched = matched + 1
      else
        first_bad = first_bad or ("frame " .. cur .. ": " ..
          table.concat(bad or { "missing row" }, ", "))
        break
      end
    end
  end
  check("matches the original binary", first_bad == nil and matched >= 700,
        first_bad or (matched .. " frames"))
  print(("      %d frames identical, %d goals"):format(matched, crossed))
end

print(fails == 0 and "all checks passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
