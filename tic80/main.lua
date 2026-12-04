-- Slime Soccer -- TIC-80 front-end.
-- The game lives in core.lua (see ../core). This file reads two players' buttons,
-- ticks the core once per frame, and paints the 96x64 1-bit buffer at 2x inside
-- TIC-80's 240x136 screen.
--
-- build.sh concatenates core + data + this file into build/cart.lua and, when the
-- TIC-80 binary is on PATH, packs it into slime_soccer.tic.

local S = Soccer                          -- core.lua sets this global
local data = SlimData                     -- data.lua sets this one
local ram = S.ram()
for i = 1, #data.data do ram[data.base + i - 1] = data.data:byte(i) end

local V = S.V
local SCALE, OX, OY = 2, 24, 4            -- 96*2 = 192 wide, 64*2 = 128 tall
local INK, PAPER = 0, 12

-- one pass over the buffer per frame, drawing horizontal runs of set pixels
local RUNS = {}
for b = 0, 255 do
  local runs, x = {}, 0
  while x < 8 do
    if b & (0x80 >> x) ~= 0 then
      local s = x
      while x < 8 and (b & (0x80 >> x)) ~= 0 do x = x + 1 end
      runs[#runs + 1] = s
      runs[#runs + 1] = x - s
    else
      x = x + 1
    end
  end
  RUNS[b] = runs
end

local function blit()
  local PLOT = S.PLOT
  for y = 0, 63 do
    local base = PLOT + y * 12
    for by = 0, 11 do
      local b = ram[base + by] or 0
      if b ~= 0 then
        local runs = RUNS[b]
        for i = 1, #runs, 2 do
          rect(OX + (by * 8 + runs[i]) * SCALE, OY + y * SCALE,
               runs[i + 1] * SCALE, SCALE, INK)
        end
      end
    end
  end
end

-- TI key rows: player 1 is the arrow row, player 2 is the 4/6/8 keys
local function keys()
  local k = {}
  if btn(0) then k[#k + 1] = { 0xFE, 1 } end      -- P1 left
  if btn(1) then k[#k + 1] = { 0xFE, 2 } end      -- P1 right
  if btn(2) then k[#k + 1] = { 0xFE, 3 } end      -- P1 up
  if btn(8) then k[#k + 1] = { 0xEF, 2 } end      -- P2 left  (key 4)
  if btn(9) then k[#k + 1] = { 0xFB, 2 } end      -- P2 right (key 6)
  if btn(10) then k[#k + 1] = { 0xF7, 3 } end     -- P2 up    (key 8)
  return k
end

local function new_match(ai)
  S.start()
  ram[V.aigame] = ai and 1 or 0
  if ai then ram[V.aipause] = ram[0xA4DA + 5 + 1] end   -- AI level 2
end

function BOOT()
  new_match(false)                            -- two players by default
end

function TIC()
  if btnp(4) then new_match(ram[V.aigame] == 0) end     -- A toggles the AI
  if btnp(5) then new_match(ram[V.aigame] == 1) end     -- B restarts

  S.frame(keys())
  if ram[V.playflag] == 0 and not S.over then S.resolve_goal() end

  cls(PAPER)
  blit()

  local score = ram[V.score]
  print(("%d"):format(score), 2, 4, INK)
  print(ram[V.aigame] == 1 and "AI" or "2P", 2, 12, INK)
  if S.over then
    print(score == 0 and "LEFT WINS" or "RIGHT WINS", 84, 60, INK)
    print("B to restart", 90, 70, INK)
  end
end
