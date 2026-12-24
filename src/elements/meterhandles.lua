-- The damage meter's handles: a grip in its panel's corner, whose drag sizes it, and left of that a padlock, which a
-- click opens for a drag from anywhere on the panel to move it. Both show with the mouse on the panel. What takes the
-- presses is straight on the layer that spans the game window, the only place src/ui/grab can hold one anywhere.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local scrollbar = require("src/ui/scrollbar")

local meterhandles = {}

local set = draw.set
local on = draw.on
local opaque = draw.opaque
-- The side of the grip, its squares, each { x, y } of a 2 px square, as steps up to the panel's corner, and the side of
-- the box in that corner that takes its press.
local GRIP = 12
local GRIP_DOTS = { { 8, 0 }, { 4, 4 }, { 8, 4 }, { 0, 8 }, { 4, 8 }, { 8, 8 } }
local CORNER = GRIP + 2
-- The box that takes the padlock's press, from the panel's corner and clear of the scrollbar, and the size of the icon
-- draw.padlock draws it for, which ends a pixel inside that box.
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
-- menuOpen()            whether the game's right click menu is open, which lets go of the panel
--
-- Returns the functions below.
function meterhandles.create(root, layer, panelArea, deps)
  local cornerArea = meterhandles.area(root)
  -- What is placed from the panel's bottom right corner: the grip, and the padlock shut and open with its hit area.
  local marks = draw.group()
  local grip = marks.add(draw.new(ui.Canvas, layer), -CORNER, -CORNER)
  draw.size(grip, GRIP, GRIP)
  for _, dot in ipairs(GRIP_DOTS) do
    grip:AddRectangle(dot[1], dot[2], 2, 2, opaque(draw.COLOURS.text))
  end
  local function padlock(isOpen)
    local canvas, x, y = draw.padlock(layer, 0, 0, LOCK_ICON, isOpen)
    return marks.add(canvas, LOCK.x + LOCK.w - LOCK_ICON - 1 + x, LOCK.y + LOCK.h - LOCK_ICON - 1 + y)
  end
  local shut, open = padlock(false), padlock(true)
  local lockArea = marks.add(draw.hitArea(draw.rect(layer, 0, 0, 0, LOCK.w, LOCK.h)), LOCK.x, LOCK.y)
  set(lockArea, "alpha", 0)

  -- Where the panel is, as a src/elements/view position, its size and whether it is locked.
  local at, w, h, locked = nil, 0, 0, true
  -- Which of the hit areas the mouse is on.
  local hovered = {}
  local handles = {}

  local function showMarks()
    local shown = next(hovered) ~= nil
    set(grip, "hidden", not shown)
    set(shut, "hidden", not shown or not locked)
    set(open, "hidden", not shown or locked)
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
      lost = deps.menuOpen,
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
    marks.place(w, h)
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

  -- Runs every frame to move a held panel, and returns before reading the mouse unless one is held.
  function handles.follow()
    moving.follow()
    sizing.follow()
  end

  -- Puts back a held panel, and returns whether one was held.
  function handles.cancel()
    return moving.cancel() or sizing.cancel()
  end

  -- Frees what is not on the panel's layer.
  function handles.destroy()
    draw.destroy(panelArea)
    draw.destroy(cornerArea)
  end

  return handles
end

return meterhandles
