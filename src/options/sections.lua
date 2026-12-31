-- The settings of a part of the HUD on its page: its sections side by side, each always in the same place, so a kind of
-- setting is found in one spot on every page. Those too tall for the page scroll together, by whole rows.
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local scrollbar = require("src/ui/scrollbar")

local sections = {}

-- The names of the sections, in the order the dialogs list them.
sections.LIST = {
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
-- The sections in each column of the page.
local COLUMNS = { { "layout", "visibility" }, { "style", "glows" }, { "text" } }
local ROW_H = form.ROW_H
-- How far down the first heading starts, which puts the rows under it at whole rows from the top.
sections.TOP = form.HEAD_GAP
-- What the controls listen to that also take the wheel. A list does not, as an open one scrolls by it.
local WHEELED = { ONCLICK = true, ONBUTTONPRESSED = true, ONCONTENTCHANGED = true }

-- The rows of each column, a heading over those of each section with any. bySection is what a part's sections gives,
-- rows by section id.
local function columns(bySection)
  local out = {}
  for i, ids in ipairs(COLUMNS) do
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

-- Draws a part's rows on parent, h tall, in the columns of the page whose left is x, from sections.TOP. popups is as
-- src/ui/form takes it, and from says where they start: marked, as src/ui/form takes it, and scroll, how far down they
-- are scrolled, or nil to show the row marked. moved(scroll) runs as that changes. Returns { show(bySection), cancel(),
-- close() }: show draws others, returning false when they are not of the kinds and number of those built, cancel lets
-- go of what the mouse holds, and close is run before parent is destroyed.
function sections.create(parent, x, h, bySection, popups, from, moved)
  local lists, forms, tallest = columns(bySection), {}, 0
  for _, list in ipairs(lists) do
    tallest = math.max(tallest, sections.TOP + form.height(list))
  end
  -- How tall what shows is and all of it, in whole rows.
  local shownH, allH = h // ROW_H * ROW_H, math.ceil(tallest / ROW_H) * ROW_H
  local at, right, bar = 0, x + grid.W, nil
  local w = right + grid.RIGHT
  local view = draw.new(ui.Layer, parent)
  draw.size(view, w, shownH)
  -- Under the rows, for the wheel over what is between their controls.
  local back = draw.hitArea(draw.rect(view, draw.WINDOW.row, 0, 0, right, shownH))
  draw.set(back, "alpha", 0)
  local body = draw.new(ui.Layer, view)
  draw.size(body, w, math.max(shownH, allH))

  local over = scrolledPopups(popups, function()
    return at
  end)
  for i, list in ipairs(lists) do
    local left = x + (i - 1) * (grid.COLUMN_W + grid.GAP)
    forms[i] = form.create(body, left, sections.TOP, grid.COLUMN_W, list, over, from.marked)
  end
  local built = {}

  -- Lets go of the sliders, whose grab areas do not scroll with them.
  local function letGo()
    for _, each in ipairs(forms) do
      for _, slider in ipairs(each.sliders) do
        slider.hold.cancel()
      end
    end
  end

  local function scrollTo(to)
    at = bar.set(to, allH)
    draw.pos(body, 0, -at)
    letGo()
    for _, each in ipairs(forms) do
      each.showFields(at, at + shownH)
    end
    moved(at)
  end

  if allH > shownH then
    bar = scrollbar.create(view, right + grid.BAR_GAP, 0, shownH, scrollTo, ROW_H)
    bar.wheel(back)
    for _, c in ipairs(draw.listening(body, WHEELED)) do
      bar.wheel(c)
    end
    local start = 0
    for _, each in ipairs(forms) do
      for _, slider in ipairs(each.sliders) do
        bar.wheel(slider.hold.area)
      end
      local row = each.marked
      start = row and math.ceil((row.top + row.h - shownH) / ROW_H) * ROW_H or start
    end
    bar.grip(view, right + grid.BAR_GAP, 0)
    scrollTo(from.scroll or start)
  else
    moved(0)
  end

  function built.show(others)
    local with = columns(others)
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

  function built.cancel()
    letGo()
    if bar ~= nil then
      bar.cancel()
    end
  end

  function built.close()
    for _, each in ipairs(forms) do
      each.close()
    end
    if bar ~= nil then
      bar.destroy()
    end
  end

  return built
end

return sections
