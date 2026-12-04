-- Slime Soccer, TI-83+/84+ (MirageOS). Original Z80 by Barrett Smith, 2009.
-- This file is a routine-for-routine transliteration of slime.asm: the game's
-- variables live at their real TI addresses inside a 64K RAM model, and the
-- 96x64 1-bit screen is plotSScreen at $9340. Collisions are pixel tests against
-- that buffer, exactly as on the calculator.
--
-- Lua 5.4: `&`, `>>`, `~` are integer ops, so 8-bit wrap is explicit and exact.

local M = {}

local scored = 0                  -- which side scored the goal being animated

local PLOT = 0x9340            -- plotSScreen, 12 bytes per row, 96x64
local VARS = 0x9872            -- appBackUpScreen, where the game keeps everything
local ram = {}

local function r(a) return ram[a] or 0 end
local function w(a, v) ram[a] = v & 0xFF end
local function s8(v) v = v & 0xFF; return v >= 0x80 and v - 0x100 or v end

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

-- Sean McLaughlin's sprite routines, clipping removed by the original author.
-- x is not bounds-checked: writes past the buffer land in the neighbouring
-- bytes of RAM, which is why the port keeps a real address space.
local function row_addr(x, y)
  local sx = x & 0xFF
  if sx >= 0x80 then sx = sx - 0x100 end
  local byte = sx < 0 and ((sx >> 3) - 1) or (sx >> 3)
  return PLOT + y * 12 + byte
end

local function blit(addr, x, y, or_mode)
  local k = x & 7
  for i = 0, r(addr) - 1 do
    local d = r(addr + 1 + i)
    local p = row_addr(x, y + i)
    if k == 0 then
      if or_mode then w(p, r(p) | d) else w(p, r(p) & (~d & 0xFF)) end
    elseif or_mode then
      w(p,     r(p)     | (d >> k))
      w(p + 1, r(p + 1) | ((d << (8 - k)) & 0xFF))
    else
      -- the AND version shifts with SLL (undocumented), so the bits it feeds in
      -- are 1s: byte 0 keeps its high k bits, byte 1 keeps its low 8-k
      local n, nd = 8 - k, (~d) & 0xFF
      w(p,     r(p)     & ((((0xFF << n) & 0xFF) | (nd >> k)) & 0xFF))
      w(p + 1, r(p + 1) & ((((nd << n) & 0xFF) | ((1 << n) - 1)) & 0xFF))
    end
  end
end

local function sprite_or(x, y, addr) blit(addr, x, y, true) end
local function sprite_and(x, y, addr) blit(addr, x, y, false) end

local function fill(dst, n, v)
  for i = 0, n - 1 do w(dst + i, v) end
end

local function clrgrphbuf() fill(PLOT, 768, 0x00) end

-- drawtop has no ret: it runs on into drawbottom, so one call paints both bars.
local function drawtop()
  w(PLOT, 0xFF); w(PLOT + 1, 0xFF); fill(PLOT + 1, 107, 0xFF)
  w(PLOT + 660, 0xFF); w(PLOT + 661, 0xFF); fill(PLOT + 661, 107, 0xFF)
end

local function drawnet()
  sprite_or(0, 40, SPR.leftgoal)                -- ld DE,40   -> x=0,  y=40
  sprite_or(0x58, 0x28, SPR.rightgoal)          -- ld DE,$5828 -> x=88, y=40
end

-- Score is one byte that walks down from 5. Each goal punches a 3x3 hole in the
-- top bar, so the bar doubles as the scoreboard.
local function drawscore()
  drawtop()
  local score = r(V.score)
  for b = score, 1, -1 do
    local d = (((b - score) & 0xFF) * 5 + 91) & 0xFF
    sprite_and(d, 3, SPR.score)
  end
  for b = score, 9 do
    local d = (((b - score) & 0xFF) * 5) & 0xFF
    sprite_and(d, 3, SPR.score)
  end
end

-- MirageOS pixeltest: returns whether the pixel is set. Out-of-range reads, which
-- the original allows to fall into neighbouring RAM, are treated as clear.
local function pixeltest(x, y)
  if x < 0 or y < 0 or x > 95 or y > 63 then return false end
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
  if x ~= 7 and x ~= 79 then w(base + 1, x) end -- equality test, not a range check
  w(base + 3, 0)
  if r(base + 2) == 0 then return end

  local t = r(base + 17)                        -- rr A: carry decides this frame
  local carry = t & 1
  w(base + 17, ((t >> 1) | ((t & 1) << 7)) & 0xFF)
  if carry == 0 then return end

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

-- A player touch re-seeds the ball's horizontal cadence from xpausetable. The
-- original walks B from 9 down to 0 (it decrements before testing) and reads
-- xpausetable[B-1], or entry 0 when B is 0.
local function testphit(base)
  local col = r(V.ballx)
  for d = 0, 1 do
    local c = (col + d * 4) & 0xFF
    for b = 9, 0, -1 do
      if ((r(base + 1) + b) & 0xFF) == c then
        w(V.ballxpause, r(XPAUSE + (b == 0 and 0 or b - 1)))
        return
      end
    end
  end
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
    local carry = bp & 1
    w(V.ballpause, ((bp >> 1) | ((bp & 1) << 7)) & 0xFF)
    if carry == 0 then goto dballx end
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
        if by < 8 or by >= 88 then           -- net posts
          if bx == 39 or bx == 40 then bounce() end
        else
          -- wall bounce height borrows p2's jump counter: IX still points at p2y
          w(V.ballyv, (-s8(r(V.ballyv))) & 0xFF)
          local j = (r(V.balljump) + 1) & 0xFF
          local ta = ((-s8(r(V.jump2))) >> 1) & 0xFF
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
  ::endballx::
  do                                          -- horizontal cadence, same rr trick
    local xp = r(V.ballxpause)
    local carry = xp & 1
    w(V.ballxpause, ((xp >> 1) | ((xp & 1) << 7)) & 0xFF)
    if carry == 0 then goto endmoveball end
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

-- The serve is painted over three frames, the way the original's restartgoal
-- works: the screen clears, then the net, then the kick-off state. The third
-- step is the run loop's own redraw, which changes nothing.
local serve_step = 0

local function set_kickoff()
  for _, k in ipairs({ "ballxv", "p2yv", "p1yv", "timer1", "timer2",
                       "p1xv", "p2xv", "balljump" }) do
    w(V[k], 0)
  end
  w(V.ballyv, 1); w(V.ballpause, 1); w(V.playflag, 1)
  w(V.p1y, 49); w(V.p2y, 49); w(V.ballx, 48); w(V.ballcurx, 48)
  w(V.p1x, 16); w(V.p2x, 72); w(V.bally, 35); w(V.ballcury, 35)
  drawscore()
  displayplayer(r(V.p1x), r(V.p1y), SPR.white)
  displayplayer(r(V.p2x), r(V.p2y), SPR.black)
  dispball()
end

local function serve_frame()
  if serve_step == 1 then drawnet()
  elseif serve_step == 2 then set_kickoff() end
  serve_step = serve_step + 1
  if serve_step > 3 then serve_step = 0 end
end

local function begin_serve()
  clrgrphbuf()
  serve_step = 1
end

function M.start()
  w(V.ballxpause, 0x7F); w(V.score, 5); w(V.pointsscored, 0)
  scored, M.over = 0, false
  goal_tick = 0
  begin_serve()
end

-- aipause is rotated every frame; the carry is the AI's turn to think, so the
-- speed setting is a bit pattern rather than a counter.
local function aintel()
  local ap = r(V.aipause)
  local carry = ap & 1
  w(V.aipause, ((ap >> 1) | ((ap & 1) << 7)) & 0xFF)
  if carry == 0 then return end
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
  return hit == 0 and 0xFF or ((0xFF & ~hit) & 0xFF)
end

-- One pass of the original's run loop. `keys` holds {row, bit} pairs.
-- A goal plays out over seven frames, the way the calculator slides the ball
-- while `goal:` loops, and only then does the score change and the next serve start.
local GOAL_TICKS = 7
local goal_tick = 0

local function settle_goal()
  if scored == 1 then w(V.score, (r(V.score) + 1) & 0xFF)
  elseif scored == -1 then w(V.score, (r(V.score) - 1) & 0xFF) end
  w(V.pointsscored, (r(V.pointsscored) + 1) & 0xFF)
  scored = 0
  local sc = r(V.score)
  M.over = (sc == 0 or sc == 10)          -- 0 is a left win, 10 a right win
  if not M.over then begin_serve() end
end

function M.frame(keys)
  keys = keys or {}
  if serve_step > 0 then serve_frame(); return end
  if r(V.playflag) == 0 then
    if M.over then return end             -- winner screen: nothing moves
    if goal_tick >= GOAL_TICKS then       -- the slide is done: score and re-serve
      goal_tick = 0
      settle_goal()
      return
    end
    goball()
    goal_tick = goal_tick + 1
    return
  end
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
  if r(V.playflag) == 0 and not M.over then
    goball()
    goal_tick = 1
  end

  return directin(keys, 0xBF)                 -- mode / alpha / del row
end

function M.ram() return ram end

M.V, M.PLOT = V, PLOT

-- Playdate's `import` runs every file in one shared global environment.
Soccer = M
return M
