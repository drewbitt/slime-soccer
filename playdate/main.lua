-- Slime Soccer -- Playdate front-end.
-- The game itself lives in core.lua (address-faithful port of the TI-83+/84+ Z80,
-- Barrett Smith 2009/2010). This file only reads the d-pad, ticks the core, and
-- paints the 96x64 1-bit graph buffer at 3x inside Playdate's 400x240 screen.
--
-- Build: ./build.sh   (needs PLAYDATE_SDK_PATH, produces SlimeSoccer.pdx)

import "core"
import "data"

local S = Soccer                        -- core.lua sets this global for `import`
local data = SlimData                   -- data.lua sets this one
local ram = S.ram()
local V = S.V
for i = 1, #data.data do ram[data.base + i - 1] = data.data:byte(i) end

local gfx = playdate.graphics
local SCALE, OX, OY = 3, 56, 24        -- 96*3 = 288 wide, 64*3 = 192 tall
local PLOT = S.PLOT
local XPAUSE = 0xA4DA                  -- the game's own xpausetable; AI levels index into it

playdate.display.setRefreshRate(30)
gfx.setBackgroundColor(gfx.kColorWhite)

-- precompute horizontal pixel runs for every possible 8-pixel byte: a full
-- 96x64 repaint is then 768 array reads plus a handful of fillRects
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
  gfx.setColor(gfx.kColorBlack)
  for y = 0, 63 do
    local base = PLOT + y * 12
    for by = 0, 11 do
      local b = ram[base + by] or 0
      if b ~= 0 then
        local runs = RUNS[b]
        for i = 1, #runs, 2 do
          gfx.fillRect(OX + (by * 8 + runs[i]) * SCALE, OY + y * SCALE,
                       runs[i + 1] * SCALE, SCALE)
        end
      end
    end
  end
end

-- TI key rows the core expects: bit 1 = left, 2 = right, 3 = up
local ROW_ARROWS = 0xFE
local function p1keys()
  local k = {}
  if playdate.buttonIsPressed(playdate.kButtonLeft)  then k[#k + 1] = { ROW_ARROWS, 1 } end
  if playdate.buttonIsPressed(playdate.kButtonRight) then k[#k + 1] = { ROW_ARROWS, 2 } end
  if playdate.buttonIsPressed(playdate.kButtonUp)    then k[#k + 1] = { ROW_ARROWS, 3 } end
  return k
end

-- menu: level 1..5 only. Level 6 would index one byte past the original
-- xpausetable (0xA4E4, zero-filled) and freeze the AI -- a quirk worth knowing,
-- not a bug worth shipping.
local state, level = "menu", 3
local HELP = { "A  start", "B  menu", "crank  level" }

local function set_level(n)
  level = math.max(1, math.min(5, n))
  ram[V.aipause] = ram[XPAUSE + 5 + level - 1] or 0xFF
  ram[V.aigame] = 1
end

local function start_match()
  set_level(level)
  S.start()
  state = "play"
end

-- the menu keeps a painted field behind the text; the core draws it over the
-- same three frames a real serve takes, so pump them once on entry
local function enter_menu()
  state = "menu"
  S.start()
  for _ = 1, 3 do S.frame({}) end
end

local function draw_menu()
  gfx.clear(gfx.kColorWhite)
  gfx.setColor(gfx.kColorBlack)
  gfx.drawText("SLIME SOCCER", 96, 40)
  gfx.drawText("TI-83+ original: B. Smith", 96, 62)
  gfx.drawText("AI SPEED  " .. level, 96, 96)
  for i = 1, #HELP do gfx.drawText(HELP[i], 96, 120 + (i - 1) * 18) end
  blit()
end

local function draw_hud()
  gfx.setColor(gfx.kColorBlack)
  gfx.drawText("AI " .. level, 4, 8)
  gfx.drawText("slime", 4, 26)
  gfx.drawText("soccer", 4, 42)
end

local crank_ticks = 0
function playdate.update()
  if state == "menu" then
    local d = playdate.getCrankTicks(4)          -- four detents = one level
    if d ~= 0 then level = math.max(1, math.min(5, level - d)); set_level(level) end
    if playdate.buttonJustPressed(playdate.kButtonA) then start_match() end
    draw_menu()
    return
  end

  if playdate.buttonJustPressed(playdate.kButtonB) then enter_menu(); draw_menu(); return end

  -- Playdate draws at 30 fps; tick the core twice so both builds play at the
  -- same speed as the TIC-80 cart, which ticks once per 60 Hz frame
  for _ = 1, 2 do S.frame(p1keys()) end

  gfx.clear(gfx.kColorWhite)
  blit()
  draw_hud()

  local score = ram[V.score]
  if S.over then
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(OX, OY + 120, 288, 40)
    gfx.setColor(gfx.kColorWhite)
    gfx.drawText(score == 0 and "LEFT WINS" or "RIGHT WINS", OX + 96, OY + 132)
    if playdate.buttonJustPressed(playdate.kButtonA) then start_match() end
  end
end

set_level(level)
enter_menu()
draw_menu()
