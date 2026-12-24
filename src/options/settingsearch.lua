-- What src/options/finder lists to search the settings of every page: a row for each setting of each part, saying where
-- it is, which opens its page with the setting marked.
local form = require("src/ui/form")
local pages = require("src/options/pages")
local sections = require("src/options/sections")

local settingsearch = {}

-- The names of the settings behind row's gear, which find it too.
local function behind(row)
  local names = {}
  for i, each in ipairs(form.live(row.gear and row.gear() or {})) do
    names[i] = each.label
  end
  return table.concat(names, " ")
end

-- groups is src/options/pages' list. show(page, tab, part, toMark) opens the page with that id on a part of a tab,
-- toMark being the id or name of the setting to mark.
function settingsearch.finder(groups, show)
  local listed = {}

  local function addPart(page, tab, part, place)
    local all = part.sections()
    for _, section in ipairs(sections.with(all)) do
      for _, row in ipairs(form.live(all[section.id])) do
        -- What only informs, or leads to another page, is no setting.
        if (row.get ~= nil or row.gear ~= nil or row.press ~= nil) and not row.link then
          local where, toMark = place .. ", " .. section.label, row.id or row.label
          listed[#listed + 1] = {
            key = table.concat({ page.id, tab.id, part.id, section.id, toMark }, "/"),
            name = row.label,
            source = page.label,
            info = where .. " " .. behind(row),
            where = where,
            open = function()
              show(page.id, tab.id, part.id, toMark)
            end,
          }
        end
      end
    end
  end

  for _, group in ipairs(groups) do
    for _, page in ipairs(group.pages) do
      for _, tab in ipairs(page.tabs) do
        local parts = pages.parts(tab)
        for _, part in ipairs(parts) do
          if part.sections ~= nil then
            local inside = #parts > 1 and part.label or #page.tabs > 1 and tab.label
            addPart(page, tab, part, inside and page.label .. ", " .. inside or page.label)
          end
        end
      end
    end
  end

  return {
    title = "Search settings",
    empty = "Type a setting, such as keybind",
    action = "Open",
    once = true,
    rows = listed,
    about = function(row)
      return row.where
    end,
    picked = function()
      return false
    end,
    pick = function(row)
      row.open()
    end,
  }
end

return settingsearch
