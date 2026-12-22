-- Reordering a list in the options window or edit mode by dragging a grip of six dots at each entry's left: the entry
-- dims while it is dragged and a gold line shows the gap it would drop into. Built on src/dragdrop, so a press starts a
-- drag only once the cursor travels a few pixels and a click on the grip does nothing.
local dragdrop = require("src/dragdrop")
local draw = require("src/draw")

local listdrag = {}

-- The grip's side, and its gap from the entry's left edge.
listdrag.GRIP = 20
listdrag.PAD = 4
-- Where an entry's text starts once a grip sits before it.
listdrag.TEXT_X = listdrag.PAD + listdrag.GRIP + 6

-- Grips for rows entries rowH tall from top on layer, x their left and w their width. deps: { count(), how many movable
-- entries open the list; first(), how many are scrolled above the first row; title(index), the entry at list index's
-- name for the ghost; dim(row, dimmed), dimming row while it is dragged; move(from, to), moving the entry at list index
-- from to index to; and, each optional, over(from, to), run as the place it would drop at changes, finish(), run after
-- a drop or a cancel, and palette, { accent, border, mutedText } in place of the window's }. Returns { show(),
-- follow(), cancel(), dragging(), grips }: show hides the grip of each row with no movable entry, follow and cancel run
-- as src/dragdrop's do, and grips holds each row's hit area, for a page's wheel.
function listdrag.create(layer, x, top, w, rowH, rows, deps)
  local W = deps.palette or draw.WINDOW
  local line = draw.rect(layer, W.accent, x, 0, w, 3)
  draw.set(line, "hidden", true)
  local items = {}
  local target = nil

  -- The list index an entry dropped at layer y goes in front of, from 1 to one past the last.
  local function slotAt(y)
    local slot = math.floor((y - top) / rowH + 0.5)
    slot = math.max(0, math.min(slot, math.min(rows, deps.count() - deps.first())))
    return deps.first() + slot + 1, slot
  end

  -- The list index of the entry whose grip is pressed, kept from the press, as a scroll mid drag shows another
  -- entry in its row, and that row.
  local held, heldRow = nil, nil

  -- Shows item's grip while its row holds a movable entry. A held one stays, as hiding it would end the press.
  local function showGrip(item)
    local index = deps.first() + item.row
    item.index = index <= deps.count() and index or nil
    if item.row ~= heldRow then
      draw.hideAll({ item.edge, item.dots }, item.index == nil)
    end
  end

  local drag = dragdrop.create(layer, 24, {
    press = function(item)
      held, heldRow = item.index, item.row
      return held ~= nil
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
    local item = { x = x + listdrag.PAD, y = y, size = listdrag.GRIP, row = row, alpha = 0 }
    item.edge = draw.hitArea(draw.rect(layer, W.border, item.x, y, listdrag.GRIP, listdrag.GRIP))
    draw.set(item.edge, "alpha", 0)
    item.dots = draw.new(ui.Canvas, layer)
    draw.pos(item.dots, item.x, y)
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
    grips = grips,
    show = function()
      for _, item in ipairs(items) do
        showGrip(item)
      end
    end,
    follow = drag.follow,
    cancel = drag.cancel,
    dragging = drag.dragging,
  }
end

return listdrag
