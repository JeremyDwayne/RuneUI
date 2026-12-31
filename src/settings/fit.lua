-- Where the HUD a profile starts with goes to clear the game's open windows, and the HUD scale that leaves it room.
-- Windows and parts are src/lib/layout rects from the bottom middle of the game window. Pure.
local layout = require("src/lib/layout")
local savedlayout = require("src/settings/savedlayout")
local savedscale = require("src/settings/savedscale")

local fit = {}

-- What hangs from the Major bar, from the middle of its top, with a template's sizes or 1.0.0's wider frames: the bars
-- with the buffs over them and the familiar's under them when on, then the player frame and the target frame, each with
-- what sits over it and two debuffs under it.
local AROUND = {
  { x = -190, y = -84, w = 380, h = 256 },
  { x = -470, y = -39, w = 280, h = 164 },
  { x = 190, y = -27, w = 302, h = 152 },
}
-- The space kept between those and a window under them.
local GAP = 6
-- The smallest HUD scale fit.scale goes down to, at which the text still reads.
local SMALLEST = 70

-- What hangs from the Major bar as rects, with its top up over the bottom.
function fit.around(up)
  local out = {}
  for i, part in ipairs(AROUND) do
    out[i] = { x = part.x, y = part.y - up, w = part.w, h = part.h }
  end
  return out
end

-- How far over the bottom of a game window height tall the Major bar's top goes to clear windows: as far as it starts
-- without any, or further, but never so far that the buffs over it pass the middle, where the player's character
-- stands. Also returns whether that clears them all.
function fit.major(height, windows)
  local up, most = savedlayout.MAJOR_HEIGHT * height / 1000, height / 2 + AROUND[1].y
  local from
  repeat
    from = up
    for _, window in ipairs(windows) do
      for i, r in ipairs(fit.around(up)) do
        if layout.touches(r.x, r.y, r.w, r.h + GAP, window, 0) then
          up = math.max(up, AROUND[i].y + r.h + GAP - window.y)
        end
      end
    end
  until up == from or up > most
  return math.min(up, most), up <= most
end

-- The HUD scale a new install starts at in a game window height by width with windows open, all in UI units: the one
-- that suits its size, or the largest under it at which the HUD clears them.
function fit.scale(height, width, windows)
  local start = savedscale.forWindow(height, width)
  for percent = start, SMALLEST, -savedscale.HUD.step do
    local scale = percent / 100
    local _, clear = fit.major(height / scale, layout.scaled(windows, 1 / scale))
    if clear then
      return percent
    end
  end
  return math.min(start, SMALLEST)
end

-- The top left of part, a rect, where it is or, when that is off a game window height by width or within taken, a list
-- of rects, as near to the point toward as it goes clear of them. nil when it fits nowhere.
function fit.free(part, toward, taken, height, width)
  local inside = part.x >= -width / 2 and part.x + part.w <= width / 2 and part.y >= -height and part.y + part.h <= 0
  for _, r in ipairs(taken) do
    inside = inside and not layout.touches(part.x, part.y, part.w, part.h, r, 0)
  end
  if inside then
    return part.x, part.y
  end
  return layout.beside(toward, part.w, part.h, taken, { x = -width / 2, y = -height, w = width, h = height })
end

return fit
