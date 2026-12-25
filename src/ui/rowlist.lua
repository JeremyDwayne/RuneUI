-- A list of rows, all of one height, which reuses a fixed set of them. It can scroll by whole rows, and its entries can
-- be dragged into another order.
local draw = require("src/ui/draw")
local listdrag = require("src/ui/listdrag")
local scrollbar = require("src/ui/scrollbar")

local rowlist = {}

local BAR_SPACE = scrollbar.WIDTH + 4

-- A list on parent at box, { x, y, w, rows }, of rows rowH tall, with a src/ui/scrollbar at its right when scrolls.
-- build(row, w, i) adds the ith row's parts on row.layer, w wide, with row.bg the hit area that fills it, which one
-- that scrolls needs, and fill(row, item) shows an item on it. drag, optional, is as src/ui/listdrag takes it.
--
-- Returns { layer, first, rows, show(items), refill(), follow(), cancel(), destroy() }: first is how many items are
-- scrolled above the first row, show lists items, scrolled where the list was, refill draws them again, follow runs
-- every frame, cancel lets go of the thumb or the entry held and returns whether one was, and destroy, run before the
-- layer goes, frees what the list has outside it.
function rowlist.create(parent, box, rowH, scrolls, build, fill, drag)
  local h, rowW = box.rows * rowH, box.w - (scrolls and BAR_SPACE or 0)
  local list = { layer = draw.new(ui.Layer, parent), first = 0, rows = {} }
  -- What it lists, and how many of those it goes through, fewer while a group is dragged without what is in it.
  local items, length = {}, 0
  -- Its scrollbar and its src/ui/listdrag, each nil without one.
  local bar, grips = nil, nil
  draw.pos(list.layer, box.x, box.y)
  draw.size(list.layer, box.w, h)

  function list.refill()
    list.first = clamp(list.first, 0, math.max(0, #items - box.rows))
    if bar ~= nil then
      bar.set(list.first * rowH, #items * rowH)
    end
    local shown = grips ~= nil and grips.order(items) or items
    if grips ~= nil and list.first >= #shown then
      -- A group is dragged without what is in it, and the list was scrolled past what that leaves.
      list.first = math.max(0, #shown - box.rows)
      shown = grips.order(items)
    end
    length = #shown
    for i, row in ipairs(list.rows) do
      row.item = shown[list.first + i]
      draw.set(row.layer, "hidden", row.item == nil)
      if row.item ~= nil then
        fill(row, row.item)
      end
    end
    if grips ~= nil then
      grips.show()
    end
  end

  function list.show(shown)
    items = shown
    list.refill()
  end

  for i = 1, box.rows do
    local row = { layer = draw.new(ui.Layer, list.layer) }
    draw.pos(row.layer, 0, (i - 1) * rowH)
    draw.size(row.layer, rowW, rowH)
    build(row, rowW, i)
    list.rows[i] = row
  end

  -- What the player can hold.
  local parts = {}
  if drag ~= nil then
    grips = listdrag.create(list, rowW, rowH, drag)
    parts[#parts + 1] = grips
  end
  if scrolls then
    local barX = box.w - scrollbar.WIDTH
    bar = scrollbar.create(list.layer, barX, 0, h, function(to)
      local first = math.floor(scrollbar.snap(to, list.first * rowH, rowH) / rowH)
      -- No further than its end, or than it already is.
      list.first = math.min(first, math.max(list.first, length - box.rows))
      list.refill()
    end)
    for _, row in ipairs(list.rows) do
      bar.wheel(row.bg)
    end
    for _, hit in ipairs(grips ~= nil and grips.hits or {}) do
      bar.wheel(hit)
    end
    bar.grip(list.layer, barX, 0)
    parts[#parts + 1] = bar
  end

  function list.follow()
    for _, part in ipairs(parts) do
      part.follow()
    end
  end

  function list.cancel()
    local held = false
    for _, part in ipairs(parts) do
      held = part.cancel() or held
    end
    return held
  end

  function list.destroy()
    for _, part in ipairs(parts) do
      part.destroy()
    end
  end

  return list
end

return rowlist
