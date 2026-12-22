-- The resource bars on the HUD: each src/bardefs bar shown, hidden in place or given no room, as its settings, the
-- weapon in hand and what the player has say, and the box and place of the stack bars group.
local bardefs = require("src/bardefs")
local showrules = require("src/showrules")

local resourcebars = {}

-- deps: { elements = the HUD's elements, each bar under its name, saved = src/settings }. Returns { update,
-- usesCombat }.
function resourcebars.create(deps)
  local elements, saved = deps.elements, deps.saved
  local bars = {}

  -- Whether def's bar has something to show for state: for a stack bar one of its styles in hand, its weapon or ammo in
  -- use or stacks it keeps after a swap, and stacks unless it shows at 0, for any other bar its styles and a familiar
  -- where it needs one.
  local function present(def, bar, model, state)
    if def.kind == "stacks" then
      if model == nil or state.style == nil or model.kept and not (bar.keep and model.count > 0) then
        return false
      end
      if bar.hideEmpty and model.count == 0 and not state.configuring then
        return false
      end
    elseif def.kind == "fill" and def.needs ~= nil and model == nil then
      return false
    end
    return showrules.weaponPasses(bar.rule, state)
  end

  -- Whether def's bar is on: its own setting, and the Resource bars module for every bar but the cast bar, which is
  -- a module of its own.
  local function on(def, bar)
    return bar.on and (def.kind == "cast" or saved.appearance().resourceBars)
  end

  -- Redraws every bar from models, a src/frames resources result, for state, a src/showrules state. A bar that is off
  -- or not present takes no room and is not in use. One hidden until combat or a target keeps its room. Returns whether
  -- a bar's bounds changed or the group moved, as it does where each style has a place of its own. A bar in the group
  -- is not in use on its own; the group is while one of its bars is, or, with no bars, while configuring.
  function bars.update(models, state)
    local moved = saved.useStackStyle(state.style)
    local grouped = false
    for _, def in ipairs(bardefs.BARS) do
      local bar, element, model = saved.bars()[def.name], elements[def.name], models[def.name]
      if def.untilWorn and model ~= nil and not model.kept then
        saved.seeBar(def.name)
      end
      local here = on(def, bar) and present(def, bar, model, state)
      local alone = def.kind ~= "stacks" or saved.stackAlone(def.name)
      element.inUse = here and alone
      grouped = grouped or here and not alone
      local changed
      if not here then
        changed = element.conceal(false)
      elseif model == nil and def.kind == "fill" or not showrules.passes(bar.rule, state) then
        changed = element.conceal(true)
      else
        changed = element.show(model)
      end
      moved = changed or moved
    end
    local group = elements[bardefs.GROUP]
    local reserve = not grouped and state.configuring == true and saved.appearance().resourceBars
    group.inUse = grouped or reserve
    return group.reserve(reserve) or moved
  end

  -- Whether a bar shows only in combat, so the caller reads whether the player is.
  function bars.usesCombat()
    for _, def in ipairs(bardefs.BARS) do
      local bar = saved.bars()[def.name]
      if on(def, bar) and bar.rule.show == "combat" then
        return true
      end
    end
    return false
  end

  return bars
end

return resourcebars
