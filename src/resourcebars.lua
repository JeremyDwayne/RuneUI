-- The resource bars on the HUD: each src/bardefs bar shown, hidden in place or given no room, as its settings and what
-- the player has say.
local bardefs = require("src/bardefs")
local showrules = require("src/showrules")

local resourcebars = {}

-- deps: { elements = the HUD's elements, each bar under its name, saved = src/settings }. Returns { update,
-- usesCombat }.
function resourcebars.create(deps)
  local elements, saved = deps.elements, deps.saved
  -- The combat styles wielded since the plugin loaded. A stack bar shows from its style's first use on. A bar that
  -- needs an item, such as a worn bow, shows from the first time its model came with one, which seen holds by name.
  local wielded = {}
  local seen = {}
  local bars = {}

  -- Whether the player has what def's bar shows: a style that builds its stacks, an item it needs, or a familiar.
  local function present(def, bar, model, configuring)
    if def.needs ~= nil and def.kind == "stacks" then
      seen[def.name] = seen[def.name] or model ~= nil
      if def.untilWorn and model ~= nil then
        saved.seeBar(def.name)
      end
      return model ~= nil and not (bar.hideEmpty and model.count == 0)
    end
    if def.kind == "stacks" then
      return model ~= nil and (configuring or wielded[def.style] and not (bar.hideEmpty and model.count == 0))
    end
    return model ~= nil or def.kind ~= "fill"
  end

  -- Whether def's bar is on: its own setting, and the Resource bars module for every bar but the cast bar, which is
  -- a module of its own.
  local function on(def, bar)
    return bar.on and (def.kind == "cast" or saved.appearance().resourceBars)
  end

  -- Redraws every bar from models, a src/frames resources result, for state, a src/showrules state. A bar that is off
  -- takes no room, nor does one whose stacks, item or familiar the player lacks, unless state is configuring or the
  -- item was had before. One its rule hides keeps its room. Returns whether a bar's bounds changed.
  function bars.update(models, state)
    if state.style ~= nil then
      wielded[state.style] = true
    end
    local moved = false
    for _, def in ipairs(bardefs.BARS) do
      local bar, element, model = saved.bars()[def.name], elements[def.name], models[def.name]
      element.inUse = on(def, bar)
      local changed
      if not element.inUse then
        changed = element.conceal(false)
      elseif not present(def, bar, model, state.configuring) then
        local configuring = state.configuring and not (def.untilWorn and not saved.seenBars()[def.name])
        changed = element.conceal(configuring or def.name == "resource" or seen[def.name] == true)
      elseif not showrules.passes(bar.rule, state) then
        changed = element.conceal(true)
      else
        changed = element.show(model)
      end
      moved = changed or moved
    end
    return moved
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
