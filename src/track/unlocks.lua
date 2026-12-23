-- What the player has unlocked: each ability by its level and its unlock var or quest, and what a level, talent or
-- codex adds to one, such as Surge's second charge. Everything counts as unlocked until it is read. Pure: client reads
-- the levels, vars and quests.
local ids = require("src/data/ids")
local spirits = require("src/data/spirits")
local util = require("src/lib/util")

local unlocks = {}

-- The skill an ability's level is in, by the first word of its struct's name. Every melee ability asks for Attack.
local SKILLS = {
  NECROMANCY = "NECROMANCY",
  MAGIC = "MAGIC",
  RANGED = "RANGED",
  ATTACK = "ATTACK",
  STRENGTH = "ATTACK",
  MELEE = "ATTACK",
  DEFENCE = "DEFENCE",
  CONSTITUTION = "HITPOINTS",
}
-- The skills whose name in the game is not the client's.
local SKILL_NAMES = { HITPOINTS = "Constitution" }
-- The abilities whose level is in Agility, whichever book holds them, by struct.
local AGILITY = { MAGIC_SURGE = true, RANGED_ESCAPE = true, ATTACK_DIVE = true }
-- The Necromancy levels that each let the player have one more spirit out, after the first.
local SPIRIT_LEVELS = { 52, 84, 106 }
-- Most unlock vars are the ability's struct's name, or its key's, between these.
local STRUCT, UNLOCKED = "COMBATV2_ABILITY_", "_UNLOCKED"
-- The unlock vars named after what gives the ability instead, by struct.
local VARS = {
  MAGIC_SMOKE_TENDRILS = "ANCOM_ABILITIES_UNLOCKED",
  RANGED_SHADOW_TENDRILS = "ANCOM_ABILITIES_UNLOCKED",
  CONSTITUTION_ICE_ASYLUM = "ANCOM_ABILITIES_UNLOCKED",
  MAGIC_CORRUPTION = "RAID1_MAGIC_BASIC_UNLOCKED",
  RANGED_CORRUPTION = "RAID1_RANGED_BASIC_UNLOCKED",
  CONSTITUTION_STORM_SHARDS = "RAID1_STORM_SHARDS_UNLOCKED",
  CONSTITUTION_SHATTER = "RAID1_STORM_SHARDS_UNLOCKED",
  CONSTITUTION_SURGING_ONSLAUGHT = "RAID1_SURGING_ONSLAUGHT_UNLOCKED",
  CONSTITUTION_TUSKA_WRATH = "TUSKA_WRATH_UNLOCKED",
  CONSTITUTION_REPRISAL = "GWD2_SOLO_ABILITY_UNLOCKED",
  CONSTITUTION_INGENUITY_OF_THE_HUMANS = "ALCH_ONYX_STRIKE_ABILITY_UNLOCKED",
  CONSTITUTION_DEMON_SLAYER = "DUNGEON_ULTHVEN_DEMON_SLAYER_ABILITY_UNLOCKED",
  CONSTITUTION_DRAGON_SLAYER = "DUNGEON_ULTHVEN_DRAGON_SLAYER_ABILITY_UNLOCKED",
  CONSTITUTION_UNDEAD_SLAYER = "DUNGEON_ULTHVEN_UNDEAD_SLAYER_ABILITY_UNLOCKED",
  CONSTITUTION_LIMITLESS = "MENAPHOS_LIMITLESS_ABILITY_UNLOCKED",
  DEFENCE_UNSULLIED = "MENAPHOS_UNSULLIED_ABILITY_UNLOCKED",
  MAGIC_GOLDEN_TOUCH = "MENAPHOS_GOLDEN_TOUCH_ABILITY_UNLOCKED",
  CONSTITUTION_SLAYING = "SWORLDS_SLAYING_ABILITY_UNLOCKED",
  CONSTITUTION_FEROCIOUS = "SWORLDS_FEROCIOUS_ABILITY_UNLOCKED",
  DEFENCE_AGGRESSION = "SWORLDS_AGGRESSION_ABILITY_UNLOCKED",
  ATTACK_BLADED_DIVE = "SWORLDS_UNLOCKED_BLADED_DIVE_ABILITY",
}
-- What gives the abilities behind the unlock vars whose names start with each word. Any other ability's own var is for
-- its codex, but for the necromancy ones in TALENTS.
local GIVERS = {
  ANCOM = "the Codex Ultimatus",
  RAID1 = "a Mazcab ability codex",
  SWORLDS = "a Shattered Worlds reward",
}
-- The necromancy abilities a talent gives, by struct.
local TALENTS = {}
for word in
  ([[CONJURE_SKELETON_WARRIOR CONJURE_PUTRID_ZOMBIE CONJURE_VENGEFUL_GHOST CONJURE_PHANTOM_GUARDIAN CONJURE_UNDEAD_ARMY
  COMMAND_SKELETON_WARRIOR COMMAND_PUTRID_ZOMBIE COMMAND_VENGEFUL_GHOST COMMAND_PHANTOM_GUARDIAN SPECTRAL_SCYTHE
  THREADS_OF_FATE LIFE_TRANSFER DARKNESS INVOKE_DEATH SPLIT_SOUL GREATER_BONE_SHIELD]]):gmatch("%S+")
do
  TALENTS["NECROMANCY_" .. word] = true
end
-- The quest that gives an ability, by struct.
local QUESTS = {
  MAGIC_SUNSHINE = "WORLD_WAKES",
  RANGED_DEATHS_SWIFTNESS = "WORLD_WAKES",
  DEFENCE_NATURAL_INSTINCT = "WORLD_WAKES",
  CONSTITUTION_GUTHIX_BLESSING = "WORLD_WAKES",
  DEFENCE_DEVOTION = "ONE_PIERCING_NOTE",
  CONSTITUTION_SACRIFICE = "ONE_PIERCING_NOTE",
}
-- The unlock var of each ability's second charge, which reads 1 once the player has read its Double codex.
local SECOND_CHARGES = {
  MAGIC_SURGE = "DINO_AGILITY_DOUBLE_SURGE_UNLOCKED",
  RANGED_ESCAPE = "DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED",
}
-- The struct name in the unlock var of each ability's greater form, by key. No var is sure to say it of Greater Barge,
-- Fury and Flurry.
local GREATER = {
  MAGIC_SUNSHINE = "MAGIC_GREATER_SUNSHINE",
  MAGIC_CONCENTRATED_BLAST = "MAGIC_GREATER_CONCENTRATED_BLAST",
  MAGIC_CHAIN = "MAGIC_GREATER_CHAIN",
  MAGIC_SONIC_BOOM = "MAGIC_GREATER_SONIC_WAVE",
  RANGED_RICOCHET = "RANGED_GREATER_RICOCHET",
  RANGED_DEATHS_SWIFTNESS = "RANGED_GREATER_DEATHS_SWIFTNESS",
}

-- client is the src/game/adapter reads this needs, each giving nil for what the client lacks: level(skill),
-- varbit(name) and var(name) of an unlock var, quest(name) and struct(name), whose level a recast asks for.
function unlocks.create(client)
  -- What each ability needs, by key: a list of { level, skill, var, from, quest, name }, one for each form of it, from
  -- being what sets var in words and name the form's, for any but the first.
  local needs = {}
  -- What each recast of an ability cast in stages needs, in order, by the ability's key.
  local recasts = {}
  -- The unlock vars found, and the base vars of those and of the quests.
  local bases = {}
  -- What the player still needs for each ability they have not unlocked, in words by key, the keys of SECOND_CHARGES
  -- they have one charge of, and whether they have the greater form of each of GREATER whose var the client has.
  local locked, single, greater = {}, {}, {}
  -- How many casts of each ability in stages the player has, by key, and how many spirits they can have out.
  local casts, out = {}, #spirits.LIST
  local version = 0
  local u = {}

  -- Notes the unlock var called name and its base var, for u.watches. Returns whether the client has it.
  local function watch(name)
    local varbit = client.varbit(name)
    if varbit ~= nil then
      bases[varbit.base], bases[name] = true, true
    end
    return varbit ~= nil
  end

  -- What the form of the ability with key named by struct needs, with the level its struct asks or nil. An unlock var
  -- of an upgraded form, such as Greater Sunshine's, never stands for its base ability.
  local function needOf(key, struct, level)
    local need = { level = level, skill = AGILITY[struct] and "AGILITY" or SKILLS[struct:match("^[^_]+")] }
    for _, name in ipairs({ STRUCT .. struct .. UNLOCKED, STRUCT .. key .. UNLOCKED, VARS[struct] }) do
      if need.var == nil and watch(name) then
        need.var = name
        need.from = GIVERS[name:match("^[^_]+")]
          or TALENTS[struct] and "its Well of Souls talent"
          or struct:find("^NECROMANCY") and "its incantation codex"
          or "its ability codex"
      end
    end
    local quest = QUESTS[struct] and client.quest(QUESTS[struct])
    if quest ~= nil then
      need.quest = QUESTS[struct]
      if quest.base ~= nil then
        bases[quest.base] = true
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
          needs[row.key][i].name = i > 1 and form.name or nil
        end
      end
    end
    for key, stages in pairs(ids.STAGES) do
      recasts[key] = {}
      for i = 1, stages - 1 do
        local struct = key .. "_RECAST_" .. i
        local entry = client.struct(STRUCT .. struct)
        recasts[key][i] = needOf(struct, struct, entry and entry.level)
      end
    end
    for _, name in pairs(SECOND_CHARGES) do
      watch(name)
    end
    for _, struct in pairs(GREATER) do
      watch(STRUCT .. struct .. UNLOCKED)
    end
    u.refresh()
  end

  -- Whether the player is under level in skill, false when it does not read. levels keeps those read, by skill.
  local function under(level, skill, levels)
    if levels[skill] == nil then
      levels[skill] = client.level(skill) or false
    end
    local has = levels[skill]
    return has and has > 0 and has < level
  end

  -- A list in words of what the player lacks of need, as far as the client says, empty when they meet it.
  local function lacks(need, levels)
    local list = {}
    if need.level ~= nil and need.skill ~= nil and under(need.level, need.skill, levels) then
      list[1] = "level " .. need.level .. " " .. (SKILL_NAMES[need.skill] or util.sentence(need.skill))
    end
    local quest = need.quest and client.quest(need.quest)
    if quest ~= nil and quest.finished == false then
      list[#list + 1] = "the quest " .. (quest.name or need.quest)
    end
    if need.var ~= nil and client.var(need.var) == 0 then
      list[#list + 1] = need.from
    end
    return list
  end

  -- What the player lacks for the form that asks for least of forms, such as "level 76 Attack", or for another than the
  -- first "level 30 Agility for Dive". nil with one met.
  local function missingOf(forms, levels)
    local least, name = nil, nil
    for _, need in ipairs(forms) do
      local list = lacks(need, levels)
      if least == nil or #list < #least then
        least, name = list, need.name
      end
    end
    if least == nil or #least == 0 then
      return nil
    end
    return table.concat(least, " and ") .. (name and " for " .. name or "")
  end

  -- How many spirits the player can have out: those unlocked, up to what their level allows.
  local function countSpirits(levels)
    local has, allowed = 0, 1
    for _, spirit in ipairs(spirits.LIST) do
      has = has + (locked[spirit.conjure] and 0 or 1)
    end
    for _, level in ipairs(SPIRIT_LEVELS) do
      allowed = allowed + (under(level, "NECROMANCY", levels) and 0 or 1)
    end
    return math.min(has, allowed)
  end

  -- Puts value in t under key, with a new version when that changes it.
  local function note(t, key, value)
    if t[key] ~= value then
      t[key] = value
      version = version + 1
    end
  end

  -- Reads the player's levels, unlock vars and quests again, as after a level up or an unlock.
  function u.refresh()
    if next(needs) == nil then
      return
    end
    local levels = {}
    for key, forms in pairs(needs) do
      note(locked, key, missingOf(forms, levels))
    end
    for key, name in pairs(SECOND_CHARGES) do
      note(single, key, client.var(name) == 0)
    end
    for key, struct in pairs(GREATER) do
      local value = client.var(STRUCT .. struct .. UNLOCKED)
      local has = nil
      if value ~= nil then
        has = value ~= 0
      end
      note(greater, key, has)
    end
    for key, stages in pairs(recasts) do
      local has = 1
      while stages[has] ~= nil and #lacks(stages[has], levels) == 0 do
        has = has + 1
      end
      note(casts, key, has)
    end
    out = countSpirits(levels)
  end

  -- Whether the player has unlocked the ability with key.
  function u.unlocked(key)
    return locked[key] == nil
  end

  -- What the player still needs for the ability with key, in words such as "level 76 Attack and its ability codex", or
  -- nil once it is unlocked.
  function u.missing(key)
    return locked[key]
  end

  -- A number that changes with what the player has unlocked.
  function u.version()
    return version
  end

  -- Whether the player has one charge of the ability with key, where its codex would give two.
  function u.oneCharge(key)
    return single[key] == true
  end

  -- Whether the player has the greater form of the ability with key, or nil where no var says.
  function u.greater(key)
    return greater[key]
  end

  -- How many casts the player has of the ability with key, one of ids.STAGES.
  function u.casts(key)
    return casts[key] or ids.STAGES[key]
  end

  -- How many of src/data/spirits the player can have out at once.
  function u.spirits()
    return out
  end

  -- Whether a change to the var name, an Event.VarTransmit name, can unlock something.
  function u.watches(name)
    return bases[name] == true
  end

  return u
end

return unlocks
