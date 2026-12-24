-- A list of rows, all of one height, which reuses a fixed set of them and scrolls by whole rows.
local draw = require("src/ui/draw")
local scrollbar = require("src/ui/scrollbar")

local rowlist = {}

local BAR_SPACE = scrollbar.WIDTH + 4

local function nothing()
  return false
end

-- A list on parent at box, { x, y, w, rows }, of rows rowH tall, with a src/ui/scrollbar at its right when scrolls.
-- build(row, w) adds a row's parts on row.layer, w wide, with row.bg the hit area that fills it, and fill(row, item)
-- shows an item on it. Returns { layer, first, rows, show(items), refill(), follow(), cancel(), destroy() }: first is
-- how many items are scrolled above the first row, show lists items, scrolled where the list was, refill draws them
-- again, and destroy, run before the layer goes, frees what the scrollbar holds outside it. The owner can set filled(),
-- which runs each time the rows were drawn, as after a scroll.
function rowlist.create(parent, box, rowH, scrolls, build, fill)
  local h, rowW = box.rows * rowH, box.w - (scrolls and BAR_SPACE or 0)
  local list = { layer = draw.new(ui.Layer, parent), first = 0, rows = {} }
  local items, bar = {}, nil
  draw.pos(list.layer, box.x, box.y)
  draw.size(list.layer, box.w, h)

  function list.refill()
    list.first = clamp(list.first, 0, math.max(0, #items - box.rows))
    if bar ~= nil then
      bar.set(list.first * rowH, #items * rowH)
    end
    for i, row in ipairs(list.rows) do
      row.item = items[list.first + i]
      draw.set(row.layer, "hidden", row.item == nil)
      if row.item ~= nil then
        fill(row, row.item)
      end
    end
    if list.filled ~= nil then
      list.filled()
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
    build(row, rowW)
    list.rows[i] = row
  end
  if not scrolls then
    list.follow, list.cancel, list.destroy = nothing, nothing, nothing
    return list
  end
  local barX = box.w - scrollbar.WIDTH
  bar = scrollbar.create(list.layer, barX, 0, h, function(to)
    list.first = math.floor(scrollbar.snap(to, list.first * rowH, rowH) / rowH)
    list.refill()
  end)
  for _, row in ipairs(list.rows) do
    bar.wheel(row.bg)
  end
  bar.grip(list.layer, barX, 0)
  -- Takes the wheel over c too, which draws over the rows.
  list.wheel = bar.wheel
  list.follow, list.cancel, list.destroy = bar.follow, bar.cancel, bar.destroy
  return list
end

return rowlist
