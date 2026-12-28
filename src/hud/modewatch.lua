-- The player's combat mode and auto retaliate: read with each server tick's redraw, drawn as the symbols beside the
-- player frame, and what says which icons on the cooldown bars revolution presses.
local adapter = require("src/game/adapter")
local combatmode = require("src/track/combatmode")

local modewatch = {}

-- deps: { on = the src/data/modules table main.lua refills, elements = the HUD's elements by name, tracker = a
-- src/track/cooldowns tracker }.
function modewatch.create(deps)
  -- model is the src/track/combatmode model last read.
  local m = { model = combatmode.model(adapter.playerVar) }

  -- Reads the mode and draws the symbols. Returns whether their bounds changed. The game's own buttons change some of
  -- these vars in the client at the click, which sends no var change, so every server tick reads them.
  function m.update()
    m.model = combatmode.model(adapter.playerVar)
    return deps.elements.combatMode.update(m.model, deps.on.combatMode)
  end

  -- The slot of the main action bar that revolution presses the ability of model from, a src/track/cooldowns tile's, or
  -- nil when the player presses it.
  function m.slotOf(model)
    -- An item, or a weapon's special, is on the bar as something revolution never presses.
    if m.model.slots == 0 or model.main == nil or model.item then
      return nil
    end
    local kind = adapter.abilityKind(deps.tracker.structOf(model.acting or model.key, model.icon))
    return combatmode.presses(m.model, model.main, kind) and model.main or nil
  end

  return m
end

return modewatch
