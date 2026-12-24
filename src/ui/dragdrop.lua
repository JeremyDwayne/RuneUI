-- Dragging the icons of a bar, or an entry of a list by its grip. A press on an item's hit area starts a drag once the
-- cursor travels a few pixels, and a small ghost follows the cursor. The client releases a press as soon as the cursor
-- leaves the pressed component, so while dragging the hit area grows into a large clear square centred on the cursor,
-- which a fast move between frames cannot leave.
local draw = require("src/ui/draw")

local dragdrop = {}

-- Pixels the cursor must travel after a press before it counts as a drag.
local DRAG_START = 3
-- Side of the clear square that follows the cursor during a drag.
local GRAB = 160
local GHOST_OFFSET = 8
-- How far the line where an icon would go reaches past the icon's top and bottom, and its width.
local LINE_REACH, LINE_W = 4, 2

-- What marks where a drop on layer would land. Returns show(target, box): an outline round box, the icon a src/lib/
-- editor drop target would swap with, or a line before it for one that inserts there. A nil target hides both.
function dragdrop.feedback(layer)
  local swapBox = draw.outline(layer, draw.WINDOW.accent, LINE_W)
  local line = draw.rect(layer, draw.WINDOW.accent, 0, 0, 0, 0)

  local function show(target, box)
    local swap = target ~= nil and target.kind == "swap"
    draw.hideAll(swapBox, not swap)
    draw.set(line, "hidden", target == nil or swap)
    if swap then
      draw.placeOutline(swapBox, box.x, box.y, box.w, box.h)
    elseif target ~= nil then
      draw.pos(line, box.x - LINE_W, box.y - LINE_REACH)
      draw.size(line, LINE_W, box.h + 2 * LINE_REACH)
    end
  end

  show(nil)
  return show
end

-- Drags for items on layer, with a ghost ghostSize across. handlers: ghost(item), a src/track/cooldowns-style tile
-- { icon, initials }; start(item) as a drag begins; move(item, x, y) and drop(item, x, y), in layer's coordinates;
-- finish(item) after a release or a cancel; and, each optional, press(item) as one is pressed and click(item) on a
-- release without dragging.
function dragdrop.create(layer, ghostSize, handlers)
  local ghost = draw.group()
  local ghostIcon = ghost.add(draw.new(ui.Sprite, layer), 0, 0)
  local ghostInitials =
    ghost.add(draw.text(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, ghostSize, ghostSize), 0, 0)
  draw.size(ghostIcon, ghostSize, ghostSize)
  draw.set(ghostIcon, "alpha", 0.7)
  ghost.set("hidden", true)

  -- The item held, with where the cursor was as it was pressed and whether it has moved since.
  local press = nil
  -- The cursor's offset from layer coordinates, measured on each press, and where it was last seen.
  local origin, lastX, lastY = { x = 0, y = 0 }, nil, nil

  local d = {}

  -- Ends a press: the hit area returns to its icon and the ghost hides.
  local function release()
    local p = press
    press = nil
    local box = p.item.box
    draw.pos(p.item.edge, box.x, box.y)
    draw.size(p.item.edge, box.w, box.h)
    ghost.set("hidden", true)
    return p
  end

  -- Ends a press without dropping or clicking. Returns whether one was held.
  function d.cancel()
    if press == nil then
      return false
    end
    handlers.finish(release().item)
    return true
  end

  function d.dragging()
    return press ~= nil and press.moved
  end

  -- Lets item be dragged: { edge, box }, its clear hit area and where that sits, { x, y, w, h }.
  function d.attach(item)
    draw.on(item.edge, "ONCLICK", function(_, x, y)
      -- The client sends no release for a press whose component hid.
      d.cancel()
      draw.pressAt(item.edge, x)
      local mx, my = draw.cursor()
      if mx == nil then
        return
      end
      origin.x, origin.y = mx - (item.box.x + x), my - (item.box.y + y)
      press, lastX, lastY = { item = item, startX = mx, startY = my, moved = false }, nil, nil
      if handlers.press ~= nil then
        handlers.press(item)
      end
    end)
    draw.on(item.edge, "ONRELEASE", function()
      if press == nil or press.item ~= item then
        return
      end
      local mx, my = draw.cursor()
      if release().moved then
        if mx ~= nil then
          handlers.drop(item, mx - origin.x, my - origin.y)
        end
      elseif handlers.click ~= nil then
        handlers.click(item)
      end
      handlers.finish(item)
    end)
  end

  -- Moves a drag with the cursor. Run every frame, it returns before reading the mouse unless a press is held.
  function d.follow()
    if press == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == lastX and my == lastY) then
      return
    end
    lastX, lastY = mx, my
    local item = press.item
    if not press.moved then
      if math.abs(mx - press.startX) + math.abs(my - press.startY) <= DRAG_START then
        return
      end
      press.moved = true
      handlers.start(item)
      draw.size(item.edge, GRAB, GRAB)
      draw.iconOrInitials(ghostIcon, ghostInitials, handlers.ghost(item))
    end
    local x, y = mx - origin.x, my - origin.y
    draw.pos(item.edge, x - GRAB // 2, y - GRAB // 2)
    ghost.place(x + GHOST_OFFSET, y + GHOST_OFFSET)
    handlers.move(item, x, y)
  end

  return d
end

return dragdrop
