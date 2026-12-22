-- Follows each Essence of Finality between the neck and the backpack. The client gives an amulet's item id and not the
-- special stored in it, so two of one colour are told apart by where each went. Pure: src/adapter reads the changes.
local amulets = {}

-- Takes the first amulet with item id out of list, or gives nil.
local function take(list, id)
  for i, amulet in ipairs(list) do
    if amulet.item == id then
      return table.remove(list, i)
    end
  end
end

-- Returns { update(change) }. change is an src/adapter amuletChange, or nil for none: { worn, pack, alike }, the worn
-- amulet's item id or nil, a list of the item id of the amulet in each backpack slot or false, and whether an amulet
-- may have swapped with one of its colour, which changes no item. update returns the amulet worn, or last worn under
-- another necklace, as a table { item } that stays the same one for as long as it can be followed, or nil before one is
-- worn. One that comes from elsewhere, as from the bank, is taken for the last one of its colour that went there, if
-- any did.
function amulets.follower()
  -- The amulet in each backpack slot, those that went elsewhere, the latest first, the one on the neck and the one last
  -- on it.
  local stash, away = {}, {}
  local neck, shown = nil, nil
  local follower = {}

  -- Swaps the neck's amulet with the one of its colour in the backpack. With several there nothing tells which one it
  -- was, so none of that colour is known any more.
  local function swapAlike(pack)
    local slots = {}
    for slot in ipairs(pack) do
      if stash[slot] ~= nil and stash[slot].item == neck.item then
        slots[#slots + 1] = slot
      end
    end
    if #slots == 1 then
      stash[slots[1]], neck = neck, stash[slots[1]]
    elseif #slots > 1 then
      neck = { item = neck.item }
      for _, slot in ipairs(slots) do
        stash[slot] = { item = neck.item }
      end
    end
  end

  function follower.update(change)
    if change == nil then
      return shown
    end
    local worn, pack = change.worn, change.pack
    -- The amulets that left their place, the neck's first.
    local gone = {}
    if neck ~= nil and neck.item ~= worn then
      gone[1], neck = neck, nil
    end
    for slot, id in ipairs(pack) do
      if stash[slot] ~= nil and stash[slot].item ~= id then
        gone[#gone + 1], stash[slot] = stash[slot], nil
      end
    end
    if neck ~= nil and change.alike then
      swapAlike(pack)
    end
    local function arriving(id)
      return take(gone, id) or take(away, id) or { item = id }
    end
    if worn ~= nil and neck == nil then
      neck = arriving(worn)
    end
    for slot, id in ipairs(pack) do
      if id and stash[slot] == nil then
        stash[slot] = arriving(id)
      end
    end
    for i = #gone, 1, -1 do
      table.insert(away, 1, gone[i])
    end
    shown = neck or shown
    return shown
  end

  return follower
end

return amulets
