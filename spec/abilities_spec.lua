-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local abilities = require("src/hud/abilities")
local adapter = require("src/game/adapter")
local settings = require("src/settings/settings")

local ABILITY = "COMBATV2_ABILITY_"
local MELEE = "COMBATV2_ABILITIES_MELEE_ABILITY_DISPLAY_LIST"

describe("abilities", function()
  local kept = {}
  -- Has fn stand in for the adapter's read called name until the spec ends.
  local function stub(name, fn)
    kept[name] = kept[name] or adapter[name]
    adapter[name] = fn
  end

  before_each(fake.reset)
  after_each(function()
    for name, fn in pairs(kept) do
      adapter[name] = fn
    end
    kept = {}
  end)

  it("reads what the player has once the books are read, and again after an unlock, a level or a login", function()
    local game = {
      levels = { ATTACK = 99, NECROMANCY = 99 },
      vars = { [ABILITY .. "STRENGTH_CHAOS_ROAR_UNLOCKED"] = 0 },
      finished = false,
    }
    stub("abilityBook", function(enum)
      return enum ~= MELEE and { { struct = ABILITY .. "FILLER", name = "Filler", icon = 9 } }
        or {
          { struct = ABILITY .. "STRENGTH_CHAOS_ROAR", name = "Chaos Roar", icon = 1, level = 92 },
          { struct = ABILITY .. "DEFENCE_NATURAL_INSTINCT", name = "Natural Instinct", icon = 2, level = 85 },
          { struct = ABILITY .. "STRENGTH_DISMEMBER", name = "Dismember", icon = 3, level = 50 },
        }
    end)
    stub("abilityStruct", function() end)
    stub("hasCooldown", function()
      return true
    end)
    stub("weaponSpecial", function() end)
    stub("skillLevel", function(skill)
      return game.levels[skill]
    end)
    stub("varbit", function(name)
      return game.vars[name] and { base = "UNLOCKS", mask = 1 }
    end)
    stub("playerVar", function(name)
      return game.vars[name]
    end)
    stub("quest", function(name)
      return name == "WORLD_WAKES" and { finished = game.finished, base = "QUEST" } or nil
    end)

    local s = abilities.create(settings.load(fakeStore()))
    local function has()
      return { s.tracker.onBar("STRENGTH_CHAOS_ROAR", {}), s.tracker.onBar("DEFENCE_NATURAL_INSTINCT", {}) }
    end
    s.onLogin()
    for _ = 1, 20 do
      s.tick(true)
    end
    assert.are.same({ false, false }, has())
    assert.are.equal("STRENGTH_DISMEMBER", s.tracker.structOf("MELEE_DISMEMBER", 3))
    game.vars[ABILITY .. "STRENGTH_CHAOS_ROAR_UNLOCKED"] = 1
    s.tick(true)
    assert.are.same({ false, false }, has())
    s.onVar("UNLOCKS", 0, 1)
    s.tick(true)
    assert.are.same({ true, false }, has())
    game.finished = true
    s.onVar("QUEST", 0, 1)
    s.tick(true)
    assert.are.same({ true, true }, has())
    game.levels.ATTACK = 91
    fake.fire("SkillTransmit", { oldGameplayLevel = 99, newGameplayLevel = 91 })
    s.tick(true)
    assert.are.same({ false, true }, has())
    game.levels.ATTACK = 99
    s.onLogin()
    s.tick(true)
    assert.are.same({ true, true }, has())
  end)

  it("follows a prayer going on and off, and reads it again after a login", function()
    local on = 0
    stub("varbit", function(name)
      return name == "CURSE_SOULSPLIT" and { base = "PRAYERS_ON", mask = 1 } or nil
    end)
    stub("playerVar", function(name)
      return name == "CURSE_SOULSPLIT" and on or nil
    end)
    local s = abilities.create(settings.load(fakeStore()))
    local function lit()
      return s.tracker.tiles({ "CURSE_SOULSPLIT" }, {})[1].on
    end
    assert.is_false(lit())
    on = 1
    assert.is_false(lit())
    s.onVar("PRAYERS_ON", 0, 1)
    assert.is_true(lit())
    on = 0
    s.onLogin()
    assert.is_false(lit())
  end)

  it("draws the larger pictures of the prayers it knows before the books are read", function()
    stub("largeIcon", function(name)
      return "large " .. name
    end)
    local saved = settings.load(fakeStore())
    saved.learn("CURSE_SOULSPLIT", "Soul Split", 20)
    saved.learn("MAGIC_VARROCK_TELEPORT", "Varrock Teleport", 21)
    local tiles = abilities.create(saved).tracker.tiles({ "CURSE_SOULSPLIT", "MAGIC_VARROCK_TELEPORT" }, {})
    assert.are.same({ "large COMBATV2_CURSE_SOULSPLIT", nil }, { tiles[1].large, tiles[2].large })
  end)

  it("says what can be used while the global cooldown runs, and Bone Shield only while it is up", function()
    stub("offGlobal", function(struct)
      return struct == "MAGIC_SURGE"
    end)
    local shield = nil
    stub("playerVar", function(name)
      return name == "COMBATV2_BUFF_NECROMANCY_BONE_SHIELD_ABILITY_STRUCT" and shield or nil
    end)
    local s = abilities.create(settings.load(fakeStore()))
    local free, waits =
      {
        "PRAYER_PIETY",
        "CURSE_SOULSPLIT",
        "PRAYER_QUICKPRAYERS_PRESET_1",
        "ITEM_SHARK",
        "SUMMONING_BUTTON_CALL",
        "MAGIC_SURGE",
      }, { "MAGIC_WRACK", "WEAPON_BALANCE_BY_FORCE", "NECROMANCY_LESSER_BONE_SHIELD" }
    for _, key in ipairs(free) do
      assert.is_true(s.offGlobal({ key = key }), key)
    end
    for _, key in ipairs(waits) do
      assert.is_false(s.offGlobal({ key = key }), key)
    end
    shield = 48326
    assert.is_true(s.offGlobal({ key = "NECROMANCY_LESSER_BONE_SHIELD" }))
    shield = -1
    assert.is_false(s.offGlobal({ key = "NECROMANCY_LESSER_BONE_SHIELD" }))
  end)
end)
