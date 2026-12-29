-- Saved filters of the game's ability books: the spells, prayers and abilities the player hides, by the struct names
-- src/game/adapter's bookEntries gives. What is hidden is saved rather than what shows, so one a game update adds
-- shows. Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local util = require("src/lib/util")

local savedbooks = {}

-- The most names kept, over what all the books hold together, and the longest one read.
local MAX = 800
local NAME_MAX = 80

-- Loads the hidden names from store, dropping malformed ones.
function savedbooks.load(store)
  local hidden = {}
  for i, name in ipairs(util.tableOr(store.get("hiddenAbilities"))) do
    if i <= MAX and type(name) == "string" and #name <= NAME_MAX and name:find("^[%u%d_]+$") then
      hidden[name] = true
    end
  end

  local s = {}

  -- What is hidden, { [struct] = true }, a new table after each change. Read only.
  function s.hiddenAbilities()
    return hidden
  end

  -- Hides or shows each of entries, bookEntries' own, saving a change.
  function s.setAbilitiesHidden(entries, hide)
    local after, changed = util.copy(hidden), false
    for _, entry in ipairs(entries) do
      changed = changed or hide ~= (hidden[entry.struct] == true)
      after[entry.struct] = hide or nil
    end
    if not changed then
      return
    end
    hidden = after
    local names = {}
    for name in pairs(hidden) do
      names[#names + 1] = name
    end
    table.sort(names)
    store.set("hiddenAbilities", names)
  end

  return s
end

return savedbooks
