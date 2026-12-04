-- Minimal stand-in for the Playdate Lua API, enough to run src/main.lua headless
-- and verify that the 1-bit buffer reaches the screen exactly. Not a simulator:
-- only the calls this game uses exist.

local M = {}

local W, H = 400, 240
local px = {}                                   -- 1 = black
for i = 0, W * H - 1 do px[i] = 0 end

local color = 0                                  -- 0 black, 1 white
local buttons = {}
local crank = 0

local gfx = {}
gfx.kColorBlack, gfx.kColorWhite, gfx.kColorClear = 0, 1, 2

function gfx.setColor(c) color = c end
function gfx.setBackgroundColor(c) M.bgcolor = c end
function gfx.clear(c)
  local v = (c == nil) and M.bgcolor or c
  local fill = (v == gfx.kColorWhite) and 0 or 1
  for i = 0, W * H - 1 do px[i] = fill end
end
function gfx.fillRect(x, y, w, h)
  local v = (color == gfx.kColorWhite) and 0 or 1
  if v == 0 then return end                      -- we only need to track black
  for yy = math.max(0, y), math.min(H - 1, y + h - 1) do
    for xx = math.max(0, x), math.min(W - 1, x + w - 1) do px[yy * W + xx] = 1 end
  end
end
function gfx.drawText(str, x, y) M.texts[#M.texts + 1] = { str, x, y } end

local playdate = {}
playdate.graphics = gfx
playdate.kButtonLeft, playdate.kButtonRight = "left", "right"
playdate.kButtonUp, playdate.kButtonDown = "up", "down"
playdate.kButtonA, playdate.kButtonB = "A", "B"
playdate.display = { setRefreshRate = function(r) M.rate = r end }
function playdate.buttonIsPressed(name) return buttons[name] == true end
function playdate.buttonJustPressed(name) return buttons[name] == "edge" end
function playdate.getCrankTicks(detents) return M.crank_ticks or 0 end

-- harness-facing bits
M.playdate = playdate
M.W, M.H = W, H
M.texts = {}
M.pixels = px
function M.press(name) buttons[name] = true end
function M.release(name) buttons[name] = nil end
function M.tap(name) buttons[name] = "edge" end
function M.clear_edges() for k, v in pairs(buttons) do if v == "edge" then buttons[k] = nil end end end
function M.pixel(x, y) return px[y * W + x] end
function M.after_frame() M.texts = {}; M.clear_edges() end

return M
