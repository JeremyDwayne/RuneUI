-- A scrolling list of rows, all of one height, that reuses a fixed set of them: a clipping viewport with a background
-- that takes the wheel and a src/ui/scrollbar on its right.
local draw = require("src/ui/draw")
local scrollbar = require("src/ui/scrollbar")

local rowlist = {}

-- The width the scrollbar takes from a row.
rowlist.BAR_SPACE = scrollbar.WIDTH + 4

-- A list at vx, vy on parent, vw by vh, over bg, with rows rowH tall. build(row) adds a row's parts on row.layer,
-- with row.bg the hit area that takes the wheel, and fill(row, item) shows an item on it. Returns { rows, items,
-- scroll, bar, barX, barY, show(items), refill(), shows(row, y) }: show lists items from the top, refill draws the
-- items again where they are scrolled to, shows says whether a click at y inside row lands where the viewport shows
-- it, and barX and barY are the scrollbar's place on parent, for its grip.
function rowlist.create(parent, vx, vy, vw, vh, rowH, bg, build, fill)
  local col = { rows = {}, items = {}, scroll = 0 }
  local viewport = draw.new(ui.Layer, parent)
  draw.pos(viewport, vx, vy)
  draw.size(viewport, vw, vh)
  local back = draw.hitArea(draw.rect(viewport, bg, 0, 0, vw, vh))
  local bar

  local function scrollTo(to)
    col.scroll = bar.set(to, #col.items * rowH)
    local first = col.scroll // rowH
    for i, row in ipairs(col.rows) do
      local item = col.items[first + i]
      row.y = (i - 1) * rowH - col.scroll % rowH
      draw.pos(row.layer, 0, row.y)
      draw.set(row.layer, "hidden", item == nil)
      row.item = item
      if item ~= nil then
        fill(row, item)
      end
    end
  end

  local barX = vw - scrollbar.WIDTH - 2
  bar = scrollbar.create(viewport, barX, 0, vh, scrollTo)
  bar.wheel(back)
  for i = 1, vh // rowH + 2 do
    local row = { layer = draw.new(ui.Layer, viewport) }
    draw.size(row.layer, vw - rowlist.BAR_SPACE, rowH)
    build(row)
    bar.wheel(row.bg)
    col.rows[i] = row
  end
  col.bar = bar
  col.barX = vx + barX
  col.barY = vy

  function col.show(items)
    col.items = items
    scrollTo(0)
  end

  function col.refill()
    scrollTo(col.scroll)
  end

  function col.shows(row, cy)
    local at = row.y + cy
    return at >= 0 and at < vh
  end

  return col
end

return rowlist
