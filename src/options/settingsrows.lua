-- Rows of settings one under another in a view that scrolls by pixels, by the wheel and a scrollbar, for
-- src/options/settingspage. A row wholly out of view hides, and a text field reaching past the edge shows no text.
local draw = require("src/ui/draw")
local scrollbar = require("src/ui/scrollbar")

local settingsrows = {}

-- The room the scrollbar takes right of the rows, and the space under the last.
settingsrows.BAR_SPACE = scrollbar.WIDTH + 4
local END_SPACE = 32

-- A view w by h at 0, y on page. state.scroll is how far it is scrolled, and moved() runs before a scroll that moves
-- it. Returns { add, layout, scrollTo, shows, top, wheel(c), which scrolls by the wheel over c, finish, follow,
-- cancel, destroy }.
function settingsrows.create(page, y, w, h, state, moved)
  local viewport = draw.new(ui.Layer, page)
  draw.pos(viewport, 0, y)
  draw.size(viewport, w, h)
  local back = draw.hitArea(draw.rect(viewport, draw.WINDOW.panel, 0, 0, w, h))
  local content = draw.new(ui.Layer, viewport)
  -- Where the rows were left, which finish goes back to once all are built.
  local left = state.scroll or 0
  state.scroll = 0
  -- From the top: { layer, y, h, hidden, fields }, and the content's height. Each of fields is { y, h, clip(clipped)
  -- }, a text field y px down its row and h tall, whose clip blanks its text.
  local list = {}
  local contentH = 0
  local bar
  local rows = {}

  function rows.scrollTo(to)
    if to ~= state.scroll then
      moved()
    end
    local scroll = bar.set(to, contentH)
    state.scroll = scroll
    draw.pos(content, 0, -scroll)
    for _, row in ipairs(list) do
      draw.set(row.layer, "hidden", row.hidden or row.y + row.h <= scroll or row.y >= scroll + h)
      -- The client clips a text field's box to the layer but not its text.
      for _, f in ipairs(row.fields) do
        local top = row.y + f.y - scroll
        f.clip(top < 0 or top + f.h > h)
      end
    end
  end

  bar = scrollbar.create(viewport, w - settingsrows.BAR_SPACE, 0, h, rows.scrollTo)
  bar.wheel(back)
  rows.wheel, rows.follow, rows.cancel, rows.destroy = bar.wheel, bar.follow, bar.cancel, bar.destroy

  -- A row rowH tall at the content's end, for layout to place.
  function rows.add(rowH)
    local row = { layer = draw.new(ui.Layer, content), h = rowH, fields = {} }
    list[#list + 1] = row
    return row
  end

  -- Stacks the rows not hidden at their heights and keeps the scroll in range.
  function rows.layout()
    local at = 0
    for _, row in ipairs(list) do
      row.y = at
      draw.pos(row.layer, 0, at)
      draw.size(row.layer, w, row.h)
      at = at + (row.hidden and 0 or row.h)
    end
    contentH = at + END_SPACE
    draw.size(content, w, contentH)
    rows.scrollTo(state.scroll)
  end

  -- Whether a click at rowY inside row lands where the view shows it.
  function rows.shows(row, rowY)
    local at = row.y + rowY - state.scroll
    return at >= 0 and at < h
  end

  -- Where row's top shows on the page.
  function rows.top(row)
    return y + row.y - state.scroll
  end

  -- Lays the rows out once all are added, as far scrolled as they were left.
  function rows.finish()
    bar.grip(page, w - settingsrows.BAR_SPACE, y)
    rows.layout()
    rows.scrollTo(left)
  end

  return rows
end

return settingsrows
