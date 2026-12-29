local prayers = require("src/track/prayers")

-- A client where vars holds the value of each varbit, all of base var PRAYERS_ON, and reads counts how often one was
-- read. It lacks any other varbit.
local function client(vars)
  local c = { vars = vars, reads = 0 }
  function c.varbit(name)
    return c.vars[name] ~= nil and { base = "PRAYERS_ON", mask = 1 } or nil
  end
  function c.var(name)
    c.reads = c.reads + 1
    return c.vars[name]
  end
  return c
end

describe("prayers", function()
  it("says whether a prayer or a curse is on by the varbit its action bar slot is lit by", function()
    for key, name in pairs({
      CURSE_SOULSPLIT = "CURSE_SOULSPLIT",
      PRAYER_PIETY = "COMBATV2_PRAYER_PIETY",
      PRAYER_PROTECT_MISSILES = "COMBATV2_PRAYER_PROTECT_RANGE",
      CURSE_DEFLECT_MISSILES = "CURSE_DEFLECT_RANGED",
      PRAYER_ROCKSKIN = "COMBATV2_PRAYER_BOOST_DEFENCE",
      PRAYER_HAND_OF_JUDGEMENT = "COMBATV2_PRAYER_BOOST_NECROMANCY_ATTACK",
    }) do
      assert.is_true(prayers.create(client({ [name] = 1 })).on(key), key)
      assert.is_false(prayers.create(client({ [name] = 0 })).on(key), key)
    end
  end)

  it("lights quick prayers while they are on, and of their sets only the one in use", function()
    local game = client({ TOPSTAT_PRAYER_BUTTON = 1, PRAYER_QUICK_ACTIVE_PRESET = 0 })
    local p = prayers.create(game)
    local function lit()
      local out = {}
      for i, key in ipairs({ "DUMMY_STRUCT", "PRESET_0", "PRESET_1" }) do
        out[i] = p.on("PRAYER_QUICKPRAYERS_" .. key)
      end
      return out
    end
    assert.are.same({ true, true, false }, lit())
    game.vars.PRAYER_QUICK_ACTIVE_PRESET = 1
    p.onVar("PRAYERS_ON")
    assert.are.same({ true, false, true }, lit())
    game.vars.TOPSTAT_PRAYER_BUTTON = 0
    p.onVar("PRAYERS_ON")
    assert.are.same({ false, false, false }, lit())
  end)

  it("says nothing of any other key, nor of a prayer whose varbit the client lacks or cannot read yet", function()
    local game = client({ COMBATV2_PRAYER_PIETY = false })
    local p = prayers.create(game)
    local function said()
      return { piety = p.on("PRAYER_PIETY"), split = p.on("CURSE_SOULSPLIT"), surge = p.on("MAGIC_SURGE") }
    end
    function game.var() end
    assert.are.same({}, said())
    function game.var()
      return 1
    end
    assert.are.same({ piety = true }, said())
  end)

  it("reads a varbit once until its base var changes or the player logs in", function()
    local game = client({ CURSE_SOULSPLIT = 0 })
    local p = prayers.create(game)
    assert.is_false(p.onVar("PRAYERS_ON"))
    assert.are.same({ false, false, 1 }, { p.on("CURSE_SOULSPLIT"), p.on("CURSE_SOULSPLIT"), game.reads })
    game.vars.CURSE_SOULSPLIT = 1
    assert.are.same({ false, false }, { p.onVar("LASTCASTSPELL"), p.on("CURSE_SOULSPLIT") })
    assert.are.same({ true, true }, { p.onVar("PRAYERS_ON"), p.on("CURSE_SOULSPLIT") })
    game.vars.CURSE_SOULSPLIT = 0
    p.forget()
    assert.is_false(p.on("CURSE_SOULSPLIT"))
  end)
end)
