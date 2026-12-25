-- The damage meter's handles: a grip in its panel's corner, whose drag sizes it, and left of that a padlock, which a
-- click opens for a drag from anywhere on the panel to move it. Both show with the mouse on the panel. What takes the
-- presses is straight on the layer that spans the game window, the only place src/ui/grab can hold one anywhere.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local paint = require("src/ui/paint")
local scrollbar = require("src/ui/scrollbar")

local meterhandles = {}

local set = draw.set
local on = draw.on
local opaque = draw.opaque
-- The side of the grip, its squares, each { x, y } of one DOT wide, as steps up to the panel's corner, and the side of
-- the box in that corner that takes its press.
local GRIP, DOT = 12, 2
local GRIP_DOTS = { { 8, 0 }, { 4, 4 }, { 8, 4 }, { 0, 8 }, { 4, 8 }, { 8, 8 } }
local CORNER = GRIP + 2
-- The box that takes the padlock's press, from the panel's corner and clear of the scrollbar, and the size of the icon
-- paint.padlock draws it for, which ends a pixel inside that box.
local LOCK, LOCK_ICON = { x = -28 - scrollbar.WIDTH, y = -16, w = 20, h = 16 }, 28

-- A clear hit area straight on root, the layer that spans the game window, which hides with the HUD.
function meterhandles.area(root)
  local area = draw.hitArea(draw.rect(root, 0, 0, 0, 0, 0))
  set(area, "alpha", 0)
  draw.hudLayer(area, true)
  return area
end

-- The handles of the panel drawn on layer, over all it holds so far. panelArea is a meterhandles.area built before
-- layer, so under it: that takes the wheel, the hover and each press which no button on the panel does. deps:
--
-- resize, move          the two drags, each { start(), by(dx, dy), finish(), cancel() }, by and cancel returning
--                       whether they changed the panel
-- moved()               run as one did
-- turn(delta)           scrolls by a turn of the wheel
-- setLocked(locked)     locks or unlocks the panel
--
-- Returns the functions below, and areas, the hit areas on root.
function meterhandles.create(root, layer, panelArea, deps)
  local cornerArea = meterhandles.area(root)
  local grip = draw.new(ui.Canvas, layer)
  draw.size(grip, GRIP, GRIP)
  -- The padlock with its shackle shut and open, and how far the icon of each is from its canvas, with its hit area.
  local shut, open = { canvas = draw.new(ui.Canvas, layer) }, { canvas = draw.new(ui.Canvas, layer) }
  local lockArea = draw.hitArea(draw.rect(layer, 0, 0, 0, LOCK.w, LOCK.h))
  set(lockArea, "alpha", 0)

  -- Draws the grip and the padlocks, once for each scale of the HUD.
  local function paintMarks()
    if not draw.stale(grip, GRIP) then
      return
    end
    grip:Clear()
    for _, dot in ipairs(GRIP_DOTS) do
      paint.rect(grip, dot[1], dot[2], DOT, DOT, opaque(draw.COLOURS.text))
    end
    for _, lock in ipairs({ shut, open }) do
      lock.x, lock.y = paint.padlock(lock.canvas, LOCK_ICON, lock == open)
    end
  end

  -- Where the panel is, as a src/elements/view position, its size and whether it is locked.
  local at, w, h, locked = nil, 0, 0, true
  -- Which of the hit areas the mouse is on.
  local hovered = {}
  local handles = { areas = { panelArea, cornerArea } }

  local function showMarks()
    local shown = next(hovered) ~= nil
    set(grip, "hidden", not shown)
    set(shut.canvas, "hidden", not shown or not locked)
    set(open.canvas, "hidden", not shown or locked)
  end

  -- The src/ui/grab hold of area for drag, one of the two in deps, begun by press.
  local function holdOf(area, drag, press)
    return grab.hold(area, {
      press = press,
      move = function(dx, dy)
        if drag.by(dx, dy) then
          deps.moved()
        end
      end,
      release = function()
        drag.finish()
      end,
      cancel = function()
        if drag.cancel() then
          deps.moved()
        end
      end,
    })
  end
  local sizing = holdOf(cornerArea, deps.resize, deps.resize.start)
  local moving = holdOf(panelArea, deps.move, function()
    if locked then
      return false
    end
    deps.move.start()
  end)

  -- Puts the hit areas where the panel and its corner are.
  local function rest()
    if at ~= nil then
      moving.rest(at.x, at.y, w, h, at.anchorX, at.anchorY)
      sizing.rest(at.x + w - CORNER, at.y + h - CORNER, CORNER, CORNER, at.anchorX, at.anchorY)
    end
  end

  -- Follows the panel to where src/elements/view placed it, and to a new size.
  function handles.place(newAt)
    at = newAt
    rest()
  end
  function handles.fit(newW, newH)
    w, h = newW, newH
    paintMarks()
    draw.pos(grip, w - CORNER, h - CORNER)
    local x, y = w + LOCK.x, h + LOCK.y
    draw.pos(lockArea, x, y)
    for _, lock in ipairs({ shut, open }) do
      draw.pos(lock.canvas, x + LOCK.w - LOCK_ICON - 1 + lock.x, y + LOCK.h - LOCK_ICON - 1 + lock.y)
    end
    rest()
  end

  -- Shows the hit areas with the panel, or hides them. isLocked is whether a press leaves the panel where it is.
  function handles.show(shown, isLocked)
    locked = isLocked
    set(panelArea, "hidden", not shown)
    set(cornerArea, "hidden", not shown)
    if not shown then
      -- The client says nothing of the mouse leaving what hides under it.
      hovered[panelArea], hovered[cornerArea], hovered[lockArea] = nil, nil, nil
    end
    showMarks()
  end

  for _, area in ipairs({ panelArea, cornerArea, lockArea }) do
    on(area, "ONMOUSEOVER", function()
      hovered[area] = true
      showMarks()
    end)
    on(area, "ONMOUSELEAVE", function()
      hovered[area] = nil
      showMarks()
    end)
  end
  on(panelArea, "ONSCROLLWHEEL", function(_, delta)
    deps.turn(delta)
  end)
  on(lockArea, "ONCLICK", function()
    deps.setLocked(not locked)
  end)

  -- Frees what is not on the panel's layer.
  function handles.destroy()
    draw.destroy(panelArea)
    draw.destroy(cornerArea)
  end

  return handles
end

return meterhandles
