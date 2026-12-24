-- A vertical scrollbar for a clipped list in the options window, drawn with the game's scrollbar sprites: an
-- arrow at each end, a track and a thumb. The wheel, the arrows, a click on the track above or below the thumb
-- and a drag of the thumb move it.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")

local scrollbar = {}

local set = draw.set
local on = draw.on
local COLOURS = draw.WINDOW

scrollbar.WIDTH = 16
-- The game's scrollbar sprites, an arrow's height, a thumb end's height and how far an arrow click scrolls.
local SPRITES = {
  up = "SCROLLBAR_V2_0",
  down = "SCROLLBAR_V2_1",
  track = "SCROLLBAR_DRAGGER_V2_3",
  thumbTop = "SCROLLBAR_DRAGGER_V2_0",
  thumbMiddle = "SCROLLBAR_DRAGGER_V2_1",
  thumbBottom = "SCROLLBAR_DRAGGER_V2_2",
}
local ARROW = 16
local END = 5
local ARROW_STEP = 32
local MIN_THUMB = 24
-- Pixels a turn of the wheel scrolls per unit of the delta it reports.
local WHEEL_STEP = 48

-- The pixels to scroll down for a wheel turn's delta.
function scrollbar.turned(delta)
  return math.floor(delta * WHEEL_STEP + 0.5)
end

-- A sprite of the game's named name, w by h at x, y on parent, tiled when tiling is true.
local function sprite(parent, name, x, y, w, h, tiling)
  local c = draw.new(ui.Sprite, parent)
  draw.pos(c, x, y)
  draw.size(c, w, h)
  set(c, "sprite", id.Sprite[name])
  if tiling then
    set(c, "isTiling", true)
  end
  return c
end

-- Rounds the scroll position to to a whole step, away from from, the one before it, so that an arrow's step, smaller
-- than a list's row, still moves it a row.
function scrollbar.snap(to, from, step)
  if to > from then
    return -(-to // step) * step
  end
  return to // step * step
end

-- A scrollbar h tall at x, y on parent, for a view h tall. onScroll(y) asks the owner to scroll to y, which it does
-- by calling set. Returns:
--
-- set(scroll, contentH)    shows scroll within content contentH tall, and returns it kept in that
-- wheel(c)                 scrolls by the wheel over c
-- grip(layer, x, y)        builds the thumb's grab areas on layer, where the scrollbar sits at x, y. Run it after
--                          building everything they must sit above
-- follow()                 run every frame
-- cancel()                 lets go of a held thumb, and returns whether one was
-- destroy()                frees what grip built on the screen layer, as destroying the owner's window does not
function scrollbar.create(parent, x, y, h, onScroll)
  local trackY = y + ARROW
  local trackH = h - 2 * ARROW
  local up = draw.hitArea(sprite(parent, SPRITES.up, x, y, scrollbar.WIDTH, ARROW))
  local down = draw.hitArea(sprite(parent, SPRITES.down, x, y + h - ARROW, scrollbar.WIDTH, ARROW))
  local track = draw.hitArea(sprite(parent, SPRITES.track, x, trackY, scrollbar.WIDTH, trackH, true))
  local thumb = {
    sprite(parent, SPRITES.thumbTop, x, trackY, scrollbar.WIDTH, END),
    sprite(parent, SPRITES.thumbMiddle, x, trackY, scrollbar.WIDTH, 0, true),
    sprite(parent, SPRITES.thumbBottom, x, trackY, scrollbar.WIDTH, END),
  }
  local scroll = 0
  local contentH = 0
  -- The thumb's grab area, and where the scrollbar sits on its layer.
  local grip, gripX, gripY
  -- The src/ui/grab holds of a press on the grab area, and of one over it on the screen layer, which goes on with the
  -- cursor outside the window.
  local near, far
  -- The scroll as a press began.
  local from

  local function maxScroll()
    return math.max(0, contentH - h)
  end

  -- The thumb's top from the track's and its height.
  local function thumbBox()
    local th = math.max(MIN_THUMB, trackH * math.min(1, h / contentH))
    local max = maxScroll()
    return max == 0 and 0 or math.floor((trackH - th) * scroll / max + 0.5), math.floor(th)
  end

  -- Puts the grab area over the thumb.
  local function placeGrip()
    local ty, th = thumbBox()
    near.rest(gripX, gripY + ARROW + ty, scrollbar.WIDTH, th)
    set(grip, "hidden", maxScroll() == 0)
    far.size(scrollbar.WIDTH, th)
    far.drop()
  end

  local function wheel(c)
    on(c, "ONSCROLLWHEEL", function(_, delta)
      onScroll(scroll + scrollbar.turned(delta))
    end)
  end
  wheel(track)
  wheel(up)
  wheel(down)
  on(up, "ONCLICK", function()
    onScroll(scroll - ARROW_STEP)
  end)
  on(down, "ONCLICK", function()
    onScroll(scroll + ARROW_STEP)
  end)
  on(track, "ONCLICK", function(_, _, cy)
    local ty, th = thumbBox()
    if cy < ty then
      onScroll(scroll - h)
    elseif cy > ty + th then
      onScroll(scroll + h)
    end
  end)

  local function setScroll(to, height)
    contentH = height
    scroll = clamp(to, 0, maxScroll())
    local ty, th = thumbBox()
    local top = trackY + ty
    draw.pos(thumb[1], x, top)
    draw.pos(thumb[2], x, top + END)
    draw.size(thumb[2], scrollbar.WIDTH, th - 2 * END)
    draw.pos(thumb[3], x, top + th - END)
    draw.hideAll(thumb, maxScroll() == 0)
    if grip ~= nil and not near.held() and not far.held() then
      placeGrip()
    end
    return scroll
  end

  local drag = {
    -- Under a press of its own the grab area grows and meets the mouse again, which must not put the other over it.
    hover = function()
      if near.held() then
        far.drop()
      end
    end,
    press = function()
      from = scroll
    end,
    move = function(_, dy)
      local _, th = thumbBox()
      if trackH > th then
        onScroll(from + dy * maxScroll() / (trackH - th))
      end
    end,
    release = placeGrip,
    cancel = placeGrip,
  }

  return {
    set = setScroll,
    wheel = wheel,
    grip = function(layer, barX, barY)
      gripX, gripY = barX, barY
      grip = draw.hitArea(draw.rect(layer, COLOURS.panel, 0, 0, 0, 0))
      set(grip, "alpha", 0)
      wheel(grip)
      near = grab.hold(grip, drag)
      local clear = draw.rect(draw.screen(layer), COLOURS.panel, 0, 0, 0, 0)
      wheel(clear)
      far = grab.over(grip, clear, 0, 0, drag)
      placeGrip()
    end,
    follow = function()
      near.follow()
      far.follow()
    end,
    cancel = function()
      local held = near.cancel()
      held = far.cancel() or held
      far.drop()
      return held
    end,
    destroy = function()
      far.destroy()
    end,
  }
end

return scrollbar
