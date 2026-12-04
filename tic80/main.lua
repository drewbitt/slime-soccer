local S = Soccer
local SCALE, OX, OY = 2, 24, 4
local INK, PAPER = 0, 12
local ai, level = false, 2
local clock, FPS = 0, 60

local function span(x, y, width)
  rect(OX + x * SCALE, OY + y * SCALE, width * SCALE, SCALE, INK)
end

local function keys()
  local k = {}
  -- TIC-80 has up/down/left/right at 0..3, repeated at 8..11 for P2.
  if btn(2) then k[#k + 1] = { 0xFE, 1 } end
  if btn(3) then k[#k + 1] = { 0xFE, 2 } end
  if btn(0) then k[#k + 1] = { 0xFE, 3 } end
  if btn(10) then k[#k + 1] = { 0xEF, 2 } end
  if btn(11) then k[#k + 1] = { 0xFB, 2 } end
  if btn(8) then k[#k + 1] = { 0xF7, 3 } end
  return k
end

function BOOT()
  clock = 0
  S.start(ai and level or nil)
end

function TIC()
  if btnp(6) then
    ai = not ai
    BOOT()
  elseif ai and btnp(7) then
    level = level % 5 + 1
    BOOT()
  elseif btnp(5) then
    BOOT()
  end

  clock = clock + S.HZ
  local held, confirm = keys(), btn(4)
  for _ = 1, clock // FPS do S.tick(held, confirm) end
  clock = clock % FPS
  cls(PAPER)
  S.draw(span)
  print(ai and "AI " .. level or "2P", 2, 4, INK)
  if S.over then
    print(S.score() == 0 and "LEFT WINS" or "RIGHT WINS", 84, 52, INK)
    print("B to restart", 90, 64, INK)
  elseif S.waiting then
    print("A to serve", 93, 54, INK)
  end
end
