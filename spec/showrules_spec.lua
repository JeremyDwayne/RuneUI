local showrules = require("src/track/showrules")

local function state(changes)
  local s = { style = "melee", hands = "dual", inCombat = false, hasTarget = false, configuring = false }
  for key, value in pairs(changes or {}) do
    s[key] = value
  end
  return s
end

describe("showrules", function()
  it("reads a missing or malformed rule as always showing with any weapon", function()
    for _, saved in ipairs({ false, {}, { show = "sometimes", styles = "melee", hands = 2 } }) do
      local rule = showrules.read(saved or nil)
      assert.are.same({ show = "always", hands = "any" }, rule)
      assert.is_true(showrules.anyWeapon(rule))
      assert.is_true(showrules.passes(rule, state()))
    end
  end)

  it("shows a rule only with its styles, and keeps every style ticked as no styles at all", function()
    local rule = showrules.withStyle(showrules.read(nil), "melee", false)
    assert.is_false(showrules.passes(rule, state()))
    assert.is_true(showrules.passes(rule, state({ style = "magic" })))
    assert.is_nil(showrules.withStyle(rule, "melee", true).styles)
  end)

  it("shows a rule only with its hands, a lone one-hander passing neither", function()
    local rule = showrules.with(showrules.read(nil), "hands", "two")
    assert.is_false(showrules.passes(rule, state()))
    assert.is_false(showrules.passes(rule, state({ hands = "one" })))
    assert.is_true(showrules.passes(rule, state({ hands = "two" })))
  end)

  it("hides nothing for a style, hands or combat state not known yet", function()
    local rule = showrules.read({ show = "combat", styles = { magic = true }, hands = "two" })
    assert.is_true(showrules.passes(rule, { hasTarget = false, configuring = false }))
  end)

  it("shows in combat and with a target as asked, and all but never while configuring", function()
    local shown = {}
    for _, show in ipairs(showrules.SHOWS) do
      local rule = showrules.read({ show = show.id, styles = { melee = true } })
      shown[show.id] = {
        showrules.passes(rule, state()),
        showrules.passes(rule, state({ inCombat = true })),
        showrules.passes(rule, state({ hasTarget = true })),
        showrules.passes(rule, state({ style = "magic", configuring = true })),
      }
    end
    assert.are.same({
      always = { true, true, true, true },
      combat = { false, true, false, true },
      target = { false, false, true, true },
      never = { false, false, false, false },
    }, shown)
  end)
end)
