import "CoreLibs/crank"
import "core"

local S, pd = Soccer, playdate
local gfx = pd.graphics
local SCALE, OX, OY = 3, 56, 24
local TICKS_PER_UPDATE = 3
local level, menu = 3, true

pd.display.setRefreshRate(S.HZ / TICKS_PER_UPDATE)
gfx.setBackgroundColor(gfx.kColorWhite)

local function span(x, y, width)
  gfx.fillRect(OX + x * SCALE, OY + y * SCALE, width * SCALE, SCALE)
end

local function draw_field()
  gfx.clear(gfx.kColorWhite)
  gfx.setColor(gfx.kColorBlack)
  S.draw(span)
end

local function draw_menu()
  draw_field()
  gfx.drawText("SLIME SOCCER", 142, 61)
  gfx.drawText("AI SPEED  " .. level, 146, 91)
  gfx.drawText("Up / Down or crank", 128, 113)
  gfx.drawText("A to start", 162, 139)
end

local function enter_menu()
  menu = true
  S.start()
  for _ = 1, 3 do S.frame() end
end

local function start_match()
  menu = false
  S.start(level)
end

local function p1keys()
  local keys = {}
  if pd.buttonIsPressed(pd.kButtonLeft)  then keys[#keys + 1] = { 0xFE, 1 } end
  if pd.buttonIsPressed(pd.kButtonRight) then keys[#keys + 1] = { 0xFE, 2 } end
  if pd.buttonIsPressed(pd.kButtonUp)    then keys[#keys + 1] = { 0xFE, 3 } end
  return keys
end

function pd.update()
  if menu then
    local change = -pd.getCrankTicks(4)
    if pd.buttonJustPressed(pd.kButtonUp) then change = change + 1 end
    if pd.buttonJustPressed(pd.kButtonDown) then change = change - 1 end
    level = math.max(1, math.min(5, level + change))
    if pd.buttonJustPressed(pd.kButtonA) then
      start_match()
      draw_field()
    else
      draw_menu()
    end
    return
  end

  if pd.buttonJustPressed(pd.kButtonB) then
    enter_menu()
    draw_menu()
    return
  end

  local keys = p1keys()
  local confirm = pd.buttonIsPressed(pd.kButtonA)
  for _ = 1, TICKS_PER_UPDATE do S.tick(keys, confirm) end
  draw_field()
  if S.over then
    gfx.drawText(S.score() == 0 and "LEFT WINS" or "RIGHT WINS", 148, 90)
    gfx.drawText("A to restart · B for menu", 107, 113)
    if pd.buttonJustPressed(pd.kButtonA) then start_match() end
  elseif S.waiting then
    gfx.drawText("A to serve", 163, 91)
  end
end

enter_menu()
