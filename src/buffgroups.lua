-- The custom buff groups on the HUD: one src/aurarow element for each saved group that holds a buff or debuff, made as
-- it gets its first and destroyed as it loses its last or is deleted, showing which of them run, as icons or bars. The
-- elements sit in the HUD's element table under the groups' names, so view.arrange and edit mode place them like any
-- other.
local savedauras = require("src/savedauras")

local buffgroups = {}

-- The most icons a group shows, as an aura row.
local MAX_SHOWN = 10

-- deps: { elements = the HUD's elements by name, saved = src/settings, create(name, record) returning a new
-- src/aurarow in the current look for the src/savedauras group record }. Returns { update, hovered, step }.
function buffgroups.create(deps)
  local elements, saved = deps.elements, deps.saved
  -- The groups shown, by name, the saved groups' version they were matched to, and each one's models and the entries
  -- they came from, reused.
  local names = {}
  local matched = nil
  local models = {}
  local sources = {}

  -- Makes the elements match the saved groups that hold buffs. Returns whether one came, went or changed its bounds.
  local function match()
    if matched == saved.buffGroupsVersion() then
      return false
    end
    matched = saved.buffGroupsVersion()
    local went = false
    local held = {}
    for _, name in ipairs(saved.buffGroupNames()) do
      local group = saved.buffGroup(name)
      if #group.sprites > 0 then
        held[#held + 1] = name
      end
    end
    for _, name in ipairs(names) do
      local group = saved.buffGroup(name)
      if group == nil or #group.sprites == 0 then
        elements[name].destroy()
        elements[name] = nil
        models[name] = nil
        sources[name] = nil
        went = true
      end
    end
    names = held
    for _, name in ipairs(names) do
      if elements[name] == nil then
        elements[name] = deps.create(name, saved.buffGroup(name))
        models[name] = {}
        sources[name] = {}
        went = true
      end
      went = elements[name].configure(saved.buffGroup(name)) or went
    end
    return went
  end

  local groups = {}

  -- The model of entry, a src/savedauras group entry, from the find functions groups.update takes.
  local function modelOf(find, entry)
    local kind, sprite = savedauras.debuffOf(entry)
    if kind ~= nil then
      return find[kind](sprite)
    end
    return find[type(entry) == "string" and "ability" or "buff"](entry)
  end

  -- Redraws every group with the buff icons' bars when asBars, from find, whose functions each return a src/auras model
  -- or nil while it is not running: buff(sprite) on the game's buff bar, ability(key) an ability's buff, player(sprite)
  -- a debuff on you and target(sprite) one on your target. A group shows nothing while on is false, as with the Buff
  -- rows module off, or while it is turned off itself. Returns whether a group's bounds changed.
  function groups.update(find, asBars, on)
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
          if #list >= MAX_SHOWN then
            break
          end
          local model = modelOf(find, entry)
          if model then
            list[#list + 1] = model
            from[#list] = entry
          end
        end
      end
      local element = elements[name]
      element.inUse = shown
      if element.update(list, asBars, saved.auraTimers(name), from) then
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

  -- Drains every group's timer bars, since seconds after the server tick.
  function groups.step(since)
    for _, name in ipairs(names) do
      elements[name].step(since)
    end
  end

  return groups
end

return buffgroups
