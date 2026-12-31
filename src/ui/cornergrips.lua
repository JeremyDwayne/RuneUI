-- The bottom corners of a src/ui/popupwindow, by which the player drags it to another size. While one is held a dashed
-- outline shows the size letting go would leave, and the window itself stays as it is.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local marks = require("src/ui/marks")
local paint = require("src/ui/paint")
local popup = require("src/ui/popup")

local cornergrips = {}

local W = draw.WINDOW
-- How far a corner's mark is from the window's edges, clear of its frame, and how far its grab area goes inside the
-- window, which is as far as the mark does, and past it.
local EDGE = 6
local INSIDE, PAST = EDGE + marks.SIZE, 6
local GRIP = INSIDE + PAST
-- The width of the dashes, and the box in the outline's bottom right that says what the size holds.
local DASH_W, LABEL_W, LABEL_H, LABEL_IN = 2, 110, 28, 18

-- The outline on over, hidden until show(x, y, size) puts it at x, y around size, as resize.snap gives it. Returns
-- that and hide().
local function outline(over)
  local layer = draw.new(ui.Layer, over)
  draw.set(layer, "hidden", true)
  local dashes = draw.new(ui.Canvas, layer)
  local box = draw.new(ui.Layer, layer)
  draw.size(box, LABEL_W, LABEL_H)
  draw.rect(box, W.accent, 0, 0, LABEL_W, LABEL_H)
  draw.inside(box, W.border, 0, 0, LABEL_W, LABEL_H)
  local label = draw.windowText(box, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, LABEL_W, LABEL_H)
  return function(x, y, size)
    draw.pos(layer, x, y)
    draw.size(layer, size.w, size.h)
    draw.size(dashes, size.w, size.h)
    dashes:Clear()
    paint.dashedBox(dashes, 0, 0, size.w, size.h, DASH_W, draw.opaque(W.accent))
    draw.pos(box, size.w - LABEL_W - LABEL_IN, size.h - LABEL_H - LABEL_IN)
    draw.set(label, "content", size.label)
    draw.set(layer, "hidden", false)
  end, function()
    draw.set(layer, "hidden", true)
  end
end

-- Adds them to the w by h window on root, a layer on over. bounds() gives the size of the game window, and resize is
-- as popupwindow.create takes it. Returns { rest(x, y), cancel() }: rest keeps them on the window as its top left goes
-- to x, y, and cancel lets go of one that is held.
function cornergrips.create(over, root, w, h, bounds, resize)
  local markY = h - INSIDE
  marks.draw(root, "gripLeft", EDGE, markY, W.text)
  marks.draw(root, "gripRight", w - INSIDE, markY, W.text)
  -- Where the window's top left is, and what letting go would leave: the size and where its top left goes.
  local x, y, size, to = 0, 0, nil, nil
  local show, hide

  local function hold(isLeft)
    local area = draw.hitArea(draw.rect(over, 0, 0, 0, 0, 0))
    draw.set(area, "alpha", 0)
    -- Shows what letting go would leave, with the top corner across from this one kept in place.
    local function outlineAt(snapped)
      if size ~= nil and snapped.w == size.w and snapped.h == size.h then
        return
      end
      local screenW, screenH = bounds()
      local left, top =
        popup.place({ x = isLeft and x + w - snapped.w or x, y = y }, snapped.w, snapped.h, screenW, screenH)
      size, to = snapped, { x = draw.pixels(over, left), y = draw.pixels(over, top) }
      show(left, top, size)
    end
    local function away()
      size = nil
      hide()
    end
    return grab.hold(area, {
      press = function()
        outlineAt(resize.snap(w, h))
      end,
      move = function(dx, dy)
        outlineAt(resize.snap(w + (isLeft and -dx or dx), h + dy))
      end,
      release = function()
        local picked = size
        away()
        if picked.w ~= w or picked.h ~= h then
          resize.done(picked, to)
        end
      end,
      cancel = away,
    })
  end
  local left, right = hold(true), hold(false)
  -- Over the grab areas, one of which fills the game window while it is held.
  show, hide = outline(over)

  local grips = {}

  function grips.rest(toX, toY)
    x, y = toX, toY
    left.rest(x - PAST, y + markY, GRIP, GRIP)
    right.rest(x + w - INSIDE, y + markY, GRIP, GRIP)
  end

  function grips.cancel()
    left.cancel()
    right.cancel()
  end

  return grips
end

return cornergrips
