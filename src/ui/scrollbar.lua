-- A vertical scrollbar for a clipped list in the options window, drawn with the game's scrollbar sprites: an
-- arrow at each end, a track and a thumb. The wheel, the arrows, a click on the track above or below the thumb
-- and a drag of the thumb move it. Everything that scrolls does so through here, by whole rows too.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local id = require("src/data/gameids")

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
-- How far a turn of the wheel scrolls per unit of the delta it reports.
local WHEEL_STEP = 48

-- What the controls on a layer listen to that take the mouse from what is under them, and with it the wheel. A list
-- does not count, as an open one scrolls by it.
local TAKES_WHEEL = { ONCLICK = true, ONBUTTONPRESSED = true, ONCONTENTCHANGED = true }

-- Runs turn(units) as the wheel turns over c, units being how far down that scrolls, less than 0 for up.
function scrollbar.wheel(c, turn)
  on(c, "ONSCROLLWHEEL", function(_, delta)
    turn(math.floor(delta * WHEEL_STEP + 0.5))
  end)
end

-- A sprite of the game's named name, w by h at x, y on parent, tiled when tiling is true.
local function sprite(parent, name, x, y, w, h, tiling)
  local c = draw.new(ui.Sprite, parent)
  draw.pos(c, x, y)
  draw.size(c, w, h)
  set(c, "sprite", id.Sprite[name])
  if tiling then
    draw.tile(c)
  end
  return c
end

-- Where scrolling by units from scroll ends, in rows step tall: at the top of one, the next past where that falls, so
-- that an arrow, which scrolls by less than a row, still moves one.
function scrollbar.moved(scroll, units, step)
  local to = scroll + units
  if units > 0 then
    return -(-to // step) * step
  end
  return to // step * step
end

-- A scrollbar h tall at x, y on parent, for a view h tall. onScroll(y) asks the owner to scroll to y, which it does
-- by calling set. step, optional, is the height of a row for an owner that shows only whole ones: y is then always at
-- the top of one, while a held thumb still goes with the cursor. Returns:
--
-- set(scroll, contentH)    shows scroll within content contentH tall, and returns it kept in that
-- wheel(c)                 scrolls by the wheel over c
-- wheelOver(layer)         scrolls by the wheel over the controls on layer that do not scroll by it themselves
-- grip(layer, x, y)        builds the thumb's grab areas on layer, where the scrollbar sits at x, y. Run it after
--                          building everything they must sit above, and before the first set
-- isHeld()                 whether the thumb is being dragged
-- cancel()                 lets go of a held thumb
-- destroy()                frees what grip built on the screen layer, as destroying the owner's window does not
function scrollbar.create(parent, x, y, h, onScroll, step)
  step = step or 1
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
  -- The src/ui/grab hold of the thumb, with the thumb as its handle, the box of that and where its track starts.
  local hold, grip, box, trackTop
  -- The scroll as a press began, and the one a held thumb is at, which can be between two rows, or nil.
  local from, heldAt

  local function maxScroll()
    return math.max(0, contentH - h)
  end

  -- The thumb's top from the track's and its height.
  local function thumbBox()
    local th = math.max(MIN_THUMB, trackH * math.min(1, h / contentH))
    local max = maxScroll()
    local at = math.min(heldAt or scroll, max)
    return max == 0 and 0 or math.floor((trackH - th) * at / max + 0.5), math.floor(th)
  end

  -- Draws the thumb, with its grab area over it.
  local function showThumb()
    local ty, th = thumbBox()
    local top = trackY + ty
    draw.pos(thumb[1], x, top)
    draw.pos(thumb[2], x, top + END)
    draw.size(thumb[2], scrollbar.WIDTH, th - 2 * END)
    draw.pos(thumb[3], x, top + th - END)
    draw.hideAll(thumb, maxScroll() == 0)
    if hold ~= nil then
      box.y, box.h = trackTop + ty, th
      grip.box = maxScroll() > 0 and box or nil
      hold.place(grip)
    end
  end

  -- Puts the thumb where the view is, once it is let go.
  local function settle()
    heldAt = nil
    showThumb()
  end

  local function by(units)
    onScroll(scrollbar.moved(scroll, units, step))
  end
  local function wheel(c)
    scrollbar.wheel(c, by)
  end
  local function wheelOver(layer)
    local own = {}
    for _, c in ipairs(draw.listening(layer, { ONSCROLLWHEEL = true })) do
      own[c] = true
    end
    for _, c in ipairs(draw.listening(layer, TAKES_WHEEL)) do
      if not own[c] then
        wheel(c)
      end
    end
  end
  wheel(track)
  wheel(up)
  wheel(down)
  on(up, "ONCLICK", function()
    by(-ARROW_STEP)
  end)
  on(down, "ONCLICK", function()
    by(ARROW_STEP)
  end)
  on(track, "ONCLICK", function(_, _, cy)
    local ty, th = thumbBox()
    if cy < ty then
      by(-h)
    elseif cy > ty + th then
      by(h)
    end
  end)

  local function setScroll(to, height)
    contentH = height
    scroll = clamp(to, 0, maxScroll())
    showThumb()
    return scroll
  end

  return {
    set = setScroll,
    wheel = wheel,
    wheelOver = wheelOver,
    grip = function(layer, barX, barY)
      grip = { edge = draw.hitArea(draw.rect(layer, COLOURS.panel, 0, 0, 0, 0)) }
      box, trackTop = { x = barX, w = scrollbar.WIDTH }, barY + ARROW
      set(grip.edge, "alpha", 0)
      hold = grab.over(layer, {
        press = function()
          from = scroll
        end,
        move = function(_, dy)
          local _, th = thumbBox()
          heldAt = clamp(from + dy * maxScroll() / (trackH - th), 0, maxScroll())
          -- The nearest row, so that each place of the cursor always shows the same one.
          local nearest = math.floor(heldAt / step + 0.5) * step
          if nearest ~= scroll then
            onScroll(nearest)
          end
          showThumb()
        end,
        release = settle,
        cancel = settle,
      })
      hold.add(grip)
      wheel(grip.edge)
      wheel(hold.area)
    end,
    isHeld = function()
      return heldAt ~= nil
    end,
    cancel = function()
      hold.cancel()
    end,
    destroy = function()
      hold.destroy()
    end,
  }
end

return scrollbar
