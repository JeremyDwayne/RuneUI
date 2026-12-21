-- The game's items a player can wear or wield, as Buffs search rows, read a batch at a time so no frame reads them
-- all: a pocket item such as a grimoire, scripture or scrimshaw shows on the buff bar as itself while it is active.
-- Pure: the client is read through the reader it is given.
local itemindex = {}

-- An index over item ids 0 to last. read(objID) returns an item's name and whether it can be worn or wielded, or nil
-- for no item. Returns { step(batch), done(), rows() }: step reads the next batch ids and returns whether every id
-- is read, and rows gives one row a name, { sprite, name, source = "Items", kind = "buff", findOnly = true }, for the
-- first id that can be worn under it, the copy the buff bar shows, minus the id as its sprite.
function itemindex.create(read, last)
  local nextID = 0
  local rows = {}
  local named = {}
  local index = {}

  function index.step(batch)
    local to = math.min(last, nextID + batch - 1)
    for objID = nextID, to do
      local name, wearable = read(objID)
      if wearable and name ~= nil and not named[name] then
        named[name] = true
        rows[#rows + 1] = { sprite = -objID, name = name, source = "Items", kind = "buff", findOnly = true }
      end
    end
    nextID = to + 1
    return nextID > last
  end

  function index.done()
    return nextID > last
  end

  function index.rows()
    return rows
  end

  return index
end

return itemindex
