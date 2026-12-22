-- The items src/adapter names, read a batch at a time so no frame reads them all: those a player can wear or wield as
-- Buffs search rows, since a pocket item such as a grimoire, scripture or scrimshaw shows on the buff bar as itself
-- while it is active, and all of them for the icon search. Pure: the client is read through the reader it is given.
local itemindex = {}

-- An index over item ids 0 to last. read(objID) returns an item's name and whether it can be worn or wielded, or nil
-- for no item. Returns { step(batch), done(), rows(), find(query, most) }: step reads the next batch ids and returns
-- whether every id is read, rows gives one row a name, { sprite, name, source = "Items", kind = "buff", findOnly =
-- true }, for the first id that can be worn under it, the copy the buff bar shows, minus the id as its sprite, and find
-- lists up to most items whose name holds query, in lower case, as { id, name }, each name once by its first id, those
-- whose name starts with it first.
function itemindex.create(read, last)
  local nextID = 0
  local rows = {}
  local named = {}
  -- Every item's name, once, and its id, in the order read.
  local names, ids, known = {}, {}, {}
  local index = {}

  function index.step(batch)
    local to = math.min(last, nextID + batch - 1)
    for objID = nextID, to do
      local name, wearable = read(objID)
      if name ~= nil and not known[name] then
        known[name] = true
        names[#names + 1], ids[#ids + 1] = name, objID
      end
      if wearable and name ~= nil and not named[name] then
        named[name] = true
        rows[#rows + 1] = { sprite = -objID, name = name, source = "Items", kind = "buff", findOnly = true }
      end
    end
    nextID = to + 1
    if nextID > last then
      -- Only needed while reading, and as large as the lists themselves.
      named, known = nil, nil
    end
    return nextID > last
  end

  function index.done()
    return nextID > last
  end

  function index.rows()
    return rows
  end

  function index.find(query, most)
    local first, rest = {}, {}
    for i, name in ipairs(names) do
      local at = name:lower():find(query, 1, true)
      if at ~= nil then
        local list = at == 1 and first or rest
        list[#list + 1] = { id = ids[i], name = name }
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
