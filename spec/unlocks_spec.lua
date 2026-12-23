local unlocks = require("src/track/unlocks")

local ABILITY = "COMBATV2_ABILITY_"

-- A client where levels holds the level in each skill, varbits the base var of each unlock varbit and vars its value.
local function client()
  local c = { levels = {}, varbits = {}, vars = {} }
  function c.level(skill)
    return c.levels[skill]
  end
  function c.varbit(name)
    return c.varbits[name] and { base = c.varbits[name], mask = 1 }
  end
  function c.var(name)
    return c.vars[name]
  end
  return c
end

-- An ability book row for key, whose forms are given as { struct, level }.
local function row(key, ...)
  local structs = {}
  for i, form in ipairs({ ... }) do
    structs[i] = { struct = form[1], level = form[2] }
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
    c.vars[ABILITY .. "MAGIC_MAGMA_TEMPEST_UNLOCKED"] = 1
    u.refresh()
    assert.is_true(u.unlocked("MAGIC_MAGMA_TEMPEST"))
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
