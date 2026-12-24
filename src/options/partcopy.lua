-- Setting many settings of a part at once, by section: from another part of its page, or from the same part in a new
-- profile.
local context = require("src/options/context")
local pages = require("src/options/pages")
local profiles = require("src/settings/profiles")
local rows = require("src/options/rows")
local sections = require("src/options/sections")
local settings = require("src/settings/settings")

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

-- Copies the sections in sectionIDs, a set. from() gives the rows of the part to copy by section, as its sections does,
-- and to() those of the part to set.
local function copy(from, to, sectionIDs)
  for _, section in ipairs(sections.LIST) do
    if sectionIDs[section.id] then
      rows.copy(from()[section.id] or {}, function()
        return to()[section.id] or {}
      end)
    end
  end
end

-- Copies the sections of part in sectionIDs, a set, to each of targets.
function partcopy.apply(part, targets, sectionIDs)
  for _, target in ipairs(targets) do
    copy(part.sections, target.sections, sectionIDs)
  end
end

-- What a new profile has for part, on tab of page. shared is as src/options/context takes it. A bar or window the
-- player added is added to it first.
local function fresh(page, tab, part, shared)
  local empty = profiles.memory()
  local _, byID = pages.create(context.create(settings.load(empty), shared, function() end))
  local new, id = pages.find(byID[page.id].tabs, tab.id), part.id
  if pages.find(pages.parts(new), id) == nil then
    id = new.add.run(id)
  end
  return pages.find(pages.parts(new), id)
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
