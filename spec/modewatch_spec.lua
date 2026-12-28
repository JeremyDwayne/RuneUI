local adapter = require("src/game/adapter")
local modewatch = require("src/hud/modewatch")

local BITS = { base = "COMBATV2_SETTINGS", mask = 0x6 }

describe("modewatch", function()
  local kept = { playerVar = adapter.playerVar, varbit = adapter.varbit, abilityKind = adapter.abilityKind }
  local vars, reads, drawn, watch

  before_each(function()
    vars, reads, drawn = { OPTION_NODEF = 0, COMBATV2_COMBAT_MODE = 0, COMBATV2_CONSERVATION_LENGTH = 9 }, 0, nil
    function adapter.playerVar(name)
      reads = reads + 1
      return vars[name]
    end
    function adapter.varbit(name)
      return name == "COMBATV2_COMBAT_MODE" and BITS or nil
    end
    function adapter.abilityKind(struct)
      return ({ MAGIC_WRACK = 1, MAGIC_SURGE = nil })[struct]
    end
    local symbols = {}
    function symbols.update(model, on)
      drawn = on and model or nil
    end
    watch = modewatch.create({
      on = { combatMode = true },
      elements = { combatMode = symbols },
      tracker = {
        structOf = function(key)
          return key
        end,
      },
    })
  end)

  after_each(function()
    for name, read in pairs(kept) do
      adapter[name] = read
    end
  end)

  it("reads the mode when a var that holds it changes, and never on a steady tick", function()
    reads = 0
    watch.update(true)
    assert.are.same({ 0, nil }, { reads, drawn.mode })
    -- Another setting kept in the same var.
    assert.is_false(watch.onVar("COMBATV2_SETTINGS", 0, 0x8))
    assert.is_true(watch.onVar("COMBATV2_SETTINGS", 0x8, 0xa))
    vars.COMBATV2_COMBAT_MODE = 1
    watch.update(true)
    assert.are.equal("revolution", drawn.mode)
    watch.update(true)
    reads = 0
    watch.update(true)
    assert.are.equal(0, reads)
    assert.is_true(watch.onVar("OPTION_NODEF", 0, 1))
    assert.is_false(watch.onVar("COMBATV2_TARGET_EFFECTS", 0, 1))
  end)

  it("reads a varbit again on the server tick after the one its var changed in, as it can lag that", function()
    watch.onVar("COMBATV2_SETTINGS", 0, 2)
    watch.update(false)
    watch.update(true)
    assert.is_nil(drawn.mode)
    vars.COMBATV2_COMBAT_MODE = 1
    watch.update(true)
    assert.are.equal("revolution", drawn.mode)
  end)

  it("reads another character's mode after a login, whatever changes the client sends", function()
    vars.COMBATV2_COMBAT_MODE = 1
    watch.update(true)
    assert.is_nil(drawn.mode)
    watch.refresh()
    watch.update(true)
    assert.are.equal("revolution", drawn.mode)
  end)

  it("reads on each tick until login, when the client first has the vars", function()
    vars.OPTION_NODEF = nil
    watch.onVar("OPTION_NODEF", 0, 1)
    watch.update(true)
    assert.is_nil(drawn.retaliates)
    vars.OPTION_NODEF = 1
    watch.update(true)
    assert.is_false(drawn.retaliates)
  end)

  it("gives the slot revolution presses an ability from, and nil for what the player presses", function()
    local wrack, surge = { key = "MAGIC_WRACK", main = 3 }, { key = "MAGIC_SURGE", main = 4 }
    assert.is_nil(watch.slotOf(wrack))
    vars.COMBATV2_COMBAT_MODE = 1
    watch.onVar("COMBATV2_SETTINGS", 0, 2)
    watch.update(true)
    assert.are.equal(3, watch.slotOf(wrack))
    assert.is_nil(watch.slotOf(surge))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK", main = 10 }))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK" }))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK", main = 3, item = 4151 }))
  end)
end)
