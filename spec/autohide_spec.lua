local autohide = require("src/settings/autohide")

-- An appearance with the Out of combat settings at mode, 30 percent, showing with a target unless withTarget
-- is false.
local function appearance(mode, withTarget)
  return { outOfCombat = mode, outOfCombatOpacity = 30, showWithTarget = withTarget ~= false }
end

describe("autohide", function()
  it("keeps the HUD at full in combat, and before that is read", function()
    for _, mode in ipairs({ "show", "fade", "hide" }) do
      assert.are.same({ false, 1 }, { autohide.state(appearance(mode), true, false, false) }, mode)
      assert.are.same({ false, 1 }, { autohide.state(appearance(mode), nil, false, false) }, mode)
    end
  end)

  it("fades the HUD to the saved opacity or hides it out of combat", function()
    assert.are.same({ false, 1 }, { autohide.state(appearance("show"), false, false, false) })
    assert.are.same({ false, 0.3 }, { autohide.state(appearance("fade"), false, false, false) })
    assert.are.same({ true, 1 }, { autohide.state(appearance("hide"), false, false, false) })
  end)

  it("shows the HUD at full out of combat while the player has a target, unless that is off", function()
    assert.are.same({ false, 1 }, { autohide.state(appearance("hide"), false, true, false) })
    assert.are.same({ false, 1 }, { autohide.state(appearance("fade"), false, true, false) })
    assert.are.same({ true, 1 }, { autohide.state(appearance("hide", false), false, true, false) })
    assert.are.same({ false, 0.3 }, { autohide.state(appearance("fade", false), false, true, false) })
  end)

  it("shows the HUD at full while the options window or edit mode is open", function()
    assert.are.same({ false, 1 }, { autohide.state(appearance("hide", false), false, false, true) })
    assert.are.same({ false, 1 }, { autohide.state(appearance("fade", false), false, false, true) })
  end)

  it("shows, fades or hides the damage meter by its own setting while the HUD is faded or hidden", function()
    local function meter(hud, mode, inCombat)
      local a = appearance(hud)
      a.meterOutOfCombat, a.meterOpacity = mode, 50
      return { autohide.meter(a, inCombat, false, false) }
    end
    for _, hud in ipairs({ "fade", "hide" }) do
      assert.are.same({ false, 1 }, meter(hud, "show", false), hud)
      assert.are.same({ false, 0.5 }, meter(hud, "fade", false), hud)
      assert.are.same({ true, 1 }, meter(hud, "hide", false), hud)
      assert.are.same({ false, 1 }, meter(hud, "hide", true), hud)
    end
    assert.are.same({ false, 1 }, meter("show", "hide", false))
  end)

  it("asks whether the player is in combat only while the setting is not Show", function()
    assert.is_false(autohide.reads(appearance("show")))
    assert.is_true(autohide.reads(appearance("fade")))
    assert.is_true(autohide.reads(appearance("hide")))
  end)
end)
