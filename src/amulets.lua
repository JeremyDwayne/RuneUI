-- Follows each Essence of Finality between the neck and the backpack. The client gives an amulet's item id and not the
-- special stored in it, so two of one colour are told apart by where each went. Pure: src/adapter reads the changes.
local amulets = {}

-- The one of slots, a set, that holds an amulet with item id in pack, nil when none does or false when several do.
local function holding(slots, pack, id)
  local found = nil
  for slot in pairs(slots) do
    if pack[slot] == id then
      if found ~= nil then
        return false
      end
      found = slot
    end
  end
  return found
end

-- Takes the first amulet with item id out of list, or gives nil.
local function take(list, id)
  for i, amulet in ipairs(list) do
    if amulet.item == id then
      return table.remove(list, i)
    end
  end
end

-- Returns { update(change) }. change is an src/adapter amuletChange, or nil for none: { worn, neck, pack, named, maybe
-- }, the worn amulet's item id or nil, whether the neck was named as changed, a list of the item id of the amulet in
-- each backpack slot or false, and as sets the slots named as changed and those that might be. update returns the
-- amulet worn, or last worn under another necklace, as a table that stays the same one for as long as it can be
-- followed, or nil before one is worn. One that comes from elsewhere, as from the bank, is taken for the last one of
-- its colour that went there, if any did.
function amulets.follower()
  -- The amulet in each backpack slot, those that went elsewhere, the latest first, the one on the neck and the one last
  -- on it.
  local stash, away = {}, {}
  local neck, shown = nil, nil
  -- What the last update named of a swap between two amulets of one colour, as { neck, slot }.
  local half = {}
  local follower = {}

  -- Follows the neck's amulet swapping with one of its colour. No item changes, so it takes the neck and one slot with
  -- that colour being named, in one update or in two running.
  local function swapAlike(change)
    local slot = holding(change.named, change.pack, neck.item)
    if slot == nil then
      slot = holding(change.maybe, change.pack, neck.item)
    end
    slot = slot or half.slot
    if not (slot and (change.neck or half.neck)) then
      half = { neck = change.neck, slot = slot }
      return
    end
    half = {}
    if stash[slot] ~= nil and stash[slot].item == neck.item then
      stash[slot], neck = neck, stash[slot]
    end
  end

  function follower.update(change)
    if change == nil then
      half = {}
      return shown
    end
    local worn, pack = change.worn, change.pack
    -- The amulets that left their place, the neck's first.
    local gone = {}
    if neck ~= nil and neck.item == worn then
      swapAlike(change)
    else
      half = {}
      gone[1], neck = neck, nil
    end
    for slot, id in ipairs(pack) do
      if stash[slot] ~= nil and stash[slot].item ~= id then
        gone[#gone + 1], stash[slot] = stash[slot], nil
      end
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
