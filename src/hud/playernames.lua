-- Which players in view show their name over their head, and in which colour, for src/hud/nameplates. A tile shows one
-- name, of a player within RANGE or one of the player's group at any distance. The player, those on the game's ignore
-- list and those hidden this session show none. Entries are src/hud/plateroster's, with entity and key, the party.key
-- of their name.
local playernames = {}

local party = require("src/track/party")

-- The relations a name can show, first match first, and each one's colour when the game's own does not read.
local KINDS = { "friend", "clan", "friendsChat", "guest" }
playernames.COLOURS = { friend = 0xffe14d, clan = 0xff8a1f, friendsChat = 0x5cc8ff, guest = 0xff9ec7 }
-- Tiles from the player within which players outside their group are named.
playernames.RANGE = 30

-- place(entity) is src/game/adapter's, and inGroup(key) a src/track/party tracker's.
function playernames.create(place, inGroup)
  -- The names last read for each relation, and the relation of each of them, by party.key.
  local related, kinds = {}, {}
  local colours = playernames.COLOURS
  -- The names on the game's ignore list, and those hidden, by party.key.
  local ignored, hidden = {}, {}
  local selfKey = nil
  -- The entry whose name each tile shows, by its x and z in one number, filled again by each mark.
  local tiles = {}

  local p = {}

  -- Takes the player's own name.
  function p.setSelf(name)
    selfKey = name and party.key(name)
  end

  -- Takes the names on the game's ignore list.
  function p.setIgnored(names)
    ignored = {}
    for _, name in ipairs(names) do
      ignored[party.key(name)] = true
    end
  end

  -- Hides a player's name or shows it again. Only memory holds it, as RuneUI saves no player's name.
  function p.toggle(name)
    local key = party.key(name)
    hidden[key] = not hidden[key] or nil
  end

  -- Takes src/game/adapter's relationNames and chatColours. A relation missing from names keeps those it had, as the
  -- colours do when they are nil. Returns whether anything reads differently.
  function p.setRelations(names, chatColours)
    local changed = chatColours ~= nil
    for kind, list in pairs(names) do
      changed = changed or table.concat(list, "\n") ~= table.concat(related[kind] or {}, "\n")
      related[kind] = list
    end
    if not changed then
      return false
    end
    colours = chatColours or colours
    kinds = {}
    for i = #KINDS, 1, -1 do
      for _, name in ipairs(related[KINDS[i]] or {}) do
        kinds[party.key(name)] = KINDS[i]
      end
    end
    return true
  end

  -- Forgets the names taken from the game's lists.
  function p.forgetLists()
    related, kinds, ignored = {}, {}, {}
  end

  -- Whether entry's name is one to show or hide, and whether it is hidden.
  function p.state(entry)
    return entry.key ~= selfKey and not ignored[entry.key], hidden[entry.key] == true
  end

  -- The colour of entry's name, or nil for the look's.
  function p.colour(entry)
    local kind = kinds[entry.key]
    return kind and (colours[kind] or playernames.COLOURS[kind])
  end

  -- Whether entry's name shows, by the last mark and what was hidden since.
  function p.shows(entry)
    local named, isHidden = p.state(entry)
    return entry.marked == true and named and not isHidden
  end

  -- How entry ranks for the name of the tile it shares: the player's group, then those with a relation.
  local function rank(entry)
    return inGroup(entry.key) and 2 or kinds[entry.key] and 1 or 0
  end

  -- Sets marked on each entry of list by whether its name shows with the player at selfX, selfZ: that of the first by
  -- rank on each tile does. Runs each server tick.
  function p.mark(list, selfX, selfZ)
    for tile in pairs(tiles) do
      tiles[tile] = nil
    end
    for _, entry in ipairs(list) do
      entry.marked = false
      local named, isHidden = p.state(entry)
      local x, z
      if named and not isHidden then
        x, z = place(entry.entity)
      end
      if
        x ~= nil
        and (math.max(math.abs(x - selfX), math.abs(z - selfZ)) <= playernames.RANGE or inGroup(entry.key))
      then
        local tile = x << 16 | z
        local other = tiles[tile]
        if other == nil or rank(entry) > rank(other) then
          if other ~= nil then
            other.marked = false
          end
          tiles[tile], entry.marked = entry, true
        end
      end
    end
  end

  return p
end

return playernames
