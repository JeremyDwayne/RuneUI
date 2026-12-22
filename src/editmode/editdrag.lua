-- Dragging in edit mode. A drag of an overlay moves its element with everything anchored to it, snapping with guides,
-- one of an overlay's corner handle resizes it, and H, J, K and L nudge the locked element.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local layout = require("src/lib/layout")

local editdrag = {}

local set = draw.set

-- Pixels within which a drag snaps to another element, and the spacing of the grid it falls back to.
local SNAP_RANGE = 6
editdrag.GRID = 16
-- UI units a press may wander on each axis and still count as a click.
local CLICK_SLOP = 3
-- How far a press or key repeat of each nudge key moves the locked element: left, down, up and right.
local NUDGES = {
  [GameKey.H] = { -1, 0 },
  [GameKey.J] = { 0, 1 },
  [GameKey.K] = { 0, -1 },
  [GameKey.L] = { 1, 0 },
}

-- edit is what src/editmode/editmode shares with its parts, whose overlays this gives their holds. typed, optional,
-- returns above 0 while typed keys may be going into a text field, when the nudge keys do nothing.
function editdrag.create(edit, typed)
  local saved = edit.saved
  local drag = {}
  -- The src/ui/grab hold of the overlay being moved or the handle being dragged, or nil.
  local held = nil
  -- The move under way: see startMove.
  local move = nil
  -- Shift and Ctrl as their key events report them; Keyboard.IsShiftDown reads false inside Event.Logic.
  local shift, ctrl = false, false

  -- A guide line across the window on each axis a move snapped.
  local guideX = draw.rect(edit.root, draw.COLOURS.accent, 0, 0, 1, 0)
  local guideY = draw.rect(edit.root, draw.COLOURS.accent, 0, 0, 0, 1)

  -- Shows the guides at x and y from the window's bottom center, hiding each that is nil.
  local function showGuides(x, y)
    set(guideX, "hidden", x == nil)
    set(guideY, "hidden", y == nil)
    if x ~= nil then
      draw.place(guideX, x, -edit.h, 0.5, 1)
      draw.size(guideX, 1, edit.h)
    end
    if y ~= nil then
      draw.place(guideY, -edit.w // 2, y, 0.5, 1)
      draw.size(guideY, edit.w, 1)
    end
  end
  showGuides(nil, nil)

  -- Moving ----------------------------------------------------------------------------------------------

  -- Starts moving o's element. The move resolves anchors again with o's own set aside, so o follows the cursor.
  local function startMove(o)
    edit.fitWindow()
    local positions, free, bounds, rects = {}, {}, {}, {}
    for name, position in pairs(edit.resolved) do
      positions[name] = position
    end
    for name, anchor in pairs(saved.anchors()) do
      if name ~= o.name then
        free[name] = anchor
      end
    end
    for name, element in pairs(edit.elements) do
      bounds[name] = element.bounds
      if element.inUse ~= false then
        rects[name] = edit.rectOf(name)
      end
    end
    -- The window snaps like an element, so its edges and center lines win over the grid.
    local targets = layout.snapTargets(rects, saved.anchors(), o.name)
    targets[#targets + 1] = { x = -edit.w // 2, y = -edit.h, w = edit.w, h = edit.h }
    move = {
      name = o.name,
      shift = shift,
      ctrl = ctrl,
      from = edit.resolved[o.name],
      positions = positions,
      free = free,
      bounds = bounds,
      targets = targets,
    }
  end

  -- Places the moved element with its chain for a cursor dx, dy from the press, in whole UI units, snapping unless
  -- snapping is off or Shift is held.
  local function moveBy(dx, dy)
    move.dx, move.dy = dx, dy
    move.strayed = move.strayed or math.abs(dx) > CLICK_SLOP or math.abs(dy) > CLICK_SLOP
    local from = move.from
    local x, y = math.floor(from.x + dx + 0.5), math.floor(from.y + dy + 0.5)
    local lineX, lineY = nil, nil
    if saved.snap() and not shift then
      local b = move.bounds[move.name]
      local box = { x = x + b.x, y = y + b.y, w = b.w, h = b.h }
      local snapped = layout.snap(box, move.targets, SNAP_RANGE, editdrag.GRID)
      x, y = snapped.x - b.x, snapped.y - b.y
      lineX, lineY = snapped.guideX, snapped.guideY
    end
    showGuides(lineX, lineY)
    move.to = { x = x, y = y, anchorX = from.anchorX, anchorY = from.anchorY }
    move.positions[move.name] = move.to
    local at = edit.view.resolve(edit.elements, move.positions, move.free, saved.homes(), move.bounds)
    for name, o in pairs(edit.overlays.byName) do
      edit.view.place(edit.elements[name], at[name])
      edit.overlays.place(o, at[name])
    end
  end

  -- Saves o's element at position to, or its new gap and offset when it is anchored, captured against the rect it was
  -- placed against, as a target with no size or none built places it against its own target's edge.
  local function drop(o, to)
    local anchor = saved.anchors()[o.name]
    if anchor ~= nil then
      local target = edit.against[o.name] or edit.rectOf(anchor.target)
      local captured = layout.capture(layout.rect(to, o.element.bounds), target, anchor.side, anchor.align)
      captured.target, captured.follow = anchor.target, anchor.follow
      saved.setAnchor(o.name, captured)
    else
      saved.setPosition(o.name, to)
    end
    edit.placeAll()
  end

  local function stopMove()
    move, held = nil, nil
    showGuides(nil, nil)
  end

  -- Drops the moved element. A press whose cursor never strayed is a click instead, which puts the element back and
  -- opens its anchor, with Shift held locks onto it or unlocks it, or with Ctrl too lists what overlaps it.
  local function endMove(o)
    local m = move
    stopMove()
    if m.strayed then
      drop(o, m.to)
      return
    end
    edit.placeAll()
    if not m.shift then
      edit.pick.press(o)
    elseif m.ctrl then
      edit.listOverlaps(o.name)
    else
      edit.lock(edit.locked ~= o and o or nil)
    end
  end

  -- Holds -----------------------------------------------------------------------------------------------

  -- A hold of area, a hit area of overlay o, where start(o) runs as a press begins, unless a pick takes it, and the
  -- rest are src/ui/grab's handlers.
  local function holdOf(o, area, start, by, release, cancel)
    local hold
    hold = grab.hold(area, {
      press = function()
        if edit.pick.choose(o) then
          return false
        end
        edit.pick.pressed(o.name)
        start(o)
        held = hold
      end,
      move = by,
      release = release,
      cancel = cancel,
    })
    return hold
  end

  for _, o in pairs(edit.overlays.byName) do
    o.hold = holdOf(o, o.grab, startMove, moveBy, function()
      endMove(o)
    end, stopMove)
    if o.handle ~= nil then
      local resize = o.element.resize
      o.sizer = holdOf(o, o.handle, resize.start, function(dx, dy)
        if resize.by(dx, dy) then
          edit.placeAll()
        end
      end, function()
        held = nil
        resize.finish()
        edit.placeAll()
      end, function()
        held = nil
        resize.cancel()
      end)
    end
  end

  -- Runs every frame.
  function drag.follow()
    if held ~= nil then
      held.follow()
    end
  end

  function drag.isHeld()
    return held ~= nil
  end

  -- Ends a drag without saving, only one of overlay o when it is given. Returns whether it did.
  function drag.cancel(o)
    return held ~= nil and (o == nil or held == o.hold or held == o.sizer) and held.cancel()
  end

  -- Puts a moved element back under the cursor, after everything was placed.
  function drag.refollow()
    if move ~= nil and move.to ~= nil then
      moveBy(move.dx, move.dy)
    end
  end

  -- Keys ------------------------------------------------------------------------------------------------

  local function modifiers(e, down)
    if e.gameKey == GameKey.SHIFT then
      shift = down
    elseif e.gameKey == GameKey.CONTROL then
      ctrl = down
    end
  end

  Event.KeyDown.Subscribe("runeuiEditModeKeys", function(e)
    modifiers(e, true)
    local step, o = NUDGES[e.gameKey], edit.locked
    if step == nil or o == nil or held ~= nil or edit.pick.name ~= nil or (typed ~= nil and typed() > 0) then
      return
    end
    local from = edit.resolved[o.name]
    drop(o, { x = from.x + step[1], y = from.y + step[2], anchorX = from.anchorX, anchorY = from.anchorY })
  end)
  Event.KeyUp.Subscribe("runeuiEditModeKeys", function(e)
    modifiers(e, false)
  end)
  -- A modifier's release goes to another window once this one loses focus, so losing it counts as a release.
  Event.WindowFocusChanged.Subscribe("runeuiEditModeKeys", function(e)
    if not e.hasFocus then
      shift, ctrl = false, false
    end
  end)

  function drag.destroy()
    drag.cancel()
    guideX:Destroy()
    guideY:Destroy()
    Event.KeyDown.Unsubscribe("runeuiEditModeKeys")
    Event.KeyUp.Unsubscribe("runeuiEditModeKeys")
    Event.WindowFocusChanged.Unsubscribe("runeuiEditModeKeys")
  end

  return drag
end

return editdrag
