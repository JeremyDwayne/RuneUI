-- The ammo or spell in use: read from the client only while something on the HUD shows it, and drawn as the ammo icon
-- and the ammo text. The Ammo in use tile of a cooldown bar and the ammo stacks bars take it from here too.
local adapter = require("src/game/adapter")
local ammo = require("src/track/ammo")
local savedammo = require("src/settings/savedammo")
local showrules = require("src/track/showrules")

local ammouse = {}

-- deps: { saved = src/settings/settings, on = the src/data/modules table main.lua refills, elements = the HUD's
-- elements by name, tracker = a src/track/cooldowns tracker, buffs = a src/track/bufftimes tracker, holdsAmmo(style,
-- hands) = whether a cooldown bar shows the Ammo in use tile, state = main.lua's { sample } }.
function ammouse.create(deps)
  local saved, on, tracker, buffs = deps.saved, deps.on, deps.tracker, deps.buffs
  -- The vars that change the ammo or spell in use with no change of worn items: the quiver's active slot, the last
  -- spell cast and the spell selected, whose change arrives under its base var's name.
  local vars = { QUIVER_ACTIVE_AMMO = true, COMBATV2_LAST_MAGIC_SPELL = true }
  local selected = adapter.varbit("AUTOCAST_SPELL")
  if selected ~= nil then
    vars[selected.base] = true
  end

  -- model is the src/track/ammo model last read, nil for none in use.
  local a = { model = nil }

  -- Whether an ammo's stacks bar is on, which reads the game's buff and debuff bars whatever ammo is in use.
  local function barOn()
    return on.resourceBars and (saved.resourceBars().ammoStacks.on or saved.resourceBars().wenStacks.on)
  end

  -- Whether the ammo icon or the ammo text, whose settings those are, is on.
  local function elementOn(settings)
    return on.cooldownBars and settings.on
  end

  -- Whether anything on the HUD shows the ammo in use or its stacks.
  function a.shown()
    local ammos = saved.ammo()
    return elementOn(ammos.icon)
      or elementOn(ammos.text)
      or on.cooldownBars and deps.holdsAmmo(tracker.style(), adapter.hands())
      or barOn()
  end

  -- Reads model for the worn weapon's style, or nothing from the client while nothing shows it.
  function a.read()
    a.model = nil
    local style = tracker.style()
    if not a.shown() then
      return
    end
    if deps.state.sample then
      a.model = (style == "ranged" or style == "magic") and ammo.sample(style) or nil
      return
    end
    local reads = style == "ranged" and adapter.ammo() or style == "magic" and adapter.spell() or nil
    a.model = ammo.model(reads, buffs.buff, buffs.debuff)
  end

  -- The src/track/ammo rows the stacks bars draw, or nil while none is on.
  function a.rows()
    return barOn() and ammo.rows(buffs.buff, buffs.debuff, a.model and a.model.bar) or nil
  end

  -- Draws the ammo icon and the ammo text by rules, what src/track/showrules checks against. Returns whether the bounds
  -- of either changed.
  function a.draw(rules)
    local moved = false
    for _, def in ipairs(savedammo.ELEMENTS) do
      local settings = saved.ammo()[def.id]
      local shows = showrules.passes(settings.rule, rules)
      moved = deps.elements[def.element].update(a.model, settings, elementOn(settings), shows) or moved
    end
    return moved
  end

  -- Takes the name of a var that changed. Returns whether it can change the ammo in use.
  function a.onVar(name)
    if vars[name] then
      adapter.ammoChanged()
    end
    return vars[name] == true
  end

  return a
end

return ammouse
