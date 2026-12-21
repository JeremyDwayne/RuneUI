-- A vertical scrollbar for a clipped list in the options window, drawn with the game's scrollbar sprites: an
-- arrow at each end, a track and a thumb. The wheel, the arrows, a click on the track above or below the thumb
-- and a drag of the thumb move it.
local draw = require("src/draw")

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
-- The wheel reports a delta per turn, each unit moving WHEEL_STEP px. A positive delta scrolls down, as in
-- the game's own lists.
local WHEEL_STEP = 48
local MIN_THUMB = 24
-- Side of a grab area while the thumb is held: it covers its whole layer, since the client releases a press as
-- soon as the cursor leaves the pressed component.
local GRAB = 8192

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

-- to snapped to a whole step, the next one from from in the way it moved, so an arrow step smaller than a list's
-- row still moves it a row.
function scrollbar.snap(to, from, step)
  if to > from then
    return -(-to // step) * step
  end
  return to // step * step
end

-- A scrollbar h tall at x, y on parent, for a view h tall. onScroll(y) asks the owner to scroll to y, which the
-- owner does by calling set. Returns { set, wheel, grip, follow, cancel, destroy }: set(scroll, contentH) shows scroll
-- within content contentH tall and returns scroll clamped to it; wheel(c) scrolls by the wheel over c;
-- grip(layer, gx, gy) builds the thumb's grab area on layer, where the scrollbar sits at gx, gy, after
-- everything it must sit above; follow runs every frame to move a held thumb; cancel ends a drag, as when the
-- window closes; destroy frees what grip built on the screen layer, which the owner calls as its window goes.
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
  -- The grab area and where the scrollbar sits on its layer, and the drag it holds: { y, scroll, on }, the
  -- cursor's y and the scroll as the press began and the grab area pressed, or nil. far is a second grab area
  -- over the thumb on the screen layer, which no layer clips, so a drag it holds goes on with the cursor outside
  -- the window. It is built with the grab area and stays hidden but while the cursor is on the thumb, so it
  -- never sits where the thumb is not, and destroy frees it, since destroying the window does not reach the
  -- screen layer.
  local grip, gx, gy, held, far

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
    draw.pos(grip, gx, gy + ARROW + ty)
    draw.size(grip, scrollbar.WIDTH, th)
    set(grip, "hidden", maxScroll() == 0)
    if far ~= nil then
      set(far, "hidden", true)
    end
  end

  local function wheel(c)
    on(c, "ONSCROLLWHEEL", function(_, delta)
      onScroll(scroll + math.floor(delta * WHEEL_STEP + 0.5))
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
    scroll = math.max(0, math.min(maxScroll(), to))
    local ty, th = thumbBox()
    local top = trackY + ty
    draw.pos(thumb[1], x, top)
    draw.pos(thumb[2], x, top + END)
    draw.size(thumb[2], scrollbar.WIDTH, th - 2 * END)
    draw.pos(thumb[3], x, top + th - END)
    draw.hideAll(thumb, maxScroll() == 0)
    if grip ~= nil and held == nil then
      placeGrip()
    end
    return scroll
  end

  local function buildGrip(layer, barX, barY)
    gx = barX
    gy = barY
    -- Makes c a grab area on home, its layer: a press on it holds the thumb and grows it over the layer, and the
    -- wheel scrolls. The screen layer reports its size, and a grab there takes exactly that.
    local function grabArea(c, home)
      set(c, "alpha", 0)
      wheel(c)
      on(c, "ONCLICK", function(_, cx)
        draw.pressAt(c, cx)
        local mx, my = draw.cursor()
        if mx == nil then
          return
        end
        held = { y = my, scroll = scroll, on = c }
        local screenW, screenH = tonumber(home.width), tonumber(home.height)
        if c == far and screenW ~= nil and screenH ~= nil then
          draw.pos(c, 0, 0)
          draw.size(c, screenW, screenH)
        else
          draw.pos(c, -GRAB // 2, -GRAB // 2)
          draw.size(c, GRAB, GRAB)
        end
      end)
      -- The client also releases a component under the pressed one as the cursor leaves it, though it took
      -- no press, so only the pressed one's release ends the drag.
      on(c, "ONRELEASE", function()
        if held ~= nil and held.on == c then
          held = nil
          placeGrip()
        end
      end)
      return c
    end
    grip = grabArea(draw.hitArea(draw.rect(layer, COLOURS.panel, 0, 0, 0, 0)), layer)
    local screen = draw.screen(layer)
    far = draw.hitArea(draw.rect(screen, COLOURS.panel, 0, 0, 0, 0))
    set(far, "hidden", true)
    grabArea(far, screen)
    on(far, "ONMOUSELEAVE", function()
      if held == nil then
        set(far, "hidden", true)
      end
    end)
    on(grip, "ONMOUSEOVER", function()
      local at = grip.xyGlobal
      if held ~= nil or at == nil or far == nil then
        return
      end
      local _, th = thumbBox()
      draw.pos(far, at.x, at.y)
      draw.size(far, scrollbar.WIDTH, th)
      set(far, "hidden", false)
      -- A window raised since far was built sits over it, so each show raises it again.
      far:MoveToFront()
    end)
    placeGrip()
  end

  -- Moves a held thumb with the cursor. Returns before reading the mouse unless it is held.
  local function follow()
    if held == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == held.lastX and my == held.lastY) then
      return
    end
    held.lastX = mx
    held.lastY = my
    local _, th = thumbBox()
    if trackH > th then
      onScroll(held.scroll + (my - held.y) * maxScroll() / (trackH - th))
    end
  end

  return {
    set = setScroll,
    wheel = wheel,
    grip = buildGrip,
    follow = follow,
    cancel = function()
      held = nil
      placeGrip()
    end,
    destroy = function()
      if far ~= nil then
        far:Destroy()
        far = nil
      end
    end,
  }
end

return scrollbar
