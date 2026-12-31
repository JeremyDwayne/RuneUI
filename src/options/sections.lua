-- The settings of a part of the HUD on its page: its sections in columns, each in the same place on every page as wide,
-- so a kind of setting is found in one spot. Those too tall for the page scroll together, by whole rows.
local form = require("src/ui/form")
local grid = require("src/options/grid")
local scrollview = require("src/ui/scrollview")

local sections = {}

-- The names of the sections, in the order the dialogs list them.
sections.LIST = {
  { id = "theme", label = "Theme" },
  { id = "layout", label = "Layout" },
  { id = "visibility", label = "Visibility" },
  { id = "style", label = "Style" },
  { id = "glows", label = "Glows" },
  { id = "text", label = "Text" },
}
local BY_ID = {}
for _, section in ipairs(sections.LIST) do
  BY_ID[section.id] = section
end
-- The sections in each column of a page of one column, of two, and so on.
local COLUMNS = {
  { { "theme", "layout", "visibility", "style", "glows", "text" } },
  { { "theme", "layout", "visibility" }, { "style", "glows", "text" } },
  { { "theme", "layout", "visibility" }, { "style", "glows" }, { "text" } },
  { { "theme", "layout" }, { "visibility" }, { "style", "glows" }, { "text" } },
}
local ROW_H = form.ROW_H
-- How far down the first heading starts, which puts the rows under it at whole rows from the top.
sections.TOP = form.HEAD_GAP

-- The rows of each of count columns, a heading over those of each section with any. bySection is what a part's sections
-- gives, rows by section id.
local function columns(bySection, count)
  local out = {}
  for i, ids in ipairs(COLUMNS[count]) do
    local list = {}
    for _, id in ipairs(ids) do
      local live = form.live(bySection[id] or {})
      if #live > 0 then
        list[#list + 1] = { kind = "heading", label = BY_ID[id].label }
        table.move(live, 1, #live, #list + 1, list)
      end
    end
    out[i] = list
  end
  return out
end

-- popups for a form on a layer that scrolls, which has scrolled() out of sight above what shows.
local function scrolledPopups(popups, scrolled)
  return {
    shows = popups.shows,
    colour = function(cell, x, y, w, h)
      popups.colour(cell, x, y - scrolled(), w, h)
    end,
    gear = function(cell, x, y, h)
      popups.gear(cell, x, y - scrolled(), h)
    end,
  }
end

-- Draws a part's rows on parent, h tall, in the columns of the page whose left is x, w wide, from sections.TOP. popups
-- is as src/ui/form takes it, and from says where they start: marked, as src/ui/form takes it, and scroll, how far down
-- they are scrolled, or nil to show the row marked. moved(scroll) runs as that changes. Returns { show(bySection),
-- cancel(), close() }: show draws others, returning false when they are not of the kinds and number of those built,
-- cancel lets go of what the mouse holds, and close is run before parent is destroyed.
function sections.create(parent, x, w, h, bySection, popups, from, moved)
  local count = grid.columns(w)
  local lists, forms, tallest = columns(bySection, count), {}, 0
  for _, list in ipairs(lists) do
    tallest = math.max(tallest, sections.TOP + form.height(list))
  end
  local allH = math.ceil(tallest / ROW_H) * ROW_H
  local view = scrollview.create(parent, x + w, h, allH, ROW_H)
  -- How far down it is scrolled.
  local at = 0

  local over = scrolledPopups(popups, function()
    return at
  end)
  local fields, holds, start = {}, {}, 0
  for i, list in ipairs(lists) do
    local left = x + (i - 1) * (grid.COLUMN_W + grid.GAP)
    local made = form.create(view.body, left, sections.TOP, grid.COLUMN_W, list, over, from.marked)
    forms[i] = made
    table.move(made.fields, 1, #made.fields, #fields + 1, fields)
    for _, slider in ipairs(made.sliders) do
      holds[#holds + 1] = slider.hold
    end
    local row = made.marked
    start = row and math.ceil((row.top + row.h - h // ROW_H * ROW_H) / ROW_H) * ROW_H or start
  end
  view.start({
    first = from.scroll or start,
    fields = fields,
    holds = holds,
    moved = function(to)
      at = to
      moved(to)
    end,
  })
  local built = { cancel = view.cancel }

  function built.show(others)
    local with = columns(others, count)
    for i, list in ipairs(with) do
      if not forms[i].fits(list) then
        return false
      end
    end
    for i, list in ipairs(with) do
      forms[i].show(list)
    end
    return true
  end

  function built.close()
    for _, each in ipairs(forms) do
      each.close()
    end
    view.destroy()
  end

  return built
end

return sections
