-- The player's combat mode and auto retaliate: read when a var that holds them changes, drawn as the symbols beside the
-- player frame, and what says which icons on the cooldown bars revolution presses.
local adapter = require("src/game/adapter")
local combatmode = require("src/track/combatmode")

local modewatch = {}

-- How many server ticks' redraws read the mode after a change: the one the change arrives in, and the next, as a varbit
-- can lag its var until then.
local READS = 2

-- deps: { on = the src/data/modules table main.lua refills, elements = the HUD's elements by name, tracker = a
-- src/track/cooldowns tracker }.
function modewatch.create(deps)
  -- The bits of each var that hold the mode, by the name its changes arrive under: a varbit's is its base var's.
  local bits = {}
  for _, name in ipairs(combatmode.VARS) do
    local varbit = adapter.varbit(name)
    local base = varbit and varbit.base or name
    bits[base] = (bits[base] or 0) | (varbit and varbit.mask or -1)
  end

  -- model is the src/track/combatmode model last read.
  local m = { model = combatmode.model(adapter.playerVar) }
  local left = 0

  -- Has the redraws of the next READS server ticks read the mode. A login needs it too, as the vars of another
  -- character may send no change.
  function m.refresh()
    left = READS
  end

  -- Draws the symbols, from the client again after a refresh or while it could not be read, as before login. ticked is
  -- true for a server tick's redraw. Returns whether their bounds changed.
  function m.update(ticked)
    if left > 0 or m.model.retaliates == nil then
      m.model = combatmode.model(adapter.playerVar)
      left = ticked and math.max(0, left - 1) or left
    end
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

  -- Takes a var change. Returns whether it changes the mode.
  function m.onVar(name, old, new)
    local changed = bits[name] ~= nil and ((old or 0) ~ (new or 0)) & bits[name] ~= 0
    if changed then
      m.refresh()
    end
    return changed
  end

  return m
end

return modewatch
