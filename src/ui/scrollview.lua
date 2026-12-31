-- A layer that scrolls by whole rows once what is on it is too tall for its box, by a src/ui/scrollbar at its right.
local draw = require("src/ui/draw")
local scrollbar = require("src/ui/scrollbar")

local scrollview = {}

-- The space at each side of the scrollbar, and how wide that and the bar are in all.
local BAR_GAP = 2
scrollview.RIGHT = scrollbar.WIDTH + 2 * BAR_GAP

-- A box on parent, w wide with RIGHT more for the scrollbar and h tall, for what is allH tall and in rows step tall, so
-- that no control is ever cut in two. Returns { body, start(options), cancel(), destroy() }: body is the layer to
-- build on, cancel lets go of a held thumb and of what start was given, and destroy is run before parent goes. start is
-- run once body is built, with, each optional,
--
-- first            how far down it starts scrolled
-- fields           the text fields on it, { field, top, h } each. The client draws a field's text past the edge of the
--                  layer that cuts it, so one that is not wholly in view hides
-- holds            what holds the mouse on it, { cancel(), area } each, let go of as it scrolls, as a grab area does
--                  not go with it. area, optional, takes the wheel too
-- moved(scroll)    runs as how far down it is scrolled changes, and with 0 when it does not scroll
function scrollview.create(parent, w, h, allH, step)
  local scrolls = allH > h
  local shownH = scrolls and h // step * step or h
  local view = draw.new(ui.Layer, parent)
  draw.size(view, w + scrollview.RIGHT, shownH)
  -- Under all of it, for the wheel over what is between the controls.
  local back = draw.hitArea(draw.rect(view, draw.WINDOW.row, 0, 0, w, shownH))
  draw.set(back, "alpha", 0)
  local box = { body = draw.new(ui.Layer, view) }
  draw.size(box.body, w + scrollview.RIGHT, math.max(shownH, allH))
  local bar, fields, holds, moved = nil, {}, {}, nil

  local function letGo()
    for _, hold in ipairs(holds) do
      hold.cancel()
    end
  end

  local function scrollTo(to)
    local at = bar.set(to, allH)
    draw.pos(box.body, 0, -at)
    letGo()
    for _, each in ipairs(fields) do
      draw.set(each.field, "hidden", each.top < at or each.top + each.h > at + shownH)
    end
    moved(at)
  end

  -- Scrolls to where the scrollbar asks, but for a turn of the wheel in the middle of a drag of something on it.
  local function asked(to)
    if draw.held == nil or bar.isHeld() then
      scrollTo(to)
    end
  end

  function box.start(options)
    fields, holds, moved = options.fields or fields, options.holds or holds, options.moved or function() end
    if not scrolls then
      moved(0)
      return
    end
    bar = scrollbar.create(view, w + BAR_GAP, 0, shownH, asked, step)
    bar.wheel(back)
    bar.wheelOver(box.body)
    for _, hold in ipairs(holds) do
      if hold.area ~= nil then
        bar.wheel(hold.area)
      end
    end
    bar.grip(view, w + BAR_GAP, 0)
    scrollTo(options.first or 0)
  end

  function box.cancel()
    letGo()
    if bar ~= nil then
      bar.cancel()
    end
  end

  function box.destroy()
    if bar ~= nil then
      bar.destroy()
    end
  end

  return box
end

return scrollview
