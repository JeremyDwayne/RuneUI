-- The players or NPCs in view that src/hud/nameplates names, each in a list by drawing order and found by uid. Pure.
local plateroster = {}

-- At most max entries, so a crowd cannot fill the component ids every plugin on the layer shares. valid(entity) is
-- whether an entity is still in the world, and leave(entry) runs as one is dropped. Returns { list, get, add, remove,
-- prune }. An entry starts as { uid, index }, index its place in list, and its holder keeps the rest on it.
function plateroster.new(max, valid, leave)
  local list, byUID = {}, {}
  local r = { list = list }

  -- The entry with uid, or nil.
  function r.get(uid)
    return uid ~= nil and byUID[uid] or nil
  end

  -- The entry with uid, a new one when there was none, or nil once the list is full.
  function r.add(uid)
    local entry = byUID[uid]
    if entry == nil and #list < max then
      entry = { uid = uid, index = #list + 1 }
      list[entry.index], byUID[uid] = entry, entry
    end
    return entry
  end

  -- Drops the entry with uid. Returns its name, or nil when there is none.
  function r.remove(uid)
    local entry = r.get(uid)
    if entry == nil then
      return nil
    end
    byUID[uid] = nil
    local last = table.remove(list)
    if last ~= entry then
      list[entry.index], last.index = last, entry.index
    end
    leave(entry)
    return entry.name
  end

  -- Drops every entry whose entity has gone, for one that left with no uid to read. Returns their names.
  function r.prune()
    local gone = {}
    for i = #list, 1, -1 do
      if not valid(list[i].entity) then
        gone[#gone + 1] = r.remove(list[i].uid)
      end
    end
    return gone
  end

  return r
end

return plateroster
