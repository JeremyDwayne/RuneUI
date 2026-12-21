-- Follows each Essence of Finality between the neck and the backpack. The client gives an amulet's item id and not the
-- special stored in it, so two of one colour are told apart by the backpack slot each was put in. Pure: src/adapter
-- reads the changes.
local amulets = {}

-- Returns { update(change) }. change is an src/adapter amuletChange, { geared, worn, slots }: whether the worn gear
-- changed, the worn amulet's item id or nil, and by changed backpack slot the item id of the amulet now in it or
-- false. nil means no change. update returns the amulet worn, or last worn under another necklace, as a table that
-- stays the same one for as long as it can be followed, or nil before one is worn. One whose place is lost, as in the
-- bank, is taken for the last one worn of its colour, or for a new one while that one is in the backpack.
function amulets.follower()
  -- The amulet put in each backpack slot, the last one worn of each item id, and the ones on the neck and last worn.
  local stash = {}
  local lastOf = {}
  local neck = nil
  local shown = nil
  local follower = {}

  local function stashed(amulet)
    for _, other in pairs(stash) do
      if other == amulet then
        return true
      end
    end
    return false
  end

  function follower.update(change)
    if change == nil then
      return shown
    end
    local from, landed = nil, nil
    for slot, item in pairs(change.slots) do
      local was = stash[slot]
      if was ~= nil and was.item == change.worn then
        from = was
      end
      stash[slot] = nil
      if change.geared and neck ~= nil and item == neck.item then
        landed = slot
      end
    end
    if not change.geared then
      return shown
    end
    if landed ~= nil then
      stash[landed], neck = neck, nil
    end
    local worn = change.worn
    if worn == nil then
      neck = nil
    elseif neck == nil or neck.item ~= worn then
      neck = from or lastOf[worn]
      if neck == nil or stashed(neck) then
        neck = { item = worn }
      end
      lastOf[worn] = neck
    end
    shown = neck or shown
    return shown
  end

  return follower
end

return amulets
