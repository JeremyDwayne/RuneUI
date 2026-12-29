local spirits = require("src/data/spirits")
local unlocks = require("src/track/unlocks")

local ABILITY = "COMBATV2_ABILITY_"

-- A client where levels holds the level in each skill, varbits the base var of each unlock varbit, vars its value and
-- quests a { finished, base } for each quest.
local function client()
  local c = { levels = {}, varbits = {}, vars = {}, quests = {} }
  function c.level(skill)
    return c.levels[skill]
  end
  function c.varbit(name)
    return c.varbits[name] and { base = c.varbits[name], mask = 1 }
  end
  function c.var(name)
    return c.vars[name]
  end
  function c.struct() end
  function c.quest(name)
    return c.quests[name]
  end
  return c
end

-- An ability book row for key, whose forms are given as { struct, level, name }.
local function row(key, ...)
  local structs = {}
  for i, form in ipairs({ ... }) do
    structs[i] = { struct = form[1], level = form[2], name = form[3] }
  end
  return { key = key, structs = structs }
end

-- Whether each of keys is unlocked, in order.
local function has(u, ...)
  local out = {}
  for i, key in ipairs({ ... }) do
    out[i] = u.unlocked(key)
  end
  return out
end

describe("unlocks", function()
  it("locks an ability below its level until the skill reaches it, not one whose level does not read", function()
    local c = client()
    c.levels = { MAGIC = 79, ATTACK = 20 }
    local u = unlocks.create(c)
    local keys = { "MAGIC_SUNSHINE", "MAGIC_CHAIN", "RANGED_SNIPE", "ATTACK_FLURRY", "WEAPON_INSTABILITY" }
    assert.are.same({ true, true, true, true, true }, has(u, table.unpack(keys)))
    u.read({
      row("MAGIC_SUNSHINE", { "MAGIC_SUNSHINE", 80 }),
      row("MAGIC_CHAIN", { "MAGIC_CHAIN" }),
      row("RANGED_SNIPE", { "RANGED_SNIPE", 80 }),
      row("ATTACK_FLURRY", { "ATTACK_FLURRY", 30 }),
      { key = "WEAPON_INSTABILITY" },
    })
    assert.are.same({ false, true, true, false, true }, has(u, table.unpack(keys)))
    c.levels.MAGIC = 80
    u.refresh()
    assert.is_true(u.unlocked("MAGIC_SUNSHINE"))
  end)

  it("asks for the Prayer level of a prayer or a curse", function()
    local c = client()
    c.levels = { PRAYER = 70 }
    local u = unlocks.create(c)
    u.read({
      row("PRAYER_PIETY", { "COMBATV2_PRAYER_PIETY", 70 }),
      row("CURSE_SOULSPLIT", { "COMBATV2_CURSE_SOULSPLIT", 92 }),
    })
    assert.is_nil(u.needsFor("PRAYER_PIETY"))
    assert.are.equal("level 92 Prayer", u.needsFor("CURSE_SOULSPLIT"))
  end)

  it("locks an ability whose unlock var reads 0, named by its struct or its key, and watches its base", function()
    local c = client()
    c.varbits = {
      [ABILITY .. "MAGIC_MAGMA_TEMPEST_UNLOCKED"] = "COMBATV2_ABILITY_UNLOCKED",
      [ABILITY .. "STRENGTH_CHAOS_ROAR_UNLOCKED"] = "COMBATV2_ABILITY_UNLOCKED",
      [ABILITY .. "MAGIC_GREATER_SUNSHINE_UNLOCKED"] = "COMBATV2_ABILITY_UNLOCKED",
    }
    c.vars = {
      [ABILITY .. "MAGIC_MAGMA_TEMPEST_UNLOCKED"] = 0,
      [ABILITY .. "MAGIC_GREATER_SUNSHINE_UNLOCKED"] = 0,
    }
    local u = unlocks.create(c)
    u.read({
      row("MAGIC_MAGMA_TEMPEST", { "MAGIC_MAGMA_TEMPEST" }, { "MAGIC_MAGMA_TEMPEST_REVOLUTION" }),
      row("STRENGTH_CHAOS_ROAR", { "STRENGTH_CHAOS_ROAR" }),
      row("MAGIC_SUNSHINE", { "MAGIC_SUNSHINE" }),
    })
    assert.are.same({ false, true, true }, has(u, "MAGIC_MAGMA_TEMPEST", "STRENGTH_CHAOS_ROAR", "MAGIC_SUNSHINE"))
    assert.are.same({ true, false }, { u.watches("COMBATV2_ABILITY_UNLOCKED"), u.watches("LIFEPOINTS") })
    -- The client sends some varbits under their own name.
    assert.is_true(u.watches(ABILITY .. "MAGIC_MAGMA_TEMPEST_UNLOCKED"))
    c.vars[ABILITY .. "MAGIC_MAGMA_TEMPEST_UNLOCKED"] = 1
    u.refresh()
    assert.is_true(u.unlocked("MAGIC_MAGMA_TEMPEST"))
  end)

  it("reads a melee ability's level from Attack, and Surge's, Escape's and Dive's from Agility", function()
    local c = client()
    c.levels = { ATTACK = 76, STRENGTH = 1, AGILITY = 4, MAGIC = 99, RANGED = 99 }
    local u = unlocks.create(c)
    u.read({
      row("STRENGTH_BERSERK", { "STRENGTH_BERSERK", 76 }),
      row("STRENGTH_CHAOS_ROAR", { "STRENGTH_CHAOS_ROAR", 92 }),
      row("MAGIC_SURGE", { "MAGIC_SURGE", 5 }),
      row("RANGED_ESCAPE", { "RANGED_ESCAPE", 5 }),
      row("ATTACK_BLADED_DIVE", { "ATTACK_BLADED_DIVE", 80 }, { "ATTACK_DIVE", 30 }),
    })
    local keys = { "STRENGTH_BERSERK", "STRENGTH_CHAOS_ROAR", "MAGIC_SURGE", "RANGED_ESCAPE", "ATTACK_BLADED_DIVE" }
    assert.are.same({ true, false, false, false, false }, has(u, table.unpack(keys)))
    c.levels = { ATTACK = 40, STRENGTH = 99, AGILITY = 30 }
    u.refresh()
    assert.are.same({ false, false, true, true, true }, has(u, table.unpack(keys)))
  end)

  it("counts the spirits the player can have out, those unlocked up to what their Necromancy level allows", function()
    local c = client()
    local u = unlocks.create(c)
    assert.are.equal(4, u.spirits())
    local rows = {}
    for i, spirit in ipairs(spirits.LIST) do
      rows[i] = row(spirit.conjure, { spirit.conjure })
      c.varbits[ABILITY .. spirit.conjure .. "_UNLOCKED"] = "COMBATV2_ABILITY_UNLOCKED"
      c.vars[ABILITY .. spirit.conjure .. "_UNLOCKED"] = 1
    end
    u.read(rows)
    assert.are.equal(4, u.spirits())
    local allowed = {}
    for i, level in ipairs({ 1, 51, 52, 83, 84, 105, 106 }) do
      c.levels.NECROMANCY = level
      u.refresh()
      allowed[i] = u.spirits()
    end
    assert.are.same({ 1, 1, 2, 2, 3, 3, 4 }, allowed)
    c.vars[ABILITY .. spirits.LIST[4].conjure .. "_UNLOCKED"] = 0
    c.vars[ABILITY .. spirits.LIST[3].conjure .. "_UNLOCKED"] = 0
    u.refresh()
    assert.are.equal(2, u.spirits())
  end)

  it("counts the casts of an ability cast in stages that the player has unlocked, by var or by level", function()
    local c = client()
    local SCYTHE, DISMEMBER = "NECROMANCY_SPECTRAL_SCYTHE", "MELEE_DISMEMBER"
    function c.struct(name)
      local levels = { MELEE_DISMEMBER_RECAST_1 = 60, MELEE_DISMEMBER_RECAST_2 = 75 }
      return { struct = name, level = levels[name:sub(#ABILITY + 1)] }
    end
    for i = 1, 2 do
      c.varbits[ABILITY .. SCYTHE .. "_RECAST_" .. i .. "_UNLOCKED"] = "COMBATV2_ABILITY_UNLOCKED"
      c.vars[ABILITY .. SCYTHE .. "_RECAST_" .. i .. "_UNLOCKED"] = 2 - i
    end
    c.levels.ATTACK = 59
    local u = unlocks.create(c)
    assert.are.same({ 3, 3 }, { u.casts(SCYTHE), u.casts(DISMEMBER) })
    u.read({ row(SCYTHE, { SCYTHE }) })
    assert.are.same({ 2, 1 }, { u.casts(SCYTHE), u.casts(DISMEMBER) })
    c.levels.ATTACK = 75
    c.vars[ABILITY .. SCYTHE .. "_RECAST_2_UNLOCKED"] = 1
    u.refresh()
    assert.are.same({ 3, 3 }, { u.casts(SCYTHE), u.casts(DISMEMBER) })
  end)

  it("locks an ability whose unlock var is named after what gives it while that reads 0", function()
    local c = client()
    c.varbits = {
      ANCOM_ABILITIES_UNLOCKED = "TPR_VAR",
      SWORLDS_UNLOCKED_BLADED_DIVE_ABILITY = "SWORLDS_VAR",
    }
    c.vars = { ANCOM_ABILITIES_UNLOCKED = 0, SWORLDS_UNLOCKED_BLADED_DIVE_ABILITY = 0 }
    c.levels = { MAGIC = 99, RANGED = 99, ATTACK = 99, AGILITY = 29 }
    local u = unlocks.create(c)
    u.read({
      row("MAGIC_SMOKE_TENDRILS", { "MAGIC_SMOKE_TENDRILS", 75 }),
      row("RANGED_SHADOW_TENDRILS", { "RANGED_SHADOW_TENDRILS", 75 }),
      row("RANGED_CORRUPTION", { "RANGED_CORRUPTION", 70 }),
      row("ATTACK_BLADED_DIVE", { "ATTACK_BLADED_DIVE", 65 }, { "ATTACK_DIVE", 30 }),
    })
    local keys = { "MAGIC_SMOKE_TENDRILS", "RANGED_SHADOW_TENDRILS", "RANGED_CORRUPTION", "ATTACK_BLADED_DIVE" }
    -- The client lacks Corruption Shot's var, so its level alone decides.
    assert.are.same({ false, false, true, false }, has(u, table.unpack(keys)))
    assert.are.same({ true, true }, { u.watches("TPR_VAR"), u.watches("SWORLDS_VAR") })
    c.vars.ANCOM_ABILITIES_UNLOCKED, c.levels.AGILITY = 1, 30
    u.refresh()
    assert.are.same({ true, true, true, true }, has(u, table.unpack(keys)))
  end)

  it("locks an ability a quest gives until it is finished, not one whose quest does not read", function()
    local c = client()
    c.quests.WORLD_WAKES = { finished = false, base = "WORLD_WAKES_VAR" }
    local u = unlocks.create(c)
    u.read({ row("MAGIC_SUNSHINE", { "MAGIC_SUNSHINE" }), row("DEFENCE_DEVOTION", { "DEFENCE_DEVOTION" }) })
    assert.are.same({ false, true }, has(u, "MAGIC_SUNSHINE", "DEFENCE_DEVOTION"))
    assert.is_true(u.watches("WORLD_WAKES_VAR"))
    c.quests.WORLD_WAKES.finished = true
    u.refresh()
    assert.is_true(u.unlocked("MAGIC_SUNSHINE"))
  end)

  it("says what a locked ability still needs, by the form that needs least", function()
    local c = client()
    local SCYTHE, ROAR = ABILITY .. "NECROMANCY_SPECTRAL_SCYTHE_UNLOCKED", ABILITY .. "STRENGTH_CHAOS_ROAR_UNLOCKED"
    c.varbits = { [SCYTHE] = "A", [ROAR] = "A", ANCOM_ABILITIES_UNLOCKED = "B", RAID1_STORM_SHARDS_UNLOCKED = "C" }
    c.varbits.SWORLDS_UNLOCKED_BLADED_DIVE_ABILITY, c.varbits.SWORLDS_AGGRESSION_ABILITY_UNLOCKED = "D", "D"
    c.varbits[ABILITY .. "NECROMANCY_INVOKE_LORD_OF_BONES_UNLOCKED"] = "A"
    for name in pairs(c.varbits) do
      c.vars[name] = 0
    end
    c.quests.WORLD_WAKES = { finished = false, base = "E", name = "The World Wakes" }
    c.quests.ONE_PIERCING_NOTE = { finished = false, name = "One Piercing Note" }
    c.levels = { NECROMANCY = 61, ATTACK = 92, MAGIC = 99, HITPOINTS = 60, DEFENCE = 84, AGILITY = 29 }
    local u = unlocks.create(c)
    u.read({
      row("NECROMANCY_SPECTRAL_SCYTHE", { "NECROMANCY_SPECTRAL_SCYTHE", 62 }),
      row("STRENGTH_CHAOS_ROAR", { "STRENGTH_CHAOS_ROAR", 92 }),
      row("MAGIC_SMOKE_TENDRILS", { "MAGIC_SMOKE_TENDRILS", 75 }),
      row("CONSTITUTION_STORM_SHARDS", { "CONSTITUTION_STORM_SHARDS", 70 }),
      row("DEFENCE_NATURAL_INSTINCT", { "DEFENCE_NATURAL_INSTINCT", 85 }),
      row("ATTACK_BLADED_DIVE", { "ATTACK_BLADED_DIVE", 99, "Bladed Dive" }, { "ATTACK_DIVE", 30, "Dive" }),
      row("STRENGTH_FURY", { "STRENGTH_FURY", 95, "Fury" }, { "STRENGTH_GREATER_FURY", 97, "Greater Fury" }),
      row("NECROMANCY_INVOKE_LORD_OF_BONES", { "NECROMANCY_INVOKE_LORD_OF_BONES", 78 }),
      row("DEFENCE_AGGRESSION", { "DEFENCE_AGGRESSION", 50 }),
      row("DEFENCE_DEVOTION", { "DEFENCE_DEVOTION", 1 }),
      row("STRENGTH_BERSERK", { "STRENGTH_BERSERK", 76 }),
    })
    assert.are.same({
      "level 62 Necromancy and its Well of Souls talent",
      "its ability codex",
      "the Codex Ultimatus",
      "level 70 Constitution and a Mazcab ability codex",
      "level 85 Defence and the quest The World Wakes",
      "level 30 Agility for Dive",
      "level 95 Attack",
      "level 78 Necromancy and its incantation codex",
      "a Shattered Worlds reward",
      "the quest One Piercing Note",
    }, {
      u.needsFor("NECROMANCY_SPECTRAL_SCYTHE"),
      u.needsFor("STRENGTH_CHAOS_ROAR"),
      u.needsFor("MAGIC_SMOKE_TENDRILS"),
      u.needsFor("CONSTITUTION_STORM_SHARDS"),
      u.needsFor("DEFENCE_NATURAL_INSTINCT"),
      u.needsFor("ATTACK_BLADED_DIVE"),
      u.needsFor("STRENGTH_FURY"),
      u.needsFor("NECROMANCY_INVOKE_LORD_OF_BONES"),
      u.needsFor("DEFENCE_AGGRESSION"),
      u.needsFor("DEFENCE_DEVOTION"),
    })
    assert.is_nil(u.needsFor("STRENGTH_BERSERK"))
    -- The version changes with what is unlocked, not with every read.
    local version = u.version()
    u.refresh()
    assert.are.equal(version, u.version())
    function c.quest()
      return { finished = true }
    end
    u.refresh()
    assert.are_not.equal(version, u.version())
    assert.is_nil(u.needsFor("DEFENCE_DEVOTION"))
  end)

  it("says whether the player has an ability's greater form, or nil where no var says", function()
    local c = client()
    local CHAIN, SHROUD =
      ABILITY .. "MAGIC_GREATER_CHAIN_UNLOCKED", ABILITY .. "RANGED_GREATER_DEATHS_SWIFTNESS_UNLOCKED"
    c.varbits = { [CHAIN] = "COMBATV2_ABILITY_UNLOCKED", [SHROUD] = "COMBATV2_ABILITY_UNLOCKED" }
    c.vars = { [CHAIN] = 0, [SHROUD] = 1 }
    local u = unlocks.create(c)
    assert.is_nil(u.greater("MAGIC_CHAIN"))
    u.read({ row("MAGIC_CHAIN", { "MAGIC_CHAIN" }) })
    assert.are.same({ false, true }, { u.greater("MAGIC_CHAIN"), u.greater("RANGED_DEATHS_SWIFTNESS") })
    assert.is_nil(u.greater("STRENGTH_FURY"))
    assert.is_true(u.watches("COMBATV2_ABILITY_UNLOCKED"))
    c.vars[CHAIN] = 1
    u.refresh()
    assert.is_true(u.greater("MAGIC_CHAIN"))
    -- The client lacks Greater Ricochet's var, and no other character's reads stay once a var no longer reads.
    c.vars[CHAIN] = nil
    u.refresh()
    assert.are.same({}, { u.greater("RANGED_RICOCHET"), u.greater("MAGIC_CHAIN") })
  end)

  it("gives Surge or Escape one charge while its codex's var reads 0, and watches the var's base", function()
    local c = client()
    c.varbits = {
      DINO_AGILITY_DOUBLE_SURGE_UNLOCKED = "DINO_AGILITY_VARP",
      DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = "DINO_AGILITY_VARP",
    }
    c.vars = { DINO_AGILITY_DOUBLE_SURGE_UNLOCKED = 1, DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = 0 }
    local u = unlocks.create(c)
    assert.is_false(u.oneCharge("RANGED_ESCAPE"))
    u.read({ row("RANGED_ESCAPE", { "RANGED_ESCAPE" }) })
    assert.are.same({ false, true }, { u.oneCharge("MAGIC_SURGE"), u.oneCharge("RANGED_ESCAPE") })
    assert.is_true(u.watches("DINO_AGILITY_VARP"))
    c.vars.DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = 1
    u.refresh()
    assert.is_false(u.oneCharge("RANGED_ESCAPE"))
  end)
end)
