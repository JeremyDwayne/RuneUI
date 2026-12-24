-- The groups a player sorts profiles into, and the order the list of profiles shows: those in no group, then those of
-- each group under its name. It works on index, what src/settings/profiles saves: list, its profiles as { id, name,
-- group }, where group is the name of the one a profile is in or nil, and groups, as { name, closed }. Pure.
local util = require("src/lib/util")

local profilegroups = {}

-- The group of groups called name in any case, or nil.
local function find(groups, name)
  for _, group in ipairs(groups) do
    if group.name:lower() == name:lower() then
      return group
    end
  end
end

-- Adds the profiles of index in the group called name, or in none for nil, to list.
local function take(index, name, list)
  for _, profile in ipairs(index.list) do
    if profile.group == name then
      list[#list + 1] = profile
    end
  end
end

-- The groups in saved, a stored index's, each name once. clean(name) is a name as it is kept, or nil for none.
function profilegroups.read(saved, clean)
  local groups = {}
  for _, group in ipairs(util.tableOr(saved)) do
    group = util.tableOr(group)
    local name = clean(group.name)
    if name ~= nil and find(groups, name) == nil then
      groups[#groups + 1] = { name = name, closed = group.closed == true }
    end
  end
  return groups
end

-- Puts the profiles of index in the order the list shows them.
function profilegroups.arrange(index)
  local list = {}
  take(index, nil, list)
  for _, group in ipairs(index.groups) do
    take(index, group.name, list)
  end
  index.list = list
end

-- The functions below over index, for groups and profiles as its lists have them. clean is as read takes it, and save()
-- runs after each change.
function profilegroups.create(index, clean, save)
  local g = {}

  local function keep()
    profilegroups.arrange(index)
    save()
  end

  -- name as a group can take it, or nil when it is empty or another than group, optional, has it.
  local function free(name, group)
    name = clean(name)
    local other = name and find(index.groups, name)
    return (other == nil or other == group) and name or nil
  end

  -- Every group, in the player's order. Read-only.
  function g.list()
    return index.groups
  end

  -- What the list shows from the top: every profile, and each group before those in it, or alone while it is closed.
  function g.rows()
    local rows = {}
    take(index, nil, rows)
    for _, group in ipairs(index.groups) do
      rows[#rows + 1] = group
      if not group.closed then
        take(index, group.name, rows)
      end
    end
    return rows
  end

  -- Adds a group called name under the others. Returns whether it could take the name.
  function g.add(name)
    name = free(name)
    if name == nil then
      return false
    end
    index.groups[#index.groups + 1] = { name = name, closed = false }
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

  -- Takes group away and leaves its profiles in none.
  function g.delete(group)
    for _, profile in ipairs(index.list) do
      if profile.group == group.name then
        profile.group = nil
      end
    end
    table.remove(index.groups, util.indexOf(index.groups, group))
    keep()
  end

  -- Closes group when it is open and opens it when it is closed.
  function g.fold(group)
    group.closed = not group.closed
    save()
  end

  -- Puts profile last in the group called name, or in none for nil.
  function g.put(profile, name)
    table.remove(index.list, util.indexOf(index.list, profile))
    index.list[#index.list + 1] = profile
    profile.group = name
    keep()
  end

  -- Moves the row at from, of those rows gives, to place to among them. A profile goes in the group it is then under,
  -- last when that is closed. A group takes its profiles with it, and stays whole.
  function g.move(from, to)
    local rows = g.rows()
    local moved = table.remove(rows, from)
    local above = rows[to - 1]
    if moved.id ~= nil then
      table.remove(index.list, util.indexOf(index.list, moved))
      local place = above ~= nil and (above.closed and #index.list or util.indexOf(index.list, above)) or 0
      table.insert(index.list, place + 1, moved)
      moved.group = above and (above.id == nil and above.name or above.group)
    else
      local place = 1
      for i = 1, to - 1 do
        place = place + (rows[i].id == nil and 1 or 0)
      end
      util.move(index.groups, util.indexOf(index.groups, moved), place)
    end
    keep()
  end

  return g
end

return profilegroups
