-- What the player has unlocked: each ability by its level and its unlock var, and what a codex adds to one, such as
-- Surge's second charge. Everything counts as unlocked until it is read. Pure: client reads the levels and vars.
local unlocks = {}

-- The skill an ability's level is in, by the first word of its struct's name.
local SKILLS = {
  NECROMANCY = "NECROMANCY",
  MAGIC = "MAGIC",
  RANGED = "RANGED",
  ATTACK = "ATTACK",
  STRENGTH = "STRENGTH",
  DEFENCE = "DEFENCE",
  CONSTITUTION = "HITPOINTS",
}
-- An ability's unlock var is its struct's name, or its key's, between these.
local STRUCT, UNLOCKED = "COMBATV2_ABILITY_", "_UNLOCKED"
-- The unlock var of each ability's second charge, which reads 1 once the player has read its Double codex.
local SECOND_CHARGES = {
  MAGIC_SURGE = "DINO_AGILITY_DOUBLE_SURGE_UNLOCKED",
  RANGED_ESCAPE = "DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED",
}

-- client is the src/game/adapter reads this needs, each giving nil for what the client lacks: level(skill), and
-- varbit(name) and var(name) of an unlock var.
function unlocks.create(client)
  -- What each ability needs, by key: a list of { level, skill, var }, one for each form of it.
  local needs = {}
  -- The base vars of the unlock vars found.
  local bases = {}
  -- The keys the player has not unlocked, and those of SECOND_CHARGES they have one charge of.
  local locked, single = {}, {}
  local u = {}

  -- Notes the base var of the unlock var called name, for u.watches. Returns whether the client has it.
  local function watch(name)
    local varbit = client.varbit(name)
    if varbit ~= nil then
      bases[varbit.base] = true
    end
    return varbit ~= nil
  end

  -- What the form of the ability with key named by struct needs, with the level its struct asks or nil. An unlock var
  -- of an upgraded form, such as Greater Sunshine's, never stands for its base ability.
  local function needOf(key, struct, level)
    local need = { level = level, skill = SKILLS[struct:match("^[^_]+")] }
    for _, name in ipairs({ struct, key }) do
      if need.var == nil and watch(STRUCT .. name .. UNLOCKED) then
        need.var = STRUCT .. name .. UNLOCKED
      end
    end
    return need
  end

  -- Takes src/track/abilitybook's rows, once it has read every book, and reads what the player has of them.
  function u.read(rows)
    for _, row in ipairs(rows) do
      if row.structs ~= nil then
        needs[row.key] = {}
        for i, form in ipairs(row.structs) do
          needs[row.key][i] = needOf(row.key, form.struct, form.level)
        end
      end
    end
    for _, name in pairs(SECOND_CHARGES) do
      watch(name)
    end
    u.refresh()
  end

  -- Whether the player meets need, as far as the client says. levels keeps the levels read, by skill.
  local function meets(need, levels)
    if need.level ~= nil and need.skill ~= nil then
      if levels[need.skill] == nil then
        levels[need.skill] = client.level(need.skill) or false
      end
      local level = levels[need.skill]
      if level and level > 0 and level < need.level then
        return false
      end
    end
    return need.var == nil or client.var(need.var) ~= 0
  end

  local function meetsAny(forms, levels)
    for _, need in ipairs(forms) do
      if meets(need, levels) then
        return true
      end
    end
    return false
  end

  -- Reads the player's levels and unlock vars again, as after a level up or an unlock.
  function u.refresh()
    if next(needs) == nil then
      return
    end
    local levels = {}
    for key, forms in pairs(needs) do
      locked[key] = not meetsAny(forms, levels)
    end
    for key, name in pairs(SECOND_CHARGES) do
      single[key] = client.var(name) == 0
    end
  end

  -- Whether the player has unlocked the ability with key.
  function u.unlocked(key)
    return not locked[key]
  end

  -- Whether the player has one charge of the ability with key, where its codex would give two.
  function u.oneCharge(key)
    return single[key] == true
  end

  -- Whether a change to the var name, an Event.VarTransmit name, can unlock something.
  function u.watches(name)
    return bases[name] == true
  end

  return u
end

return unlocks
