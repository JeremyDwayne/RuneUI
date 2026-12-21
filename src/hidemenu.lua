-- The Hide entry at the bottom of the right click menu over a HUD buff or debuff icon whose tooltip shows, which
-- needs Shift held: picking it hides a buff in its row as the Buffs page does, stops tracking a debuff, or takes a
-- buff out of its custom group. It changes only RuneUI's own settings.
local hidemenu = {}

-- What hiding a sprite does in each aura row, by element name.
local ROWS = {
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

-- deps: { saved = src/settings, elements = the HUD's elements by name, groups = src/buffgroups, info(sprite) giving
-- { name }, add(e, text, action, arg) as adapter.addMenuEntry, changed() redrawing the HUD }. Returns { ready },
-- Event.MiniMenuReady's handler. The client builds the menu every frame, so ready makes no client call and, after
-- an icon's first menu, allocates nothing.
function hidemenu.create(deps)
  local saved = deps.saved
  local labels = {}
  -- Each row's and group's action, by name, made on first use.
  local actions = {}
  for name, hide in pairs(ROWS) do
    actions[name] = function(sprite)
      hide(saved, sprite)
      deps.changed()
    end
  end

  -- "Hide " and the name of model's buff, kept by name.
  local function label(model)
    local name = deps.info(model.sprite).name or "this buff"
    local text = labels[name]
    if text == nil then
      text = "Hide " .. name
      labels[name] = text
    end
    return text
  end

  local menu = {}

  function menu.ready(e)
    for name in pairs(ROWS) do
      local row = deps.elements[name]
      local model = row.inUse and row.hovered()
      -- A missing Keep up buff's tile is set on the Buffs page.
      if model and not model.missing then
        deps.add(e, label(model), actions[name], model.sprite)
        return
      end
    end
    local group, entry, model = deps.groups.hovered()
    if group ~= nil then
      local action = actions[group]
      if action == nil then
        action = function(out)
          saved.setInBuffGroup(group, out, false)
          deps.changed()
        end
        actions[group] = action
      end
      deps.add(e, label(model), action, entry)
    end
  end

  return menu
end

return hidemenu
