-- The custom buff groups on the HUD: one src/elements/aurarow element for each saved group that holds a buff or
-- debuff, made as it gets its first and destroyed as it loses its last or is deleted, showing which of them run, as
-- icons or bars. The elements sit in the HUD's element table under the groups' names, so view.arrange and edit mode
-- place them like any other.
local savedbuffgroups = require("src/settings/savedbuffgroups")
local view = require("src/elements/view")

local buffgroups = {}

-- deps: { elements = the HUD's elements by name, saved = src/settings/settings, create(name, record) returning a new
-- src/elements/aurarow in the current look for the src/settings/savedauras group record }. Returns { update, hovered,
-- step }.
function buffgroups.create(deps)
  local elements, saved = deps.elements, deps.saved
  -- The groups shown, by name, the saved groups' version they were matched to, and each one's models and the entries
  -- they came from, reused.
  local names = {}
  local matched = nil
  local models = {}
  local sources = {}
  -- The borders of each one's debuffs, by kind.
  local edges = {}

  -- Makes the elements match the saved groups that hold buffs. Returns whether one came, went or changed its bounds.
  local function match()
    if matched == saved.buffGroupsVersion() then
      return false
    end
    matched = saved.buffGroupsVersion()
    local wanted = {}
    for _, name in ipairs(saved.buffGroupNames()) do
      if #saved.buffGroup(name).sprites > 0 then
        wanted[#wanted + 1] = name
      end
    end
    local moved = view.match(elements, names, wanted, function(name)
      models[name], sources[name], edges[name] = {}, {}, {}
      return deps.create(name, saved.buffGroup(name))
    end)
    names = wanted
    for _, name in ipairs(names) do
      moved = elements[name].configure(saved.buffGroup(name)) or moved
    end
    return moved
  end

  local groups = {}

  -- The model of entry, a src/settings/savedauras group entry, from the find functions groups.update takes, or nil.
  -- shown is the group's src/settings/timerbars SHOWN id.
  local function modelOf(find, entry, shown)
    if not find.shows(entry) then
      return nil
    end
    local kind, sprite = savedbuffgroups.debuffOf(entry)
    if kind ~= nil then
      return find[kind](sprite)
    end
    local model = find[type(entry) == "string" and "ability" or "buff"](entry)
    if saved.keepsUp(entry) then
      if model == nil and shown ~= "active" then
        model = find.missing(entry)
      end
      if model ~= nil then
        model.kept = true
      end
    end
    if shown == "missing" and model ~= nil and not model.missing then
      return nil
    end
    return model
  end

  -- Redraws every group from find, whose functions each return a src/track/auras model or nil while it is not running:
  -- buff(sprite) on the game's buff bar, ability(key) an ability's buff, player(sprite) a debuff on you and
  -- target(sprite) one on your target. missing(entry) gives the tile of a kept up buff that is not running, or nil, and
  -- shows(entry) says whether the weapon worn shows entry. A group shows nothing while on, whether their module is, is
  -- false, or while it is turned off itself. Returns whether a group's bounds changed.
  function groups.update(find, on)
    local moved = match()
    for _, name in ipairs(names) do
      local list, from = models[name], sources[name]
      for i = #list, 1, -1 do
        list[i], from[i] = nil, nil
      end
      local group = saved.buffGroup(name)
      local shown = on and group.on
      if shown then
        for _, entry in ipairs(group.sprites) do
          local model = modelOf(find, entry, group.timers.shown)
          if model then
            list[#list + 1] = model
            from[#list] = entry
          end
        end
      end
      local element = elements[name]
      element.inUse = shown
      local own = edges[name]
      own.player, own.target = saved.rowTile(name, "border", "player"), saved.rowTile(name, "border", "target")
      if element.update(list, group.timers, from, own) then
        moved = true
      end
    end
    return moved
  end

  -- The name of the group whose icon or bar the mouse is over while its tooltip shows, the entry, a sprite or key,
  -- that icon shows, and its model, or nil.
  function groups.hovered()
    for _, name in ipairs(names) do
      local model, i = elements[name].hovered()
      if model ~= nil then
        return name, sources[name][i], model
      end
    end
  end

  -- Drains every group's timer bars, since seconds after the server tick, and plays flashes on by seconds.
  function groups.step(since, seconds)
    for _, name in ipairs(names) do
      elements[name].step(since, seconds)
    end
  end

  return groups
end

return buffgroups
