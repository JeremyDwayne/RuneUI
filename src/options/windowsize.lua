-- How large the options window draws: the percent its slider sets, and the columns and rows of settings its bottom
-- corners do, each as saved or as much of it as the game window holds.
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local modulelist = require("src/options/modulelist")
local popupwindow = require("src/ui/popupwindow")
local savedscale = require("src/settings/savedscale")
local slider = require("src/ui/slider")
local util = require("src/lib/util")

local windowsize = {}

local COLUMNS, ROWS = savedscale.COLUMNS, savedscale.ROWS
local FRAME_W, FRAME_H = 2 * popupwindow.BORDER, popupwindow.TITLE_H + popupwindow.BORDER
-- How tall the window is inside its frame without the rows of settings that a page of three columns shows.
local OTHER_H = 220
-- The slider in the title bar, between its name and its percent, all H high. A window of one column has no room for the
-- name, and a shorter slider.
local NAME_W, SLIDER_W, SHORT_W, PERCENT_W, GAP, H = 84, 120, 72, 34, 6, 20

-- The window with that many columns, and room for that many rows of settings:
--
-- { columns, rows,        those
--   sidebar,              the width of its sidebar, 0 where that folds into a list
--   w, h,                 its size inside its frame
--   frameW, frameH,       and with it
--   nameW, sliderW,       how wide the name of its slider and that are
--   asideW }              what is left of the X in its title bar
local function sizeOf(columns, rows)
  local size = { columns = columns, rows = rows, sidebar = modulelist.W, nameW = NAME_W, sliderW = SLIDER_W }
  if columns == 1 then
    size.sidebar, size.nameW, size.sliderW = 0, 0, SHORT_W
  end
  size.w = size.sidebar + grid.PAD + grid.width(columns) + grid.RIGHT
  size.h = OTHER_H + rows * form.ROW_H
  size.frameW, size.frameH = size.w + FRAME_W, size.h + FRAME_H
  size.asideW = size.nameW + size.sliderW + PERCENT_W + 2 * GAP
  return size
end

-- The size of the game window that root spans, or no limit where that does not read.
local function screen(root)
  local w, h = draw.window(root)
  return w or math.huge, h or math.huge
end

-- The largest window of no more than that many columns and rows that a game window w by h holds at percent.
local function within(w, h, percent, columns, rows)
  while columns > COLUMNS.min and sizeOf(columns, rows).frameW * percent > 100 * w do
    columns = columns - 1
  end
  local fits = (100 * h / percent - FRAME_H - OTHER_H) // form.ROW_H
  return sizeOf(columns, util.whole(clamp(rows, ROWS.min, clamp(fits, ROWS.min, ROWS.max))))
end

-- How the window draws in a game window w by h when that many columns and rows at scale percent are saved, as
-- windowsize.of gives it.
local function drawn(w, h, scale, columns, rows)
  local all = savedscale.WINDOW
  local least = sizeOf(columns, math.min(rows, ROWS.default))
  local fits = 100 * math.min(w / least.frameW, h / least.frameH)
  local most = util.whole(clamp(fits // all.step * all.step, all.min, all.max))
  local percent = math.min(scale, most)
  local size = within(w, h, percent, columns, rows)
  size.percent, size.most = percent, most
  return size
end

-- How the window draws on root: its size, as sizeOf gives it, with its percent and most, the largest its slider goes
-- to. Where the game window cannot hold what is saved, the rows past the usual ones give way first, then the percent,
-- then the columns.
function windowsize.of(root, saved)
  local w, h = screen(root)
  return drawn(w, h, saved.windowScale(), saved.windowSize())
end

-- How the corners of the window on root resize it from size, as src/ui/popupwindow takes it. resized(save) runs as one
-- is let go, save() being what saves the new size and returns where the window's top left then goes.
function windowsize.corners(root, size, saved, resized)
  local corners = {}

  -- Of the size it is and all that fit the game window, the one whose corner is nearest. A smaller one can draw at a
  -- larger percent, so each is measured as this one draws.
  function corners.snap(w, h)
    local nearest, off = nil, math.huge
    local function try(one)
      local oneW, oneH = one.frameW * one.percent // size.percent, one.frameH * one.percent // size.percent
      local by = (oneW - w) ^ 2 + (oneH - h) ^ 2
      if by < off then
        nearest, off = { w = oneW, h = oneH, columns = one.columns, rows = one.rows }, by
      end
    end
    try(size)
    local screenW, screenH = screen(root)
    for columns = COLUMNS.min, COLUMNS.max do
      for rows = ROWS.min, ROWS.max do
        local one = drawn(screenW, screenH, saved.windowScale(), columns, rows)
        if one.columns == columns and one.rows == rows then
          try(one)
        end
      end
    end
    nearest.label = nearest.columns == 1 and "1 column" or nearest.columns .. " columns"
    return nearest
  end

  function corners.done(to, at)
    resized(function()
      saved.setWindowSize(to.columns, to.rows)
      return at
    end)
  end

  return corners
end

-- The src/ui/slider of its percent on aside, its box in the title bar. position() gives where the window's top left is,
-- and resized is as windowsize.corners takes it.
function windowsize.slider(root, aside, size, saved, position, resized)
  local y, all = (popupwindow.TITLE_H - H) // 2, savedscale.WINDOW
  local function text(x, w)
    return draw.windowText(aside, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, x, y, w, H)
  end
  if size.nameW > 0 then
    draw.set(text(0, size.nameW), "content", "Window size")
  end
  local percent = text(size.asideW - PERCENT_W, PERCENT_W)
  local limits = { min = all.min, max = size.most, step = all.step }
  local sizer = slider.create(aside, size.nameW + GAP, y, size.sliderW, H, limits, function(n)
    draw.set(percent, "content", n .. "%")
  end, function(n)
    local at = position()
    resized(function()
      saved.setWindowScale(n)
      -- The top right stays where it is, so that the slider stays under the cursor.
      return { x = at.x + size.frameW * (size.percent - windowsize.of(root, saved).percent) // 100, y = at.y }
    end)
  end)
  sizer.show(size.percent)
  return sizer
end

return windowsize
