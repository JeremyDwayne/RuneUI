-- The settings of a part of the HUD on its page: its sections side by side, each always in the same place, so a kind of
-- setting is found in one spot on every page.
local form = require("src/ui/form")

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
local COLUMN_GAP, ROW_H = 12, 28

-- The sections that have rows, in sections.LIST order. bySection is what a part's sections gives, rows by section id.
function sections.with(bySection)
  local list = {}
  for _, section in ipairs(sections.LIST) do
    if #form.live(bySection[section.id] or {}) > 0 then
      list[#list + 1] = section
    end
  end
  return list
end

-- The rows of each column, a heading over those of each section.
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

-- Draws a part's rows on parent, w wide, from its top. popups and marked are as src/ui/form takes them. Returns
-- { show(bySection), close() }: show draws others, returning false when they are not of the kinds and number of those
-- built, and close is run before parent is destroyed.
function sections.create(parent, w, bySection, popups, marked)
  local columnW, forms = (w - (#COLUMNS - 1) * COLUMN_GAP) // #COLUMNS, {}
  for i, list in ipairs(columns(bySection)) do
    forms[i] = form.create(parent, (i - 1) * (columnW + COLUMN_GAP), 0, columnW, ROW_H, list, popups, marked)
  end
  local built = {}

  function built.show(others)
    local lists = columns(others)
    for i, list in ipairs(lists) do
      if not forms[i].fits(list) then
        return false
      end
    end
    for i, list in ipairs(lists) do
      forms[i].show(list)
    end
    return true
  end

  function built.close()
    for _, each in ipairs(forms) do
      each.close()
    end
  end

  return built
end

return sections
