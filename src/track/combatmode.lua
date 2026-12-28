-- The player's combat mode, whether they auto retaliate, and which slots of the main action bar revolution presses for
-- them, from the vars the game keeps those in. Pure.
local combatmode = {}

-- The setting that has Revolution leave out each kind of ability, by its COMBATV2_ABILITY_ADRENALINE_TYPE. A kind that
-- is not here, such as a special attack, revolution never presses.
local LEFT_OUT = {
  [0] = "COMBATV2_REVOLUTION_NO_BASICS",
  [1] = "COMBATV2_REVOLUTION_NO_BASICS",
  [2] = "COMBATV2_REVOLUTION_NO_ENHANCED",
  [3] = "COMBATV2_REVOLUTION_NO_THRESHOLDS",
  [4] = "COMBATV2_REVOLUTION_NO_ULTIMATES",
}
-- The slots Auto Revolution fills with the abilities it presses.
local AUTO_SLOTS = 12

-- Every var and varbit the mode comes from.
combatmode.VARS = {
  "TOPLEVEL_V2_LEGACY_COMBAT",
  "COMBATV2_COMBAT_MODE",
  "COMBATV2_AUTO_REVOLUTION_ENABLED",
  "COMBATV2_CONSERVATION_LENGTH",
  "COMBATV2_REVOLUTION_NO_BASICS",
  "COMBATV2_REVOLUTION_NO_ENHANCED",
  "COMBATV2_REVOLUTION_NO_THRESHOLDS",
  "COMBATV2_REVOLUTION_NO_ULTIMATES",
  "OPTION_NODEF",
}

-- The player's combat settings from read(name), the value of a var or nil: { mode, retaliates, slots, kinds }. mode is
-- "revolution", "auto" for Auto Revolution, "classic", or nil for Manual. retaliates is nil while that does not read,
-- as before login. slots is how many slots of the main action bar, from its first, revolution presses, and kinds holds
-- as keys the kinds of ability it does.
function combatmode.model(read)
  local model = { mode = nil, retaliates = nil, slots = 0, kinds = {} }
  if read("TOPLEVEL_V2_LEGACY_COMBAT") == 1 then
    model.mode = "classic"
  elseif read("COMBATV2_COMBAT_MODE") == 1 then
    local auto = read("COMBATV2_AUTO_REVOLUTION_ENABLED") == 1
    model.mode = auto and "auto" or "revolution"
    model.slots = auto and AUTO_SLOTS or read("COMBATV2_CONSERVATION_LENGTH") or 0
    for kind, setting in pairs(LEFT_OUT) do
      model.kinds[kind] = auto or read(setting) ~= 1 or nil
    end
  end
  local retaliate = read("OPTION_NODEF")
  if retaliate ~= nil then
    model.retaliates = retaliate ~= 1
  end
  return model
end

-- Whether model has revolution press an ability of kind in slot of the main action bar, either nil for none.
function combatmode.presses(model, slot, kind)
  return slot ~= nil and slot <= model.slots and kind ~= nil and model.kinds[kind] == true
end

return combatmode
