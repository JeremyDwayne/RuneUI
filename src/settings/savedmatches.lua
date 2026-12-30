-- What the width of each part of the HUD follows: "anchor" for what the part is anchored to, another part's element
-- name, or false for nothing, by which it has its own size. src/elements/widthfit draws them by it. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local edits = require("src/settings/edits")
local savedlayout = require("src/settings/savedlayout")
local util = require("src/lib/util")

local savedmatches = {}

local GROUP = bardefs.GROUP
-- The buff rows that hold debuffs.
local DEBUFF_ROWS = { playerDebuffs = true, targetDebuffs = true }

-- What is saved for each part, by name, without malformed entries.
local function read(saved)
  local matches, isElement = {}, savedlayout.isElement
  for name, match in pairs(util.tableOr(saved)) do
    if isElement(name) and match ~= name and (match == false or match == "anchor" or isElement(match)) then
      matches[name] = match
    end
  end
  return matches
end

-- Loads what is saved in store. all is what src/settings/settings returns, for the parts' other settings.
function savedmatches.load(store, all)
  local matches = read(store.get("matches"))
  local edit = edits.new(function()
    store.set("matches", matches)
  end)
  local s = { matchVersion = edit.version }

  -- The elements whose matches name's is: the stack bars group's bars, or name alone.
  local function membersOf(name)
    return name == GROUP and all.groupedStacks() or { name }
  end

  -- What name's width follows. Until one is picked, a resource bar and debuffs shown as timer bars follow what they
  -- are anchored to, and the rest nothing. The stack bars group has what its bars share, or nil where they differ.
  function s.matchOf(name)
    if name == GROUP then
      local names = membersOf(name)
      local shared = names[1] ~= nil and s.matchOf(names[1])
      for _, each in ipairs(names) do
        if s.matchOf(each) ~= shared then
          return nil
        end
      end
      return shared
    elseif matches[name] ~= nil then
      return matches[name]
    end
    local follows = bardefs.BY_NAME[name] or DEBUFF_ROWS[name] and all.buffTimers(name).show == "bars"
    return follows and "anchor" or false
  end

  -- Whether name can follow target's width: another element's that does not come from name's.
  function s.canMatch(name, target)
    local seen = {}
    local function comesFrom(from)
      if from == name or all.placedAs(from) == name then
        return true
      elseif seen[from] then
        return false
      end
      seen[from] = true
      for _, each in ipairs(membersOf(from)) do
        local match = s.matchOf(each)
        if match == "anchor" then
          local anchor = all.anchors()[all.placedAs(each)]
          -- As src/elements/widthfit has it for what hangs from the group.
          anchor = anchor and anchor.target == GROUP and not anchor.follow and all.homes()[GROUP] or anchor
          match = anchor and anchor.target
        end
        if each == name or match and comesFrom(match) then
          return true
        end
      end
      return false
    end
    return not comesFrom(target)
  end

  -- Has name's width follow match, unless that is an element canMatch refuses. The stack bars group's is given to
  -- every bar in it.
  function s.setMatch(name, match)
    if match and match ~= "anchor" and not s.canMatch(name, match) then
      return
    end
    for _, each in ipairs(membersOf(name)) do
      matches[each] = match
    end
    edit.changed()
  end

  -- Has name's width follow what from's does, saving nothing where it already does.
  function s.copyMatch(from, name)
    if s.matchOf(from) ~= s.matchOf(name) then
      s.setMatch(name, s.matchOf(from))
    end
  end

  -- Forgets name, a deleted bar, and has what was as wide as it go back to its own size.
  function s.forgetMatch(name)
    matches[name] = nil
    for each, match in pairs(matches) do
      matches[each] = match ~= name and match
    end
    edit.changed()
  end

  -- Forgets every width picked.
  function s.resetMatches()
    matches = {}
    edit.changed()
  end

  return s
end

return savedmatches
