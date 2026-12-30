-- Finds the items src/game/adapter names, by name, read a batch at a time so no frame reads them all: every one for its
-- picture, and those a player can wear or wield, since a pocket item such as a grimoire, scripture or scrimshaw shows
-- on the buff bar as itself while it is active. Pure: the client is read through the reader it is given.
local search = require("src/options/search")

local itemindex = {}

-- An index over item ids 0 to last. read(objID) returns an item's name and whether it can be worn or wielded, or nil
-- for no item.
function itemindex.create(read, last)
  local nextID = 0
  -- Every item's name, once, in the order read, with its first id and the first that can be worn, or false for none.
  local names, ids, worn = {}, {}, {}
  -- Where each name is in those, or nil once every id has been read.
  local places = {}
  local index = {}

  -- Reads the next batch ids.
  function index.step(batch)
    local to = math.min(last, nextID + batch - 1)
    for objID = nextID, to do
      local name, wearable = read(objID)
      if name ~= nil then
        local at = places[name]
        if at == nil then
          at = #names + 1
          places[name], names[at], ids[at], worn[at] = at, name, objID, false
        end
        worn[at] = worn[at] or wearable and objID or false
      end
    end
    nextID = to + 1
    if index.done() then
      places = nil
    end
  end

  function index.done()
    return nextID > last
  end

  -- src/options/search rows for up to most items that query, in lower case, finds, each name once by its first id,
  -- those whose name starts with it first. With wearable, only those that can be worn, each by the first id that can,
  -- the copy the buff bar shows.
  function index.find(query, most, wearable)
    local says, from = search.matcher(query), wearable and worn or ids
    local first, rest = {}, {}
    for i, name in ipairs(names) do
      local lower = from[i] and name:lower()
      if lower and says(lower) then
        local list = lower:sub(1, #query) == query and first or rest
        list[#list + 1] = { sprite = -from[i], name = name, source = "Items" }
        if #first >= most then
          break
        end
      end
    end
    return table.move(rest, 1, math.min(#rest, most - #first), #first + 1, first)
  end

  return index
end

return itemindex
