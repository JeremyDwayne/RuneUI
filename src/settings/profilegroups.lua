-- The groups a player sorts profiles into. It works on index.list, what src/settings/profiles saves in the order the
-- player sees it: profiles, { id, name, group }, and groups, { name, closed }, each straight above the profiles in it,
-- which have its name as their group. A profile in no group can be anywhere between those. Pure.
local util = require("src/lib/util")

local profilegroups = {}

-- How much of a group's row, at its top and at the bottom of a closed one's, a profile lands beside the group from.
local BESIDE = 0.25

-- The name of the group that entry is, or is in, or nil.
local function groupOf(entry)
  return entry.id == nil and entry.name or entry.group
end

-- The group of list called name in any case, or nil.
local function find(list, name)
  for _, entry in ipairs(list) do
    if entry.id == nil and entry.name:lower() == name:lower() then
      return entry
    end
  end
end

-- Adds a group called name to the end of list, unless it has one. Returns the one it has then.
function profilegroups.add(list, name, closed)
  local group = find(list, name)
  if group == nil then
    group = { name = name, closed = closed == true }
    list[#list + 1] = group
  end
  return group
end

-- Adds profile to list, last in the group called name, or under the last profile in no group for nil.
function profilegroups.put(list, profile, name)
  local at = 0
  for i, entry in ipairs(list) do
    at = groupOf(entry) == name and i or at
  end
  profile.group = name
  table.insert(list, at + 1, profile)
end

-- The functions below over index, for groups and profiles as its list has them. clean(name) is a name as it is kept, or
-- nil for none, and save() runs after each change.
function profilegroups.create(index, clean, save)
  local g = {}

  -- name as a group can take it, or nil when it is empty or another than group, optional, has it.
  local function free(name, group)
    name = clean(name)
    local other = name and find(index.list, name)
    return (other == nil or other == group) and name or nil
  end

  -- The list with entry, and what is in it when it is a group, in front of before, or last for nil.
  local function moved(entry, before)
    local rest, own, place = {}, {}, nil
    for _, other in ipairs(index.list) do
      if other == before then
        place = #rest
      end
      local goes = other == entry or entry.id == nil and other.group == entry.name
      table.insert(goes and own or rest, other)
    end
    place = place or #rest
    table.move(rest, place + 1, #rest, place + #own + 1)
    return table.move(own, 1, #own, place + 1, rest)
  end

  -- Every group, in the player's order.
  function g.list()
    local groups = {}
    for _, entry in ipairs(index.list) do
      groups[#groups + 1] = entry.id == nil and entry or nil
    end
    return groups
  end

  -- What the list shows from the top: all but the profiles in a closed group. With entry, the one being dragged, it is
  -- in front of before, or last for nil, and shows without the profiles in it when it is a group.
  function g.rows(entry, before)
    local rows, hidden = {}, false
    for _, other in ipairs(entry ~= nil and moved(entry, before) or index.list) do
      if other.id == nil then
        hidden = (other.closed or other == entry) and other.name
      end
      if other.id == nil or other == entry or other.group ~= hidden then
        rows[#rows + 1] = other
      end
    end
    return rows
  end

  -- Where entry goes when it is let go at rows down the list, as move takes it: the entry it is then in front of, or
  -- nil for the end of the list, and the name of the group a profile is then in, or nil. A profile goes into a group on
  -- the group's row and before or after one in it. A group takes the place of what the cursor is on, another group
  -- whole.
  function g.landing(entry, at)
    local rows = g.rows(entry, entry)
    local i = math.floor(at) + 1
    local over, part = rows[i], at - i + 1
    if over == nil then
      return nil, nil
    elseif entry.id ~= nil and over.id ~= nil then
      return rows[part < 0.5 and i or i + 1], over.group
    elseif entry.id ~= nil then
      if part < BESIDE then
        return over, nil
      end
      return rows[i + 1], not (over.closed and part > 1 - BESIDE) and over.name or nil
    end
    local below, name = util.indexOf(rows, entry) < i, groupOf(over)
    local step = below and 1 or -1
    while name ~= nil and rows[i + step] ~= nil and groupOf(rows[i + step]) == name do
      i = i + step
    end
    return rows[below and i + 1 or i], nil
  end

  -- Puts entry in front of before, or last for nil: a profile in the group called name, or in none for nil, and a group
  -- with the profiles in it.
  function g.move(entry, before, name)
    index.list = moved(entry, before)
    entry.group = name
    save()
  end

  -- Adds a group called name under the rest. Returns whether it could take the name.
  function g.add(name)
    name = free(name)
    if name == nil then
      return false
    end
    profilegroups.add(index.list, name)
    save()
    return true
  end

  -- Renames group. Returns whether it could take the name.
  function g.rename(group, name)
    name = free(name, group)
    if name == nil then
      return false
    end
    for _, profile in ipairs(index.list) do
      if profile.group == group.name then
        profile.group = name
      end
    end
    group.name = name
    save()
    return true
  end

  -- Takes group away and leaves its profiles where they are, in none.
  function g.delete(group)
    for _, profile in ipairs(index.list) do
      if profile.group == group.name then
        profile.group = nil
      end
    end
    table.remove(index.list, util.indexOf(index.list, group))
    save()
  end

  -- Closes group when it is open and opens it when it is closed.
  function g.fold(group)
    group.closed = not group.closed
    save()
  end

  -- Puts profile last in the group called name, or with the others in none for nil.
  function g.put(profile, name)
    table.remove(index.list, util.indexOf(index.list, profile))
    profilegroups.put(index.list, profile, name)
    save()
  end

  return g
end

return profilegroups
