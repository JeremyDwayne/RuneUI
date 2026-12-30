-- Which of the player's prayers and curses are on, by cooldown tile key, from the varbits the game's action bar puts a
-- gold ring round a prayer by. Pure: client reads the vars.
local ids = require("src/data/ids")

local prayers = {}

local PRAYER, CURSE, BOOST = ids.PRAYER_KEY, ids.CURSE_KEY, "COMBATV2_PRAYER_BOOST_"
-- What reads 1 while quick prayers are on, and the number of the set of them in use, from 0. The key of each set ends
-- in its number, and QUICK is that of the button that turns on whichever is picked.
local QUICK_ON, QUICK_SET = "TOPSTAT_PRAYER_BUTTON", "PRAYER_QUICK_ACTIVE_PRESET"
local QUICK, SET = "PRAYER_QUICKPRAYERS_DUMMY_STRUCT", "^PRAYER_QUICKPRAYERS_PRESET_(%d+)$"

-- The varbits not named after their prayer's or curse's key, by that key.
local VARBITS = {
  PRAYER_PROTECT_MAGIC = "COMBATV2_PRAYER_PROTECT_MAGE",
  PRAYER_PROTECT_MISSILES = "COMBATV2_PRAYER_PROTECT_RANGE",
  PRAYER_SUMMONING = "COMBATV2_PRAYER_PROTECT_SUMMONING",
  PRAYER_RAPID_HEAL = "COMBATV2_PRAYER_HEAL",
  CURSE_DEFLECT_MISSILES = "CURSE_DEFLECT_RANGED",
  CURSE_LEECH_RANGE_STRENGTH = "CURSE_LEECH_RANGED_STRENGTH",
  CURSE_SAP_MAGIC_STRENGTH = "CURSE_SAP_MAGIC_STR",
  CURSE_SAP_RANGE_STRENGTH = "CURSE_SAP_RANGE_STR",
  CURSE_SAP_STRENGTH = "CURSE_SAP_MELEE_STR",
}
-- The prayers that are tiers of one, which share its varbit, by the end of that one's name.
for stat, tiers in pairs({
  DEFENCE = "THICKSKIN ROCKSKIN STEELSKIN",
  MELEE_ATTACK = "CLARITY_THOUGHT IMPROVED_REFLEXES INCREDIBLE_REFLEXES",
  MELEE_STRENGTH = "BURST_STRENGTH SUPERHUMAN_STRENGTH ULTIMATE_STRENGTH",
  RANGED_ATTACK = "SHARP_EYE HAWK_EYE EAGLE_EYE",
  RANGED_STRENGTH = "UNSTOPPABLE_FORCE UNRELENTING_FORCE OVERPOWERING_FORCE",
  MAGIC_ATTACK = "MYSTIC_WILL MYSTIC_LORE MYSTIC_MIGHT",
  MAGIC_STRENGTH = "CHARGE SUPER_CHARGE OVERCHARGE",
  NECROMANCY_ATTACK = "HAND_OF_FATE HAND_OF_DOOM HAND_OF_JUDGEMENT",
  NECROMANCY_STRENGTH = "DECAY HASTENED_DECAY ACCELERATED_DECAY",
}) do
  for tier in tiers:gmatch("%S+") do
    VARBITS[PRAYER .. tier] = BOOST .. stat
  end
end

-- The name of the varbit that reads 1 while what key stands for is on, and for a set of quick prayers its number. nil
-- for a key of anything but a prayer or a curse.
local function varbitOf(key)
  local set = key:match(SET)
  if set ~= nil or key == QUICK then
    return QUICK_ON, tonumber(set)
  elseif key:find(CURSE, 1, true) == 1 then
    return VARBITS[key] or key
  elseif key:find(PRAYER, 1, true) == 1 then
    return VARBITS[key] or "COMBATV2_" .. key
  end
end

-- client is the src/game/adapter reads this needs: varbit(name), giving { base }, and var(name), each nil for what the
-- client lacks.
function prayers.create(client)
  -- What on found of each key asked for: { name, set } as varbitOf gives them, or false for no prayer.
  local known = {}
  -- The value of each varbit read since a base var of theirs last changed, false for one the client lacks, and the
  -- names of those base vars.
  local values, bases = {}, {}
  local p = {}

  local function value(name)
    if values[name] == nil then
      local varbit = client.varbit(name)
      if varbit ~= nil then
        bases[varbit.base] = true
      end
      values[name] = varbit ~= nil and client.var(name)
    end
    return values[name]
  end

  -- Whether the prayer, curse or set of quick prayers with key is on, or nil for another key or where the client does
  -- not say, as before login.
  function p.on(key)
    if known[key] == nil then
      local name, set = varbitOf(key)
      known[key] = name ~= nil and { name = name, set = set }
    end
    local prayer = known[key]
    local on = prayer and value(prayer.name)
    if not on then
      return nil
    end
    return on == 1 and (prayer.set == nil or value(QUICK_SET) == prayer.set)
  end

  -- Reads every varbit again when next asked, as after a login.
  function p.forget()
    values = {}
  end

  -- Takes the name of each var that changed, an Event.VarTransmit name. Returns whether a prayer asked for can have
  -- gone on or off by it.
  function p.onVar(name)
    if bases[name] then
      p.forget()
    end
    return bases[name] == true
  end

  return p
end

return prayers
