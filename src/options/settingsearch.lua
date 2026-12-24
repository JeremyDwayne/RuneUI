-- What src/options/finder lists to search the settings of every page: a row for each setting that shows, saying where
-- it is, which opens its page with the setting marked. A setting that waits on another is found as that one, and one
-- that only icons have is listed once a page, for the first icon with it.
local form = require("src/ui/form")
local pages = require("src/options/pages")
local sections = require("src/options/sections")
local util = require("src/lib/util")

local settingsearch = {}

local NONE = {}

-- Every row of bySection, what a part's sections gives, those that wait on another too.
local function all(bySection)
  local list = {}
  for _, section in ipairs(sections.LIST) do
    list[#list + 1] = bySection[section.id]
  end
  return util.flat(list)
end

-- The names that find row: its own, its choices and those of the settings behind its gear, but no choices of one that
-- waits on another. list, optional, is what they are added to.
local function names(row, list)
  list = list or {}
  list[#list + 1] = row.label
  for _, choice in ipairs(row.kind == "pick" and not row.idle and row.choices or NONE) do
    list[#list + 1] = choice.label
  end
  for _, each in ipairs(util.flat(row.gear and row.gear() or NONE)) do
    -- Nothing brings one whose idle is true.
    if each.idle ~= true then
      names(each, list)
    end
  end
  return list
end

-- The names of the settings that show only once another is changed, by the label of that other one: Icon size is under
-- Display mode while that is Bars. rows are those of a part, and onIcon those of its first icon.
local function broughtBy(rows, onIcon)
  local now, brought = {}, {}
  for _, row in ipairs(form.live(rows)) do
    for _, name in ipairs(names(row)) do
      now[name] = true
    end
  end
  for _, row in ipairs(util.flat({ rows, onIcon })) do
    for _, name in ipairs(row.idle and names(row) or NONE) do
      if not now[name] then
        brought[row.idle] = (brought[row.idle] or "") .. " " .. name
      end
    end
  end
  return brought
end

-- groups is src/options/pages' list. show(page, tab, part, toMark, icon) opens the page with that id on a part of a
-- tab, or with icon on the settings of that icon of the part, toMark being the id or name of the setting to mark.
function settingsearch.finder(groups, show)
  local listed = {}

  -- Lists the settings of part, on tab of page, or with icon those of that icon but for the ones known has by name.
  -- known is what the page has listed so far, and place says where the settings are.
  local function add(page, tab, part, place, known, icon)
    local bySection, brought = part.sections(icon), NONE
    -- The settings of an icon wait on its bar's, not on others of the icon.
    if icon == nil then
      local first = part.icons and part.icons.list()[1]
      brought = broughtBy(all(bySection), first and all(part.sections(first)) or NONE)
    end
    for _, section in ipairs(sections.LIST) do
      local where = place .. ", " .. section.label
      for _, row in ipairs(form.live(bySection[section.id] or NONE)) do
        -- What only informs, or leads to another page, is no setting.
        local setting = (row.get ~= nil or row.gear ~= nil or row.press ~= nil) and not row.link
        if setting and not (icon ~= nil and known[row.label]) then
          local toMark = row.id or row.label
          known[row.label] = true
          listed[#listed + 1] = {
            key = table.concat({ page.id, tab.id, part.id, section.id, toMark }, "/"),
            name = row.label,
            source = page.label,
            info = where .. " " .. table.concat(names(row), " ") .. (brought[row.label] or ""),
            where = where,
            open = function()
              show(page.id, tab.id, part.id, toMark, icon)
            end,
          }
        end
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
