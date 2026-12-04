-- Slime Soccer, TI-83+/84+ (MirageOS). Original Z80 by Barrett Smith, 2009.
-- This file is a routine-for-routine transliteration of slime.asm: the game's
-- variables live at their real TI addresses inside a 64K RAM model, and the
-- 96x64 1-bit screen is plotSScreen at $9340. Collisions are pixel tests against
-- that buffer, exactly as on the calculator.
--
-- Integer bit operations keep the Z80 byte wrap explicit.

local M = { HZ = 90 }

local PLOT = 0x9340            -- plotSScreen, 12 bytes per row, 96x64
local VARS = 0x9872            -- appBackUpScreen, where the game keeps everything
local ram = {}
local scored, serve_step, goal_tick, goal_delay = 0, 0, 0, 0

-- Bytes from Slime.8xp at their linked addresses. The pace lookups cross tables.
local data = table.concat({
  "\164\14\246\205\40\164\14\255\62\47\60\9\56\252\237\66",
  "\239\4\69\201\83\108\105\109\101\32\83\111\99\99\101\114",
  "\0\98\121\32\66\32\83\109\105\116\104\0\50\110\100\45",
  "\50\32\80\108\97\121\101\114\32\83\116\97\114\116\0\65",
  "\108\112\104\97\45\65\73\32\83\116\97\114\116\0\77\111",
  "\100\101\45\81\117\105\116\0\82\105\103\104\116\32\87\105",
  "\110\115\33\0\76\101\102\116\32\87\105\110\115\33\0\83",
  "\101\116\32\65\73\32\83\112\101\101\100\0\6\12\51\89",
  "\121\252\255\4\128\128\192\192\6\12\51\102\103\207\255\15",
  "\255\170\213\170\213\170\213\170\213\170\213\170\213\170\213\15",
  "\255\171\85\171\85\171\85\171\85\171\85\171\85\171\85\3",
  "\112\112\112\4\96\208\240\96\240\252\255\223\221\171\85\85",
  "\93\187\251\255"
})
for i = 1, #data do ram[0xA420 + i - 1] = data:byte(i) end

local function r(a) return ram[a] or 0 end
local function w(a, v) ram[a] = v & 0xFF end
local function s8(v)
  v = v & 0xFF
  return v >= 0x80 and v - 0x100 or v
end

local function rrc(v) return (v >> 1) | ((v & 1) << 7) end

-- Variable map, straight from the #defines at the top of slime.asm.
local V = {
  aigame = VARS + 0,  aipause = VARS + 1,  score = VARS + 2,  pointsscored = VARS + 3,
  p1y = VARS + 4,  p1x = VARS + 5,  p1yv = VARS + 6,  p1xv = VARS + 7,
  p2y = VARS + 8,  p2x = VARS + 9,  p2yv = VARS + 10, p2xv = VARS + 11,
  bally = VARS + 12, ballx = VARS + 13, ballyv = VARS + 14, ballxv = VARS + 15,
  playflag = VARS + 16, stopflag = VARS + 17, scoringrun = VARS + 18, ptouch = VARS + 19,
  jump1 = VARS + 20, timer1 = VARS + 21, hit1 = VARS + 22,
  jump2 = VARS + 24, timer2 = VARS + 25, hit2 = VARS + 26,
  ballpause = VARS + 28, ballcury = VARS + 29, ballcurx = VARS + 30, ballhit = VARS + 31,
  ballnexty = VARS + 32, ballnextx = VARS + 33, hitx = VARS + 34, hity = VARS + 35,
  balljump = VARS + 36, ballside = VARS + 37, ballxpause = VARS + 38,
}

-- Sprite and table addresses, as linked in the original build.
local SPR = {
  white = 0xA4A8, black = 0xA49C, legs = 0xA4A3,
  ball = 0xA4D3, leftgoal = 0xA4AF, rightgoal = 0xA4BF, score = 0xA4CF,
  offsets = 0xA4D8,            -- 2 bytes, then xpausetable runs on from 0xA4DA
}
local XPAUSE = 0xA4DA

-- The calculator's unclipped sprite routines wrap y*4 to a byte and
-- sign-extend x/8 before indexing the buffer. Later rows advance by 12 bytes.
local function blit(addr, x, y, or_mode)
  local shift = x & 7
  local p = PLOT + (y & 63) * 12 + s8(x) // 8
  for i = 1, r(addr) do
    local bits = r(addr + i)
    local first = bits >> shift
    if or_mode then w(p, r(p) | first)
    else w(p, r(p) & ~first) end
    if shift ~= 0 then
      local second = bits << (8 - shift)
      if or_mode then w(p + 1, r(p + 1) | second)
      else w(p + 1, r(p + 1) & ~second) end
    end
    p = p + 12
  end
end

local function sprite_or(x, y, addr) blit(addr, x, y, true) end
local function sprite_and(x, y, addr) blit(addr, x, y, false) end

local function fill(dst, n, v)
  for i = 0, n - 1 do w(dst + i, v) end
end

local function clrgrphbuf() fill(PLOT, 768, 0x00) end

local function draw_bars()
  fill(PLOT, 108, 0xFF)
  fill(PLOT + 660, 108, 0xFF)
end

local function drawnet()
  sprite_or(0, 40, SPR.leftgoal)
  sprite_or(88, 40, SPR.rightgoal)
end

local function drawscore()
  local score = r(V.score)
  for i = 0, score - 1 do sprite_and(91 - i * 5, 3, SPR.score) end
  for i = 0, 9 - score do sprite_and(i * 5, 3, SPR.score) end
end

local function pixeltest(x, y)
  -- MirageOS tests a byte in RAM even when the coordinates miss the screen.
  return (r(PLOT + y * 12 + (x >> 3)) & (0x80 >> (x & 7))) ~= 0
end

local function pixtestforhit(x, y)
  if not pixeltest(x, y) then return end
  w(V.hitx, x); w(V.hity, y); w(V.ballhit, 1)
end

local function up(base)
  if r(base + 2) ~= 0 then return end           -- already moving
  w(base + 2, 0xFF); w(base + 16, 15); w(base + 17, 1)
end
local function left(base)  w(base + 3, 0xFF) end
local function right(base) w(base + 3, 0x01) end

-- y at +0, x at +1, yv at +2, xv at +3, jump at +16, timer at +17
local function moveplayer(base)
  local x = (r(base + 1) + r(base + 3)) & 0xFF
  -- At either boundary the pending input survives into the next tick.
  if x ~= 7 and x ~= 79 then
    w(base + 1, x)
    w(base + 3, 0)
  end
  if r(base + 2) == 0 then return end

  local t = r(base + 17)
  w(base + 17, t >> 1)
  if (t & 1) == 0 then return end

  local j = r(base + 16)
  if j >= 0x80 then j = (-j) & 0xFF end
  w(base + 17, r(SPR.offsets + (j >> 1)))       -- shares the ball's pause table

  local nj = (r(base + 16) - 1) & 0xFF
  w(base + 16, nj)
  if nj == 0xF1 then w(base + 2, 0); w(base + 16, 0); return end   -- cp -15: landing
  if nj == 0 then w(base + 2, 1); return end                       -- turn around, no move
  w(base + 0, (r(base + 0) + r(base + 2)) & 0xFF)
end

local function displayplayer(x, y, spr)
  sprite_or(x, y, spr)
  sprite_or((x + 8) & 0xFF, (y + 2) & 0xFF, SPR.legs)
end

local function eraseplayer(x, y, spr)
  sprite_and(x, y, spr)
  sprite_and((x + 8) & 0xFF, (y + 2) & 0xFF, SPR.legs)
end

local function getballpause(a)
  w(V.balljump, a)
  w(V.ballpause, r(SPR.offsets + (a >> 2)))
end

local function dispball() sprite_or(r(V.ballx), r(V.bally), SPR.ball) end

-- The source checks offsets 9..0 against each side of the ball.
local function testphit(base)
  local dx = (r(V.ballx) - r(base + 1)) & 0xFF
  if dx > 9 then dx = (dx + 4) & 0xFF end
  if dx <= 9 then w(V.ballxpause, r(XPAUSE + math.max(0, dx - 1))) end
end

local function bounce()
  w(V.ballyv, 0xFF)
  local a, b = r(V.balljump), 10
  repeat
    a = (a - 1) & 0xFF
    if a == 1 then break end
    w(V.balljump, a)
    b = b - 1
  until b == 0
end

local function goball()
  sprite_and(r(V.ballx), r(V.bally), SPR.ball)

  -- vertical cadence: ballpause halves every frame and its low bit gates movement
  if r(V.playflag) ~= 0 then
    -- on a zero the original loads A with 1 and then rotates that same A, so the
    -- reload is part of the rotate; re-reading the byte instead wedges the ball
    local bp = r(V.ballpause)
    if bp == 0 then
      w(V.balljump, 1)
      bp = 1
    end
    w(V.ballpause, bp >> 1)
    if (bp & 1) == 0 then goto dballx end
  end

  do
    local cury = r(V.ballcury)
    if r(V.ballyv) == 1 then cury = (cury + 5) & 0xFF; w(V.ballcury, cury) end
    cury = (cury - 1) & 0xFF
    local bx = r(V.ballx)
    pixtestforhit((bx + 1) & 0xFF, cury)
    pixtestforhit((bx + 2) & 0xFF, cury)
    if r(V.ballhit) == 1 then
      local hy = r(V.hity)
      if hy == 55 then                       -- floor
        w(V.ballside, (r(V.ballside) - 1) & 0xFF)
        bounce()
      elseif r(V.playflag) == 0 then
        -- the ceiling test bails out when the point is already over
      elseif hy < 9 then                     -- ceiling
        w(V.ballyv, 1); w(V.balljump, 0xFE)
      else
        local by, bx = r(V.bally), r(V.ballx)
        if by < 8 or by >= 88 then
          -- The second test is SUB 39 followed by INC A, so it hits 38.
          if bx == 38 or bx == 39 then bounce() end
        else
          -- wall bounce height borrows p2's jump counter: IX still points at p2y
          w(V.ballyv, (-s8(r(V.ballyv))) & 0xFF)
          local j = (r(V.balljump) + 1) & 0xFF
          local ta = s8(-r(V.jump2)) // 2
          w(V.balljump, (j + ta) & 0xFF)
        end
      end
      w(V.ballhit, 0)
    end
  end

  do                                          -- endbally: apply vertical speed
    local by = (r(V.bally) + r(V.ballyv)) & 0xFF
    w(V.bally, by); w(V.ballcury, by)
    if r(V.ballyv) == 1 then
      getballpause((r(V.balljump) + 1) & 0xFF)
      goto dballx
    end
    getballpause((r(V.balljump) - 1) & 0xFF)
    if r(V.balljump) == 1 then w(V.ballyv, 1) end
  end

  ::dballx::
  if r(V.playflag) == 0 then goto skipballxpause end
  do
    local by, bx = r(V.bally), r(V.ballx)
    local y1, y2 = (by + 1) & 0xFF, (by + 2) & 0xFF
    pixtestforhit((bx - 1) & 0xFF, y1)
    pixtestforhit((bx - 1) & 0xFF, y2)
    if r(V.ballhit) ~= 1 then
      pixtestforhit((bx + 4) & 0xFF, y1)
      pixtestforhit((bx + 4) & 0xFF, y2)
    end
    if r(V.ballhit) == 1 then
      local bxx = r(V.ballx)
      if bxx >= 9 and bxx < 84 then          -- no rebounds inside the goals
        w(V.ballxv, r(V.hitx) >= bxx and 0xFF or 0x01)
        w(V.ballyv, 1)
        w(V.balljump, (r(V.balljump) + 3) & 0xFF)
        w(V.ballside, 4)
        testphit(V.p1y)
        testphit(V.p2y)
      end
      -- the original never clears ballhit here: it survives into the next frame,
      -- so the Y phase can act on a stale hit point
    end
  end
  do                                          -- horizontal cadence rotates the byte
    local xp = r(V.ballxpause)
    w(V.ballxpause, rrc(xp))
    if (xp & 1) == 0 then goto endmoveball end
    if r(V.ballside) ~= 0 then goto skipballxpause end
    w(V.ballxv, 0)
    goto endmoveball
  end
  ::skipballxpause::
  do
    local nx = (r(V.ballx) + r(V.ballxv)) & 0xFF
    if nx == 0 or nx == 93 then
      w(V.ballxv, (-s8(r(V.ballxv))) & 0xFF)
    else
      w(V.ballx, nx); w(V.ballcurx, nx)
    end
  end
  ::endmoveball::
  dispball()

  if r(V.bally) >= 39 then                    -- goaltest
    local bx = r(V.ballx)
    -- ball in the right net is a point for the left player, so the byte counting
    -- toward 10 goes down; the left net walks it up
    if bx >= 85 then w(V.playflag, 0); scored = -1
    elseif bx < 9 then w(V.playflag, 0); scored = 1 end
  end
end

-- The clear, nets, bars, and full kickoff are separate LCD copies.
local function set_kickoff()
  for _, k in ipairs({ "ballxv", "p2yv", "p1yv", "timer1", "timer2",
                       "p1xv", "p2xv", "balljump" }) do
    w(V[k], 0)
  end
  w(V.ballyv, 1); w(V.ballpause, 1); w(V.playflag, 1)
  w(V.p1y, 49); w(V.p2y, 49); w(V.ballx, 48); w(V.ballcurx, 48)
  w(V.p1x, 16); w(V.p2x, 72); w(V.bally, 35); w(V.ballcury, 35)
end

local function draw_kickoff()
  drawscore()
  displayplayer(r(V.p1x), r(V.p1y), SPR.white)
  displayplayer(r(V.p2x), r(V.p2y), SPR.black)
  dispball()
end

local function serve_frame()
  if serve_step == 1 then
    drawnet()
  elseif serve_step == 2 then
    set_kickoff()
    draw_bars()
  else
    draw_kickoff()
  end
  serve_step = (serve_step + 1) % 4
end

local function begin_serve()
  clrgrphbuf()
  serve_step = 1
end

function M.start(ai_level)
  w(V.aigame, ai_level and 1 or 0)
  if ai_level then w(V.aipause, r(XPAUSE + 4 + ai_level)) end
  w(V.ballxpause, 0x7F); w(V.score, 5); w(V.pointsscored, 0)
  scored, goal_tick, goal_delay = 0, 0, 0
  M.over, M.waiting = false, false
  begin_serve()
end

-- aipause is rotated every frame; the carry is the AI's turn to think, so the
-- speed setting is a bit pattern rather than a counter.
local function aintel()
  local ap = r(V.aipause)
  w(V.aipause, rrc(ap))
  if (ap & 1) == 0 then return end
  local base = V.p2y
  if r(V.balljump) < 4 and r(V.ballyv) == 1 and r(V.p2x) >= 48 then up(base) end
  if r(V.p2x) < r(V.ballx) then right(base)
  elseif r(V.ballx) >= 30 then left(base) end
end

-- TI key rows: bit 1 = left, 2 = right, 3 = up. Unpressed rows read $FF.
local function directin(keys, row)
  local hit = 0
  for i = 1, #keys do
    local k = keys[i]
    if k[1] == row then hit = hit | (1 << k[2]) end
  end
  return 0xFF & ~hit
end

-- A goal displays seven ball updates, then waits for Enter/2nd.
local function settle_goal(confirm)
  local score = (r(V.score) + scored) & 0xFF
  w(V.score, score)
  w(V.pointsscored, r(V.pointsscored) + 1)
  M.over = score == 0 or score == 10
  if M.over then
    draw_bars()
  elseif confirm then
    begin_serve()
  else
    M.waiting = true
  end
end

-- Advance one LCD copy. Keys are held {row, bit} pairs.
function M.frame(keys, confirm)
  if M.over then return end
  if serve_step > 0 then serve_frame(); return end
  if M.waiting then
    if confirm then
      M.waiting = false
      begin_serve()
    end
    return
  end
  if r(V.playflag) == 0 then
    if goal_tick == 7 then
      goal_tick = 0
      settle_goal(confirm)
    else
      goball()
      goal_tick = goal_tick + 1
    end
    return
  end

  keys = keys or {}
  goball()

  local p1, p2 = V.p1y, V.p2y
  eraseplayer(r(V.p1x), r(V.p1y), SPR.white)
  moveplayer(p1)
  local a = directin(keys, 0xFE)
  if (a & 0x02) == 0 then left(p1) end
  if (a & 0x04) == 0 then right(p1) end
  if (a & 0x08) == 0 then up(p1) end
  displayplayer(r(V.p1x), r(V.p1y), SPR.white)

  eraseplayer(r(V.p2x), r(V.p2y), SPR.black)
  moveplayer(p2)
  if r(V.aigame) ~= 0 then
    aintel()
  else
    a = directin(keys, 0xEF); if (a & 0x04) == 0 then left(p2) end
    a = directin(keys, 0xF7); if (a & 0x08) == 0 then up(p2) end
    a = directin(keys, 0xFB); if (a & 0x04) == 0 then right(p2) end
  end
  displayplayer(r(V.p2x), r(V.p2y), SPR.black)

  -- a goal detected in this pass starts the seven-frame slide immediately,
  -- which is what the calculator's goal loop does before its next ifastcopy
  if r(V.playflag) == 0 then
    goball()
    goal_tick = 1
  end
end

-- A goal copy includes nine MirageOS interrupts (~76 ms at 118 Hz) and
-- the LCD transfer. Approximate that interval with eight 90 Hz ticks.
function M.tick(keys, confirm)
  if goal_delay > 0 then
    goal_delay = goal_delay - 1
    return
  end
  M.frame(keys, confirm)
  if goal_tick > 0 and goal_tick < 7 then goal_delay = 7 end
end

local runs = {}
for byte = 1, 255 do
  local row, x = {}, 0
  while x < 8 do
    local start = x
    while x < 8 and (byte & (0x80 >> x)) ~= 0 do x = x + 1 end
    if x > start then
      row[#row + 1] = start
      row[#row + 1] = x - start
    else
      x = x + 1
    end
  end
  runs[byte] = row
end

function M.draw(span)
  for y = 0, 63 do
    local base = PLOT + y * 12
    for column = 0, 11 do
      local row = runs[r(base + column)]
      if row then
        for i = 1, #row, 2 do span(column * 8 + row[i], y, row[i + 1]) end
      end
    end
  end
end

function M.score() return r(V.score) end
function M.ram() return ram end

M.V, M.PLOT = V, PLOT

-- Playdate's `import` runs every file in one shared global environment.
Soccer = M
return M
