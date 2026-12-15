-- The Hide nameplate and Show nameplate entries at the bottom of the game's right click menu, one for each name
-- among the NPCs and players under the mouse. The client builds the menu again on every rendered frame the mouse
-- rests on something, so entry runs for each of the game's entries and ready once they are all in, and neither
-- allocates for a name seen before.
local platemenu = {}

-- The most names one menu gets an entry for, so a crowd under the mouse cannot fill it.
platemenu.MAX = 5

-- deps: { find(kind, uid) = the name of the "npc" or "player" with that uid and whether it is hidden, or nil for
-- one that gets no entry, toggle = { npc(name), player(name) }, each hiding or showing a name, add(e, text,
-- action, arg) = src/adapter's addMenuEntry }. Returns { entry(kind, uid), ready(e) }: entry notes what a menu
-- entry is for, nil for neither an NPC nor a player, and ready adds RuneUI's entries to the Event.MiniMenuReady
-- payload e.
function platemenu.create(deps)
  -- The kinds, names and hidden states noted for the menu being built, and each name's two entry texts.
  local kinds, names, hidden = {}, {}, {}
  local count = 0
  local labels = {}
  local menu = {}

  function menu.entry(kind, uid)
    if kind == nil or count >= platemenu.MAX then
      return
    end
    local name, isHidden = deps.find(kind, uid)
    if name == nil then
      return
    end
    for i = 1, count do
      if kinds[i] == kind and names[i] == name then
        return
      end
    end
    count = count + 1
    kinds[count], names[count], hidden[count] = kind, name, isHidden
  end

  function menu.ready(e)
    for i = 1, count do
      local name = names[i]
      local label = labels[name]
      if label == nil then
        label = { [true] = "Show nameplate " .. name, [false] = "Hide nameplate " .. name }
        labels[name] = label
      end
      deps.add(e, label[hidden[i]], deps.toggle[kinds[i]], name)
    end
    count = 0
  end

  return menu
end

return platemenu
