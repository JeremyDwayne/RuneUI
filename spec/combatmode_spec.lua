local combatmode = require("src/track/combatmode")

-- The model with vars, each var's value by name.
local function model(vars)
  return combatmode.model(function(name)
    return vars[name]
  end)
end

describe("combatmode", function()
  it("tells the four modes apart, Classic first, and whether the player auto retaliates once it reads", function()
    local cases = {
      { { COMBATV2_COMBAT_MODE = 0, OPTION_NODEF = 0 }, nil, true },
      { { COMBATV2_COMBAT_MODE = 0, COMBATV2_AUTO_REVOLUTION_ENABLED = 1, OPTION_NODEF = 1 }, nil, false },
      { { COMBATV2_COMBAT_MODE = 1, OPTION_NODEF = 1 }, "revolution", false },
      { { COMBATV2_COMBAT_MODE = 1, COMBATV2_AUTO_REVOLUTION_ENABLED = 1 }, "auto", nil },
      { { TOPLEVEL_V2_LEGACY_COMBAT = 1, COMBATV2_COMBAT_MODE = 1 }, "classic", nil },
    }
    for i, case in ipairs(cases) do
      local got = model(case[1])
      assert.are.same({ case[2], case[3] }, { got.mode, got.retaliates }, "case " .. i)
    end
  end)

  it("says which targets Auto Revolution is set to, and nothing for the other modes", function()
    local function multiple(auto, profile)
      return model({
        COMBATV2_COMBAT_MODE = 1,
        COMBATV2_AUTO_REVOLUTION_ENABLED = auto,
        COMBATV2_AUTO_REVOLUTION_PROFILE = profile,
      }).multiple
    end
    assert.are.same({ false, true }, { multiple(1, 0), multiple(1, 1) })
    assert.is_nil(multiple(0, 1))
  end)

  it("has Revolution press the first slots the player set, but for the kinds they left out", function()
    local revolution = model({
      COMBATV2_COMBAT_MODE = 1,
      COMBATV2_CONSERVATION_LENGTH = 9,
      COMBATV2_REVOLUTION_NO_THRESHOLDS = 1,
      COMBATV2_REVOLUTION_NO_ULTIMATES = 0,
    })
    local basic, threshold, ultimate, special = 1, 3, 4, 5
    assert.is_true(combatmode.presses(revolution, 9, basic))
    assert.is_true(combatmode.presses(revolution, 1, ultimate))
    assert.is_false(combatmode.presses(revolution, 10, basic))
    assert.is_false(combatmode.presses(revolution, 1, threshold))
    assert.is_false(combatmode.presses(revolution, 1, special))
    assert.is_false(combatmode.presses(revolution, nil, basic))
    assert.is_false(combatmode.presses(revolution, 1, nil))
  end)

  it("has Auto Revolution press all 12 slots it fills, whatever Revolution's own settings say", function()
    local auto = model({
      COMBATV2_COMBAT_MODE = 1,
      COMBATV2_AUTO_REVOLUTION_ENABLED = 1,
      COMBATV2_CONSERVATION_LENGTH = 4,
      COMBATV2_REVOLUTION_NO_THRESHOLDS = 1,
    })
    assert.is_true(combatmode.presses(auto, 12, 3))
    assert.is_false(combatmode.presses(auto, 13, 3))
  end)

  it("presses nothing in Manual or Classic", function()
    assert.is_false(combatmode.presses(model({ COMBATV2_CONSERVATION_LENGTH = 9 }), 1, 1))
    local classic = { TOPLEVEL_V2_LEGACY_COMBAT = 1, COMBATV2_COMBAT_MODE = 1, COMBATV2_CONSERVATION_LENGTH = 9 }
    assert.is_false(combatmode.presses(model(classic), 1, 1))
  end)
end)
