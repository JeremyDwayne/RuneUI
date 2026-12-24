-- Reordering a list in the options window or edit mode by dragging a grip of six dots at each entry's left: the entry
-- dims while it is dragged and a gold line shows the gap it would drop into. Built on src/ui/dragdrop, so a press
-- starts a drag only once the cursor travels a few pixels and a click on the grip does nothing.
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")

local listdrag = {}

-- The grip's side, and its gap from the entry's left edge.
listdrag.GRIP = 20
listdrag.PAD = 4
-- Where an entry's text starts once a grip sits before it.
listdrag.TEXT_X = listdrag.PAD + listdrag.GRIP + 6

-- Grips for rows entries rowH tall from top on layer, x their left and w their width. deps: { count(), how many
-- entries come before the first after them that cannot move; fixed, optional, how many of those that open the list
-- cannot; first(), how many are scrolled above the first row; title(index), an entry's name for the ghost; dim(row,
-- dimmed); move(from, to), list indexes; and, optional, over(from, to) as the place it would drop at changes, finish()
-- after a drop or a cancel, and palette, { accent, border, mutedText } in place of the window's }.
function listdrag.create(layer, x, top, w, rowH, rows, deps)
  local W, fixed = deps.palette or draw.WINDOW, deps.fixed or 0
  local line = draw.rect(layer, W.accent, x, 0, w, 3)
  draw.set(line, "hidden", true)
  local items = {}
  local target = nil

  -- The list index an entry dropped at layer y goes in front of, from 1 to one past the last.
  local function slotAt(y)
    local last = math.min(rows, deps.count() - deps.first())
    local slot = math.floor(clamp((y - top) / rowH + 0.5, math.max(0, fixed - deps.first()), last))
    return deps.first() + slot + 1, slot
  end

  -- The list index of the entry whose grip is pressed, kept from the press, as a scroll mid drag shows another
  -- entry in its row, and that row.
  local held, heldRow = nil, nil

  -- Shows item's grip while its row holds a movable entry. A held one stays, as hiding it would end the press.
  local function showGrip(item)
    local index = deps.first() + item.row
    item.index = index > fixed and index <= deps.count() and index or nil
    if item.row ~= heldRow then
      draw.hideAll({ item.edge, item.dots }, item.index == nil)
    end
  end

  local drag = dragdrop.create(layer, 24, {
    press = function(item)
      held, heldRow = item.index, item.row
    end,
    ghost = function()
      return { initials = deps.title(held):sub(1, 3) }
    end,
    start = function(item)
      deps.dim(item.row, true)
    end,
    move = function(_, _, y)
      local was, slot = target
      target, slot = slotAt(y)
      if target ~= was and deps.over ~= nil then
        deps.over(held, target > held and target - 1 or target)
      end
      draw.pos(line, x, top + slot * rowH - 2)
      draw.set(line, "hidden", false)
    end,
    drop = function()
      if target ~= nil and held ~= nil then
        local to = target > held and target - 1 or target
        deps.move(held, to)
      end
    end,
    finish = function(item)
      target, held, heldRow = nil, nil, nil
      showGrip(item)
      draw.set(line, "hidden", true)
      deps.dim(item.row, false)
      if deps.finish ~= nil then
        deps.finish()
      end
    end,
  })

  local grips = {}
  for row = 1, rows do
    local y = top + (row - 1) * rowH + (rowH - listdrag.GRIP) // 2
    local item = { row = row, box = { x = x + listdrag.PAD, y = y, w = listdrag.GRIP, h = listdrag.GRIP } }
    item.edge = draw.hitArea(draw.rect(layer, W.border, item.box.x, y, listdrag.GRIP, listdrag.GRIP))
    draw.set(item.edge, "alpha", 0)
    item.dots = draw.new(ui.Canvas, layer)
    draw.pos(item.dots, item.box.x, y)
    draw.size(item.dots, listdrag.GRIP, listdrag.GRIP)
    for i = 0, 5 do
      local dx, dy = 6 + (i % 2) * 6, 3 + (i // 2) * 6
      item.dots:AddRectangle(dx, dy, 3, 3, draw.opaque(W.mutedText))
    end
    drag.attach(item)
    items[row] = item
    grips[row] = item.edge
  end

  return {
    -- Each row's hit area, for a page's wheel.
    grips = grips,
    -- Shows each grip whose row holds a movable entry. Run it after each change to what the rows hold.
    show = function()
      for _, item in ipairs(items) do
        showGrip(item)
      end
    end,
    follow = drag.follow,
    cancel = drag.cancel,
  }
end

return listdrag
