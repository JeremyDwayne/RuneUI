-- A slider for a percent: a track with a gold fill up to its handle and a tick over 100%. A press anywhere on it takes
-- the handle to the cursor and drags it, with the cursor anywhere in the game window.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local paint = require("src/ui/paint")

local slider = {}

local COLOURS = draw.WINDOW
local TRACK_H = 6
local HANDLE_W, HANDLE_H = 12, 16
local TICK_W, TICK_H = 2, 5
-- The width of a slider.withBox's box, and the space between the two.
local BOX_W, BOX_GAP = 44, 8
-- The size of a slider.withBox.
slider.W, slider.H = BOX_W + BOX_GAP + controls.W, controls.H

-- A slider w by h at x, y on parent over limits, { min, max, step }. showing(n) runs as it shows n, also during a drag,
-- and pick(n) as one ends on another percent than it began at. Returns { show(n), close(), hold }: close comes before
-- parent is destroyed, and puts back a drag under way, and hold is its src/ui/grab hold.
function slider.create(parent, x, y, w, h, limits, showing, pick)
  local reach, range = w - HANDLE_W, math.max(1, limits.max - limits.min)
  local middle = h // 2
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x, y)
  draw.size(canvas, w, h)
  -- The percent last given to show, and the one drawn, which differ during a drag.
  local shown, drawn = limits.min, limits.min
  -- Where the handle's left was as a drag began, nil without one.
  local from = nil

  -- Where the handle's left is for n, and the percent for a place of it.
  local function leftOf(n)
    return math.floor(reach * clamp((n - limits.min) / range, 0, 1) + 0.5)
  end
  local function percentAt(left)
    local steps = clamp(left / reach, 0, 1) * range / limits.step
    return limits.min + math.floor(steps + 0.5) * limits.step
  end

  -- Draws the slider at the percent in drawn.
  local function paintSlider()
    local left, pixel = leftOf(drawn), draw.px(canvas, 1)
    canvas:Clear()
    local top = middle - TRACK_H // 2
    paint.box(canvas, 0, top, w, TRACK_H, draw.opaque(COLOURS.bronze), draw.opaque(COLOURS.border))
    paint.rect(canvas, pixel, top + pixel, left + HANDLE_W // 2, TRACK_H - 2 * pixel, draw.opaque(COLOURS.accent))
    if limits.max >= 100 then
      local tick = leftOf(100) + (HANDLE_W - TICK_W) // 2
      paint.rect(canvas, tick, middle - HANDLE_H // 2 - 1, TICK_W, TICK_H, draw.opaque(COLOURS.mutedText))
    end
    local edge, face = draw.opaque(COLOURS.accent), draw.opaque(COLOURS.button)
    paint.box(canvas, left, middle - HANDLE_H // 2, HANDLE_W, HANDLE_H, edge, face, 2)
  end
  draw.onRecolour(canvas, paintSlider)

  local function redraw(n)
    drawn = n
    showing(n)
    if draw.stale(canvas, n) then
      paintSlider()
    end
  end

  local edge = draw.hitArea(draw.rect(parent, COLOURS.border, x, y, w, h))
  draw.set(edge, "alpha", 0)
  local hold = grab.over(parent, {
    press = function(_, cx)
      from = leftOf(drawn)
      if cx < from or cx > from + HANDLE_W then
        from = clamp(cx - HANDLE_W // 2, 0, reach)
      end
      redraw(percentAt(from))
    end,
    move = function(dx)
      redraw(percentAt(from + dx))
    end,
    release = function()
      from = nil
      if drawn ~= shown then
        pick(drawn)
      end
    end,
    cancel = function()
      from = nil
      redraw(shown)
    end,
  })
  hold.add({ edge = edge, box = { x = x, y = y, w = w, h = h } })

  return {
    show = function(n)
      shown = n
      if from == nil then
        redraw(n)
      end
    end,
    close = hold.destroy,
    hold = hold,
  }
end

-- A slider at x, y on parent, slider.W by slider.H, right of a box that shows its percent and takes a typed one.
-- pick(n) runs for each percent dragged to or typed. Returns what slider.create does with field, the box's input field.
function slider.withBox(parent, x, y, limits, pick)
  local box = controls.numberField(parent, x, y, BOX_W, slider.H, limits.min, limits.max, pick, limits.step, "%")
  local left = x + BOX_W + BOX_GAP
  local bar = slider.create(parent, left, y, controls.W, slider.H, limits, box.show, pick)
  bar.field = box.field
  return bar
end

return slider
