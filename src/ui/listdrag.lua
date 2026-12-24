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

-- Grips for rows entries rowH tall from top on layer, x their left and w their width. deps, where an index is a place
-- in the list, scrolled or not:
--
-- fixed             optional, how many entries at the top of the list cannot move
-- last()            the index of the last that can, as "+ New bar" after it cannot
-- first()           how many are scrolled above the first row
-- title(index)      an entry's name, for the ghost
-- dim(row, dimmed)  dims the entry in a row while it is dragged
-- move(from, to)    moves an entry from an index to another
-- gap(from, before) optional, the index it drops in front of in place of before, where the cursor is
-- over(from, to)    optional, run as the index it would drop at changes
-- finish()          optional, run after a drop or a cancel
-- palette           optional, { accent, border, mutedText } in place of the window's
--
-- Returns { grips, show(), follow(), cancel() }.
function listdrag.create(layer, x, top, w, rowH, rows, deps)
  local W, fixed = deps.palette or draw.WINDOW, deps.fixed or 0
  local line = draw.rect(layer, W.accent, x, 0, w, 3)
  draw.set(line, "hidden", true)
  local items = {}
  -- The index the dragged entry would drop in front of, or nil.
  local target = nil
  -- The index of the entry whose grip is pressed, kept from the press, as a scroll mid drag shows another entry in its
  -- row, and that row.
  local held, heldRow = nil, nil

  -- The index an entry dropped at layer y goes in front of, from 1 to one past the last, and the row that is in.
  local function slotAt(y)
    local above = deps.first()
    local highest, lowest = math.max(0, fixed - above), math.min(rows, deps.last() - above)
    local before = above + math.floor(clamp((y - top) / rowH + 0.5, highest, lowest)) + 1
    before = deps.gap ~= nil and deps.gap(held, before) or before
    return before, math.min(rows, before - above - 1)
  end

  -- The index the entry at from has once it is dropped in front of the one at before. From above, that is one less, as
  -- those between them move up.
  local function landing(from, before)
    return before > from and before - 1 or before
  end

  -- Shows item's grip while its row holds a movable entry. A held one stays, as hiding it would end the press.
  local function showGrip(item)
    local index = deps.first() + item.row
    item.index = index > fixed and index <= deps.last() and index or nil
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
      local before, slot = slotAt(y)
      if before ~= target and deps.over ~= nil then
        deps.over(held, landing(held, before))
      end
      target = before
      draw.pos(line, x, top + slot * rowH - 2)
      draw.set(line, "hidden", false)
    end,
    drop = function()
      if target ~= nil and held ~= nil then
        deps.move(held, landing(held, target))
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

-- The same for list, a src/ui/rowlist of rows w wide and rowH tall, which its wheel still scrolls over the grips. deps
-- is as create takes it but for first.
function listdrag.onRows(list, w, rowH, deps)
  function deps.first()
    return list.first
  end
  local grips = listdrag.create(list.layer, 0, 0, w, rowH, #list.rows, deps)
  for _, grip in ipairs(list.wheel and grips.grips or {}) do
    list.wheel(grip)
  end
  list.filled = grips.show
  return grips
end

return listdrag
