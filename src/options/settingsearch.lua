-- What src/options/finder lists to search the settings of every page: a row for each setting that shows, saying where
-- it is, which opens its page with the setting marked. A setting that waits on a choice is found as that choice, and
-- one that only icons have is listed once a page, for the first icon with it.
local form = require("src/ui/form")
local pages = require("src/options/pages")
local sections = require("src/options/sections")
local util = require("src/lib/util")

local settingsearch = {}

local NONE = {}

-- The rows that show of bySection, what a part's sections gives, each as { row, section, waiting }. waiting are the
-- rows that show once this one is changed: those right under a list, or for the part's first row, as Display mode is,
-- those under anything else.
local function shown(bySection)
  local found = {}
  for _, section in ipairs(sections.LIST) do
    local last = nil
    for _, row in ipairs(util.flat(bySection[section.id] or NONE)) do
      if not row.idle then
        last = { row = row, section = section, waiting = {} }
        found[#found + 1] = last
      elseif #found > 0 then
        local waiting = (last ~= nil and last.row.kind == "pick" and last or found[1]).waiting
        waiting[#waiting + 1] = row
      end
    end
  end
  return found
end

-- The names that find a row of shown's besides its own: those of its choices, of the settings behind its gear and of
-- the ones waiting on it.
local function words(each)
  local row, names = each.row, {}
  local choices, geared = row.kind == "pick" and row.choices or NONE, row.gear and form.live(row.gear()) or NONE
  for _, list in ipairs({ choices, geared, each.waiting }) do
    for _, named in ipairs(list) do
      names[#names + 1] = named.label
    end
  end
  return table.concat(names, " ")
end

-- groups is src/options/pages' list. show(page, tab, part, toMark, icon) opens the page with that id on a part of a
-- tab, or with icon on the settings of that icon of the part, toMark being the id or name of the setting to mark.
function settingsearch.finder(groups, show)
  local listed = {}

  -- Lists the settings of part, on tab of page, or with icon those of that icon but for the ones known has by name.
  -- known is what the page has listed so far, and place says where the settings are.
  local function add(page, tab, part, place, known, icon)
    for _, each in ipairs(shown(part.sections(icon))) do
      local row, where = each.row, place .. ", " .. each.section.label
      -- What only informs, or leads to another page, is no setting.
      local setting = (row.get ~= nil or row.gear ~= nil or row.press ~= nil) and not row.link
      if setting and not (icon ~= nil and known[row.label]) then
        local toMark = row.id or row.label
        known[row.label] = true
        listed[#listed + 1] = {
          key = table.concat({ page.id, tab.id, part.id, each.section.id, toMark }, "/"),
          name = row.label,
          source = page.label,
          info = where .. " " .. words(each),
          where = where,
          open = function()
            show(page.id, tab.id, part.id, toMark, icon)
          end,
        }
      end
    end
  end

  for _, group in ipairs(groups) do
    for _, page in ipairs(group.pages) do
      local known = {}
      for _, tab in ipairs(page.tabs) do
        local parts = pages.parts(tab)
        for _, part in ipairs(parts) do
          if part.sections ~= nil then
            local inside = #parts > 1 and part.label or #page.tabs > 1 and tab.label
            local place = inside and page.label .. ", " .. inside or page.label
            add(page, tab, part, place, known)
            for _, icon in ipairs(part.icons and part.icons.list() or NONE) do
              add(page, tab, part, place .. ", " .. part.icons.name(icon), known, icon)
            end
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
