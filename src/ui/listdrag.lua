-- Dragging the entries of a src/ui/rowlist into another order, by six dots at the left of each. While one is dragged
-- the list shows the order that letting go would leave, with an outline round that one.
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local util = require("src/lib/util")

local listdrag = {}

-- Where an entry's text starts once it has dots. A press anywhere to the left of that takes hold of it.
listdrag.TEXT_X = 30
-- Where the dots start, the side of one, how far apart they are, and the size of all six.
local DOTS_X, DOT, DOT_STEP, DOTS_W, DOTS_H = 10, 3, 6, 9, 15
local OUTLINE = 2

local function always()
  return true
end

-- The drag of list, a src/ui/rowlist with rows w wide and rowH tall, which calls the functions returned. drag:
--
-- move(item, to)     puts an entry at to, its new index, as it is let go
-- can(item)          optional, whether an entry can be dragged. Those that can are next to each other
-- over(entries)      optional, runs with every entry in its new order as that changes
-- order(item, at)    optional, for a list with rules of its own on where one goes: every entry in its new order, for
--                    the cursor at rows down the list
-- finish()           optional, runs once an entry was let go or put back
-- palette            optional, { ring, mutedText } in place of the window's
--
-- Returns { hits, area, order(items), show(), cancel(), destroy() }: hits are the hit areas over the dots, area the one
-- of them on the screen layer, order gives what the rows should show for the list's items, and show, run once they do,
-- draws the dots and the outline.
function listdrag.create(list, w, rowH, drag)
  local W, can, count = drag.palette or draw.WINDOW, drag.can or always, #list.rows
  -- What the list holds, and the entry pressed or nil: { item, items, y, order, to, told }, with what the list held
  -- then, how far down it the cursor is, its new order, the entry's index in that, and the index as over last ran.
  local listed, held = {}, nil

  local dots = {}
  for i, row in ipairs(list.rows) do
    dots[i] = draw.new(ui.Canvas, row.layer)
    draw.pos(dots[i], DOTS_X, (rowH - DOTS_H) // 2)
    draw.size(dots[i], DOTS_W, DOTS_H)
    local side = draw.trim(dots[i], DOT)
    for dot = 0, 5 do
      paint.rect(dots[i], dot % 2 * DOT_STEP, dot // 2 * DOT_STEP, side, side, draw.opaque(W.mutedText))
    end
  end
  local outline = draw.outline(list.layer, W.ring, OUTLINE)
  -- The src/ui/grab handle over the dots of every row that has them.
  local column = { edge = draw.hitArea(draw.rect(list.layer, 0, 0, 0, 0, 0)) }
  draw.set(column.edge, "alpha", 0)

  -- The row at y on the list, or the nearest.
  local function rowAt(y)
    return clamp(y // rowH + 1, 1, count)
  end

  -- What the list held, with the entry pressed in the place of the one the cursor is on, as far as it can go.
  local function reordered()
    local order, from = { table.unpack(held.items) }, util.indexOf(held.items, held.item)
    local to = list.first + rowAt(held.y)
    local step = to < from and -1 or 1
    while from ~= to and order[from + step] ~= nil and can(order[from + step]) do
      util.move(order, from, from + step)
      from = from + step
    end
    return order
  end

  local drags = dragdrop.create(list.layer, {
    press = function(_, _, y)
      local item = list.rows[rowAt(y)].item
      local at = util.indexOf(listed, item)
      held = { item = item, items = listed, y = y, to = at, told = at }
    end,
    move = function(_, _, y)
      held.y = y
      list.refill()
    end,
    drop = function()
      drag.move(held.item, held.to)
    end,
    finish = function()
      held = nil
      if drag.finish ~= nil then
        drag.finish()
      end
      list.refill()
    end,
  })
  drags.add(column)

  local grips = {
    hits = { column.edge, drags.area },
    area = drags.area,
    cancel = drags.cancel,
    destroy = drags.destroy,
  }

  function grips.order(items)
    listed = items
    if not drags.dragging() then
      return items
    end
    local at = list.first + clamp(held.y / rowH, 0, count)
    held.order = drag.order ~= nil and drag.order(held.item, at) or reordered()
    held.to = util.indexOf(held.order, held.item)
    return held.order
  end

  function grips.show()
    -- The first and last row with dots.
    local top, bottom = nil, nil
    for i, row in ipairs(list.rows) do
      local has = row.item ~= nil and can(row.item)
      draw.set(dots[i], "hidden", not has)
      if has then
        top, bottom = top or i, i
      end
    end
    column.box = top and { x = 0, y = (top - 1) * rowH, w = listdrag.TEXT_X, h = (bottom - top + 1) * rowH } or nil
    drags.place(column)
    local row = drags.dragging() and held.to - list.first or 0
    local shows = row >= 1 and row <= count
    draw.hideAll(outline, not shows)
    if shows then
      draw.placeOutline(outline, OUTLINE, (row - 1) * rowH + OUTLINE, w - 2 * OUTLINE, rowH - 2 * OUTLINE)
    end
    if drags.dragging() and drag.over ~= nil and held.to ~= held.told then
      held.told = held.to
      drag.over(held.order)
    end
  end

  return grips
end

return listdrag
