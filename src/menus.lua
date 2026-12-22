-- Every entry RuneUI adds to the game's right click menu. Picking one runs RuneUI's own code and sends the game
-- nothing:
--   Set role, over a group member
--   Hide nameplate and Show nameplate, over an NPC or player
--   Hide, over a buff or debuff on the HUD while Shift shows its tooltip
--   Edit mode and the ribbon's switches, over the minimap button
--   what the options window's page gives an icon on it
-- The client builds the menu again on every rendered frame the mouse rests on something, so an entry seen before
-- allocates nothing. Each part below returns { entry, ready } or one of them: entry takes each of the game's entries as
-- it is added, and ready adds to the menu once they are all in.
local menus = {}

-- The most names one menu gets a nameplate entry for, so a crowd under the mouse cannot fill it.
menus.MAX_NAMES = 5

-- Each entry's text by its first words and the name after them.
local texts = {}
local function entryText(words, name)
  local byName = texts[words]
  if byName == nil then
    byName = {}
    texts[words] = byName
  end
  if byName[name] == nil then
    byName[name] = words .. " " .. name
  end
  return byName[name]
end

-- Set role, which opens src/rolepicker. Anyone in the group gets it, as tags show only to the player who sets them.
-- deps: { row(e) = the member whose Set team entry e carries, or nil, hovered() = the member whose party cell the mouse
-- is over, or nil, pick(name), add }. It sits under Set team where the game gives the row one, else at the bottom.
function menus.role(deps)
  local added = false
  return {
    entry = function(e)
      local name = deps.row(e)
      if name ~= nil then
        deps.add(e, entryText("Set role", name), deps.pick, name)
        added = true
      end
    end,
    ready = function(e)
      local name = not added and deps.hovered() or nil
      added = false
      if name ~= nil then
        deps.add(e, entryText("Set role", name), deps.pick, name)
      end
    end,
  }
end

-- Hide nameplate and Show nameplate, one for each name among the NPCs and players under the mouse. deps: { read(e) =
-- the kind, "npc" or "player", and uid an entry is for, find(kind, uid) = its name and whether it is hidden, or nil for
-- one that gets no entry, toggle = { npc(name), player(name) }, add }.
function menus.plates(deps)
  local kinds, names, hidden = {}, {}, {}
  local count = 0

  local function noted(kind, name)
    for i = 1, count do
      if kinds[i] == kind and names[i] == name then
        return true
      end
    end
    return false
  end

  return {
    entry = function(e)
      local kind, uid = deps.read(e)
      if kind == nil or count >= menus.MAX_NAMES then
        return
      end
      local name, isHidden = deps.find(kind, uid)
      if name ~= nil and not noted(kind, name) then
        count = count + 1
        kinds[count], names[count], hidden[count] = kind, name, isHidden
      end
    end,
    ready = function(e)
      for i = 1, count do
        local words = hidden[i] and "Show nameplate" or "Hide nameplate"
        deps.add(e, entryText(words, names[i]), deps.toggle[kinds[i]], names[i])
      end
      count = 0
    end,
  }
end

-- What hiding a sprite does in each aura row, by element name.
local HIDE = {
  combatBuffs = function(saved, sprite)
    saved.setAuraCategory(sprite, "hidden")
  end,
  upkeepBuffs = function(saved, sprite)
    saved.setAuraCategory(sprite, "hidden")
  end,
  targetDebuffs = function(saved, sprite)
    saved.setTracked("target", sprite, false)
  end,
  playerDebuffs = function(saved, sprite)
    saved.setTracked("player", sprite, false)
  end,
}

-- Hide, which hides a buff in its row as the Buffs page does, stops tracking a debuff, or takes a buff out of its
-- custom group. deps: { saved = src/settings, elements = the HUD's elements by name, groups = src/buffgroups,
-- info(sprite) = { name }, changed() redrawing the HUD, add }.
function menus.hide(deps)
  local saved = deps.saved
  -- Each row's and group's action by name, a group's made on its first use.
  local actions = {}
  for name, hide in pairs(HIDE) do
    actions[name] = function(sprite)
      hide(saved, sprite)
      deps.changed()
    end
  end

  local function groupAction(group)
    if actions[group] == nil then
      actions[group] = function(entry)
        saved.setInBuffGroup(group, entry, false)
        deps.changed()
      end
    end
    return actions[group]
  end

  local function add(e, model, action, arg)
    deps.add(e, entryText("Hide", deps.info(model.sprite).name or "this buff"), action, arg)
  end

  return {
    ready = function(e)
      for name in pairs(HIDE) do
        local row = deps.elements[name]
        local model = row.inUse and row.hovered()
        -- A missing Keep up buff's tile is set on the Buffs page.
        if model and not model.missing then
          add(e, model, actions[name], model.sprite)
          return
        end
      end
      local group, entry, model = deps.groups.hovered()
      if group ~= nil then
        add(e, model, groupAction(group), entry)
      end
    end,
  }
end

-- Edit mode and the ribbon's switches: out of combat fading, action bar fading and hiding the button. deps: { icon =
-- src/minimapicon, options = src/options, ribbon = src/ribbon, saved = src/settings, add }.
function menus.minimap(deps)
  return {
    ready = function(e)
      if not deps.icon.hovered then
        return
      end
      if not deps.options.editing() then
        deps.add(e, "Edit mode", deps.options.edit)
      end
      local appearance = deps.saved.appearance()
      for _, switch in ipairs(deps.ribbon.SWITCHES) do
        deps.add(e, deps.ribbon.menuText(switch, appearance), deps.options.flip, switch)
      end
    end,
  }
end

-- Subscribes parts, a list, to the menu's events in order, each apart so one that raises leaves the others.
function menus.subscribe(parts)
  for i, part in ipairs(parts) do
    if part.entry ~= nil then
      Event.MiniMenuEntryAdded.Subscribe("menu" .. i, part.entry)
    end
    Event.MiniMenuReady.Subscribe("menu" .. i, part.ready)
  end
end

return menus
