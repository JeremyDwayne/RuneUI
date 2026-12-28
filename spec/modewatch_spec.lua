local adapter = require("src/game/adapter")
local modewatch = require("src/hud/modewatch")

describe("modewatch", function()
  local kept = { playerVar = adapter.playerVar, abilityKind = adapter.abilityKind }
  local vars, drawn, watch

  before_each(function()
    vars, drawn = { COMBATV2_COMBAT_MODE = 0, COMBATV2_CONSERVATION_LENGTH = 9 }, nil
    function adapter.playerVar(name)
      return vars[name]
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

  it("draws the mode as it reads now, with no change of a var to go by, and auto retaliate from login on", function()
    watch.update()
    assert.are.same({}, { drawn.mode, drawn.retaliates })
    vars.COMBATV2_COMBAT_MODE, vars.OPTION_NODEF = 1, 1
    watch.update()
    assert.are.same({ "revolution", false }, { drawn.mode, drawn.retaliates })
    vars.OPTION_NODEF = 0
    watch.update()
    assert.is_true(drawn.retaliates)
  end)

  it("gives the slot revolution presses an ability from, and nil for what the player presses", function()
    local wrack, surge = { key = "MAGIC_WRACK", main = 3 }, { key = "MAGIC_SURGE", main = 4 }
    assert.is_nil(watch.slotOf(wrack))
    vars.COMBATV2_COMBAT_MODE = 1
    watch.update()
    assert.are.equal(3, watch.slotOf(wrack))
    assert.is_nil(watch.slotOf(surge))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK", main = 10 }))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK" }))
    assert.is_nil(watch.slotOf({ key = "MAGIC_WRACK", main = 3, item = 4151 }))
  end)
end)
