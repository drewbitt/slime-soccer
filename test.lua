-- Headless checks over the core. Run: lua test.lua
package.path = "core/?.lua;" .. package.path
local S = require("core")

local ram = S.ram()
local initial = {}
for addr, byte in pairs(ram) do initial[addr] = byte end
local V, PLOT = S.V, S.PLOT
local function g(k) return ram[V[k]] or 0 end

-- zeroed RAM with the sprite data loaded, then a new match with the serve painted
local function fresh(level)
  for k in pairs(ram) do ram[k] = nil end
  for addr, byte in pairs(initial) do ram[addr] = byte end
  S.start(level)
  for _ = 1, 3 do S.frame({}) end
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

-- 4. an AI match plays out: points land and a winner appears
fresh(3)
local goals, p2lo, p2hi, last = 0, 200, 0, g("score")
for f = 1, 20000 do
  -- player one patrols so the ball keeps coming back
  S.frame({ ((f % 72) < 36) and { 0xFE, 2 } or { 0xFE, 1 } }, true)
  p2lo = math.min(p2lo, g("p2y")); p2hi = math.max(p2hi, g("p2y"))
  if g("score") ~= last then goals = goals + 1; last = g("score") end
  if S.over then break end
end
check("AI match scores", goals > 0, goals .. " goals")
check("AI match reaches a winner", S.over, "score " .. g("score"))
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

-- 5b. a ball driven into the ceiling keeps playing
do
  fresh()
  -- hity < 9 sends the ball down with balljump = -2; the reload reads 63 bytes
  -- past the two-byte balloffsettable and lands on zero, and the original only
  -- recovers because it rotates the 1 it just loaded into A. Reading the byte
  -- back instead of the register wedges the ball, which is what this catches.
  ram[V.bally] = 12; ram[V.ballyv] = 0xFF
  ram[V.ballpause] = 0x55; ram[V.balljump] = 20
  local top = 99
  for _ = 1, 40 do
    S.frame({})
    top = math.min(top, g("bally"))
  end
  check("the ball reaches the ceiling", top <= 9, "highest y " .. top)
  check("and comes back down", g("bally") > top, "y " .. g("bally"))
  check("ballpause never stays stuck at zero", g("ballpause") ~= 0,
        "ballpause " .. g("ballpause"))
end

-- 6. the quirks that make the game feel like itself
do
  fresh()
  -- cadence registers are rotated right, not counted down
  check("ballxpause is 0x7F at serve", g("ballxpause") == 0x7F, ("0x%02X"):format(g("ballxpause")))
  S.frame({})
  check("ballxpause rotates, 0x7F -> 0xBF", g("ballxpause") == 0xBF, ("0x%02X"):format(g("ballxpause")))
  S.frame({})
  check("and again, 0xBF -> 0xDF", g("ballxpause") == 0xDF, ("0x%02X"):format(g("ballxpause")))

  -- the ball's pace indexes a 2-byte table that runs into xpausetable, so the
  -- acceleration curve comes from the overrun
  fresh()
  local seen, overrun = {}, false
  for _ = 1, 400 do
    S.frame({})
    local bp = g("ballpause")
    seen[bp] = true
    if bp == 0xAB or bp == 0x55 or bp == 0xDD or bp == 0xBB then overrun = true end
  end
  check("ball pace reads past balloffsettable", overrun and seen[0xF0] and seen[0xFC],
        "values seen: " .. (seen[0xF0] and "F0 " or "") .. (seen[0xFC] and "FC " or "") ..
        (seen[0xAB] and "AB " or "") .. (seen[0x55] and "55 " or ""))
end

-- Release at the wall preserves the pending move until an opposite input.
fresh()
for _ = 1, 12 do S.frame({ { 0xFE, 1 } }) end
S.frame()
check("wall keeps pending left input", g("p1x") == 8 and g("p1xv") == 255)
S.frame({ { 0xFE, 2 } })
S.frame()
check("opposite input releases wall contact", g("p1x") == 9)

-- The two early serve copies show the nets and then solid bars.
S.start()
check("serve begins with a clear display", row_blank(0) and row_blank(50))
S.frame()
check("nets before bars or players", row_blank(0) and not row_blank(50))
S.frame()
check("solid bars before score ticks", row_solid(3) and row_blank(35))
S.frame()
check("full kickoff on the next copy", not row_solid(3) and not row_blank(35))

-- Confirm is polled after all seven slide copies and starts a new serve.
fresh()
ram[V.ballx], ram[V.bally], ram[V.ballcury] = 86, 40, 40
S.tick()
local slide_y = g("bally")
for _ = 1, 7 do S.tick() end
check("goal slide holds a copy for eight clock ticks", g("bally") == slide_y)
S.tick()
check("ball advances on the next goal copy", g("bally") ~= slide_y)
for _ = 1, 40 do S.tick() end
check("score is unchanged through the seventh copy", g("score") == 5 and not S.waiting)
S.tick()
check("goal waits for a serve with the point scored", g("score") == 4 and S.waiting)
local wait_y = g("bally")
for _ = 1, 60 do S.tick({ { 0xFE, 2 } }) end
check("the scored goal stays on screen", S.waiting and g("bally") == wait_y and g("score") == 4)
S.tick(nil, true)
check("confirm clears for a new serve", not S.waiting and row_blank(0) and row_blank(50))
for _ = 1, 3 do S.tick() end
check("serve keeps the new score", g("score") == 4 and g("ballx") == 48 and g("bally") == 35)

-- 6. replay a trace recorded from the original TI binary, field for field
do
  local path = "test/trace.csv"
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

  fresh()
  local first_bad, goals, last_score = nil, 0, g("score")
  for f = 4, maxf do
    S.frame(keys_at(f), true)
    if g("score") ~= last_score then
      goals = goals + 1
      last_score = g("score")
    end
    local r = ref[f]
    for _, name in ipairs(COLS) do
      local rn = REFNAME[name] or name
      if g(name) ~= r[rn] then
        first_bad = first_bad or ("frame %d: %s %d!=%d"):format(f, rn, g(name), r[rn])
      end
    end
    if first_bad then break end
  end
  check("matches the original binary", first_bad == nil, first_bad)
  if not first_bad then print(("      %d frames, %d goals, every field identical"):format(maxf - 3, goals)) end
end

print(fails == 0 and "all checks passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
