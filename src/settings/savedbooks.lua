-- Saved filters of the game's ability books: the spells, prayers and abilities the player hides, each by the util.hash
-- of its struct's name that src/game/adapter's bookEntries gives. A player may hide hundreds, and their names would
-- leave no room in an exported profile. What is hidden is saved rather than what shows, so one a game update adds
-- shows. Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local util = require("src/lib/util")

local savedbooks = {}

-- The most kept, over what all the books hold together.
local MAX = 800

-- Loads what is hidden from store, dropping malformed entries. A name counts as its hash.
function savedbooks.load(store)
  local hidden = {}
  for i, hash in ipairs(util.tableOr(store.get("hiddenAbilities"))) do
    hash = type(hash) == "string" and util.hash(hash) or math.tointeger(hash)
    if i <= MAX and hash ~= nil then
      hidden[hash] = true
    end
  end

  local s = {}

  -- What is hidden, { [hash] = true }, a new table after each change. Read only.
  function s.hiddenAbilities()
    return hidden
  end

  -- Hides or shows each of entries, bookEntries' own, saving a change. Returns false when there was none.
  function s.setAbilitiesHidden(entries, hide)
    local after, changed = util.copy(hidden), false
    for _, entry in ipairs(entries) do
      changed = changed or hide ~= (hidden[entry.hash] == true)
      after[entry.hash] = hide or nil
    end
    if not changed then
      return false
    end
    hidden = after
    local list = {}
    for hash in pairs(hidden) do
      list[#list + 1] = hash
    end
    table.sort(list)
    store.set("hiddenAbilities", list)
  end

  return s
end

return savedbooks
