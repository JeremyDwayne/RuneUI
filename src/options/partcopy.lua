-- Setting many settings of a part at once, by section: from another part of its page, or from the same part in a new
-- profile.
local context = require("src/options/context")
local pages = require("src/options/pages")
local profiles = require("src/settings/profiles")
local rows = require("src/options/rows")
local sections = require("src/options/sections")
local settings = require("src/settings/settings")
local templates = require("src/settings/templates")
local util = require("src/lib/util")

local partcopy = {}

-- The other parts of page whose settings are the same kind as part's.
function partcopy.siblings(page, part)
  local others = {}
  for _, tab in ipairs(part.group ~= nil and page.tabs or {}) do
    for _, other in ipairs(pages.parts(tab)) do
      if other.group == part.group and other.id ~= part.id then
        others[#others + 1] = other
      end
    end
  end
  return others
end

-- The sections that can be copied, those the page shows with a setting in them: of part, or of its icon with that key.
function partcopy.sections(part, icon)
  local list, bySection = {}, part.sections(icon)
  for _, section in ipairs(sections.LIST) do
    for _, row in ipairs(util.flat(bySection[section.id] or {})) do
      if rows.copied(row) and not row.idle then
        list[#list + 1] = section
        break
      end
    end
  end
  return list
end

-- Copies the sections in sectionIDs, a set. from() gives the rows of the part to copy by section, as its sections does,
-- and to() those of the part to set. shown is as rows.copy takes it.
local function copy(from, to, sectionIDs, shown)
  for _, section in ipairs(sections.LIST) do
    if sectionIDs[section.id] then
      rows.copy(from()[section.id] or {}, function()
        return to()[section.id] or {}
      end, shown)
    end
  end
end

-- Copies what the page shows of the sections of part in sectionIDs, a set, to each of targets.
function partcopy.apply(part, targets, sectionIDs)
  for _, target in ipairs(targets) do
    copy(part.sections, target.sections, sectionIDs, true)
  end
end

-- What a new profile has for part, on tab of page. shared is as src/options/context takes it. A bar or window that the
-- player added is one just added there, unless a new profile comes with it, as it does with the Defensives bar.
local function fresh(page, tab, part, shared)
  local store = profiles.memory()
  templates.write(store, templates.START)
  local saved = settings.load(store)
  -- A stack bar is listed once its weapon has been worn.
  saved.seeBar(part.id)
  local _, byID = pages.create(context.create(saved, shared, function() end))
  local on = pages.find(byID[page.id].tabs, tab.id)
  local same = pages.find(pages.parts(on), part.id)
  -- The player's own bar can have the id of one that a new profile comes with, but not its name. One of those the
  -- player renamed counts as their own.
  if same ~= nil and (part.remove == nil or same.label == part.label) then
    return same
  end
  local added = on.add.run(part.id)
  return pages.find(pages.parts(on), added)
end

-- Puts the sections in sectionIDs, a set, back as a new profile has them: those of part, or of its icon with that key.
function partcopy.reset(page, tab, part, icon, shared, sectionIDs)
  local new = fresh(page, tab, part, shared)
  copy(function()
    return new.sections(icon)
  end, function()
    return part.sections(icon)
  end, sectionIDs)
end

return partcopy
