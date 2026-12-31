-- Dragging in edit mode. A drag of an overlay moves its element with everything anchored to it, snapping with guides,
-- one of an overlay's corner handle resizes it, and H, J, K and L nudge the locked element.
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local layout = require("src/lib/layout")
local util = require("src/lib/util")

local editdrag = {}

local set = draw.set

-- Pixels within which a drag snaps to another element or a line of the grid, or half the grid's spacing where that is
-- less, so a drag can stop on each line of a tight one.
local SNAP_RANGE = 6
-- Pixels a press may wander on each axis and still count as a click.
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
  -- The move under way: see startMove.
  local move = nil
  -- Shift and Ctrl as their key events report them; Keyboard.IsShiftDown reads false inside Event.Logic.
  local shift, ctrl = false, false

  -- A guide line across the window on each axis a move snapped.
  local guideX = draw.rect(edit.hud, draw.COLOURS.accent, 0, 0, 0, 0)
  local guideY = draw.rect(edit.hud, draw.COLOURS.accent, 0, 0, 0, 0)

  -- Shows the guides at x and y from the window's bottom center, hiding each that is nil.
  local function showGuides(x, y)
    set(guideX, "hidden", x == nil)
    set(guideY, "hidden", y == nil)
    if x ~= nil then
      draw.place(guideX, x, -edit.h, 0.5, 1)
      draw.size(guideX, edit.px(1), edit.h)
    end
    if y ~= nil then
      draw.place(guideY, -edit.w // 2, y, 0.5, 1)
      draw.size(guideY, edit.w, edit.px(1))
    end
  end
  showGuides(nil, nil)

  -- Moving ----------------------------------------------------------------------------------------------

  -- The box round the element called name and what moves with it, from its position, or only its own once an edge of
  -- the window keeps one of those from its place. What closes up without the element, as src/lib/layout's resolve says,
  -- does not move with it.
  local function boxRound(name)
    local at, own = edit.resolved[name], layout.boxOf(edit.elements[name])
    local box, anchors, home = edit.rectOf(name), util.copy(saved.anchors()), saved.homes()[name]
    for child, anchor in pairs(saved.anchors()) do
      if home ~= nil and anchor.target == name and anchor.side == home.side and not anchor.follow then
        anchors[child] = nil
      end
    end
    for _, child in ipairs(layout.chain(anchors, name)) do
      local element = edit.elements[child]
      if element ~= nil and element.inUse ~= false and element.bounds.w > 0 and element.bounds.h > 0 then
        if element.heldX ~= 0 or element.heldY ~= 0 then
          return own
        end
        box = layout.round(box, edit.rectOf(child))
      end
    end
    return { x = box.x - at.x, y = box.y - at.y, w = box.w, h = box.h }
  end

  -- x, y, a position for an element, moved as little as keeps around, its boxRound, in the window.
  local function inWindow(around, x, y)
    local dx, dy = layout.inside(layout.rect({ x = x, y = y }, around), edit.w, edit.h)
    return x + dx, y + dy
  end

  -- Starts moving o's element. The move resolves anchors again with o's own set aside, so o follows the cursor.
  local function startMove(o)
    edit.fitWindow()
    local positions, free, rects = util.copy(edit.resolved), {}, {}
    for name, anchor in pairs(saved.anchors()) do
      if name ~= o.name then
        free[name] = anchor
      end
    end
    for name, element in pairs(edit.elements) do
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
      around = boxRound(o.name),
      positions = positions,
      free = free,
      targets = targets,
    }
  end

  -- Places the moved element with its chain for a cursor dx, dy from the press, in whole units and all in the window,
  -- snapping unless snapping is off or Shift is held.
  local function moveBy(dx, dy)
    move.dx, move.dy = dx, dy
    if not move.strayed and math.max(math.abs(dx), math.abs(dy)) > edit.px(CLICK_SLOP) then
      move.strayed = true
      edit.tour.follow()
    end
    local from = move.from
    local x, y = math.floor(from.x + dx + 0.5), math.floor(from.y + dy + 0.5)
    local lineX, lineY = nil, nil
    if saved.snap() and not shift then
      local b = layout.boxOf(edit.elements[move.name])
      local box = { x = x + b.x, y = y + b.y, w = b.w, h = b.h }
      local lines = edit.grid.lines()
      local snapped = layout.snap(box, move.targets, math.min(edit.px(SNAP_RANGE), lines.step / 2), lines)
      x, y = snapped.x - b.x, snapped.y - b.y
      lineX, lineY = snapped.guideX, snapped.guideY
    end
    local keptX, keptY = inWindow(move.around, x, y)
    -- Where the window's edge keeps it off a line, that has no guide.
    showGuides(math.abs(keptX - x) <= 1 and lineX or nil, math.abs(keptY - y) <= 1 and lineY or nil)
    x, y = keptX, keptY
    move.to = { x = x, y = y, anchorX = from.anchorX, anchorY = from.anchorY }
    move.positions[move.name] = move.to
    local at = edit.view.resolve(edit.elements, saved, move.positions, move.free)
    edit.view.drawBorders(edit.elements, at)
    for name, o in pairs(edit.overlays.byName) do
      edit.view.place(edit.elements[name], at[name])
      edit.overlays.place(o, at[name])
    end
  end

  -- Saves o's element at position to, or its new gap and offset when it is anchored, captured against the rect it was
  -- placed against, as a target with no size or none built places it against its own target's edge.
  local function drop(o, to)
    local anchor = saved.anchors()[o.name]
    if anchor == nil then
      saved.setPosition(o.name, to)
      edit.placeAll()
      return
    end
    local placed = layout.placedPart(o.element.bounds)
    local target = edit.against[o.name] or edit.rectOf(anchor.target)
    -- Anchors it for its placed part to be at x, y.
    local function anchorAt(x, y)
      local rect = { x = x + placed.x, y = y + placed.y, w = placed.w, h = placed.h }
      local captured = layout.capture(rect, target, anchor.side, anchor.align)
      captured.target, captured.follow = anchor.target, anchor.follow
      saved.setAnchor(o.name, captured)
      edit.placeAll()
    end
    anchorAt(to.x, to.y)
    -- The room for its border and its target's, which a bar in line with that has none of, comes off the gap, also
    -- where the window's edge takes that room up.
    local at, element = edit.resolved[o.name], o.element
    local x, y = at.x - element.heldX, at.y - element.heldY
    if x ~= to.x or y ~= to.y then
      anchorAt(2 * to.x - x, 2 * to.y - y)
    end
  end

  local function stopMove()
    move = nil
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
    return grab.hold(area, {
      press = function()
        if edit.pick.choose(o) then
          return false
        end
        edit.pick.pressed(o.name)
        start(o)
      end,
      move = by,
      release = release,
      cancel = cancel,
    })
  end

  for _, o in pairs(edit.overlays.byName) do
    o.hold = holdOf(o, o.grab, startMove, moveBy, function()
      endMove(o)
    end, function()
      stopMove()
      edit.placeAll()
    end)
    if o.handle ~= nil then
      local resize = o.element.resize
      o.sizer = holdOf(o, o.handle, resize.start, function(dx, dy)
        if resize.by(dx, dy) then
          edit.placeAll()
        end
      end, function()
        resize.finish()
        edit.placeAll()
      end, function()
        resize.cancel()
        edit.placeAll()
      end)
    end
  end

  -- Whether an element is being moved, and not just clicked so far.
  function drag.moving()
    return move ~= nil and move.strayed == true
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
    if step == nil or o == nil or draw.held ~= nil or edit.pick.name ~= nil or (typed ~= nil and typed() > 0) then
      return
    end
    local from = edit.resolved[o.name]
    local x, y = inWindow(boxRound(o.name), from.x + step[1], from.y + step[2])
    drop(o, { x = x, y = y, anchorX = from.anchorX, anchorY = from.anchorY })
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
    grab.cancel()
    Event.KeyDown.Unsubscribe("runeuiEditModeKeys")
    Event.KeyUp.Unsubscribe("runeuiEditModeKeys")
    Event.WindowFocusChanged.Unsubscribe("runeuiEditModeKeys")
  end

  return drag
end

return editdrag
