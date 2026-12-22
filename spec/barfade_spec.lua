local barfade = require("src/game/barfade")

-- A part's state as { hidden, scale }.
local function state(part, level)
  return { barfade.state(part, level) }
end

describe("barfade.level", function()
  it("fades a bar with Fade on to its own opacity, and at full while hovered with Show on hover on", function()
    local appearance = {
      barOpacity1 = 25,
      fadeBar1 = true,
      hoverBar1 = true,
      barOpacity2 = 60,
      fadeBar2 = true,
      hoverBar2 = false,
      barOpacity3 = 40,
    }
    assert.are.same({ 25, 100, 60, 100 }, {
      barfade.level(appearance, 1, false),
      barfade.level(appearance, 1, true),
      barfade.level(appearance, 2, true),
      barfade.level(appearance, 3, false),
    })
  end)

  it("shows a bar with Show on hover on at full while any bar is hovered, once Hover shows all bars is on", function()
    local appearance = { barOpacity1 = 25, fadeBar1 = true, hoverBar1 = true, hoverAllBars = false }
    assert.are.equal(25, barfade.level(appearance, 1, false, true))
    appearance.hoverAllBars = true
    assert.are.same(
      { 100, 25 },
      { barfade.level(appearance, 1, false, true), barfade.level(appearance, 1, false, false) }
    )
    appearance.hoverBar1 = false
    assert.are.equal(25, barfade.level(appearance, 1, false, true))
  end)

  it("shows every bar at full while Fade action bars is off, keeping each bar's own settings", function()
    local appearance = { barOpacity1 = 25, fadeBar1 = true, hoverBar1 = true, fadeBars = false }
    assert.are.equal(100, barfade.level(appearance, 1, false))
    appearance.fadeBars = true
    assert.are.equal(25, barfade.level(appearance, 1, false))
  end)
end)

describe("barfade.state", function()
  it("hides the frame, flash, queue, highlight and keybind below 100, and scales the rest by the level", function()
    for _, part in ipairs({ "frame", "flash", "queue", "highlight", "keybind" }) do
      for _, level in ipairs({ 0, 5, 95 }) do
        assert.are.same({ true, 1 }, state(part, level))
      end
    end
    assert.are.same({ false, 0.05 }, state("other", 5))
    assert.are.same({ false, 0.25 }, state("prayer", 25))
  end)

  it("draws at 1% at 0, and hides the prayer glow", function()
    assert.are.same({ false, 0.01 }, state("other", 0))
    assert.are.same({ true, 1 }, state("prayer", 0))
  end)

  it("restores every part at 100", function()
    for _, part in ipairs({ "frame", "flash", "queue", "highlight", "keybind", "other" }) do
      assert.are.same({ false, 1 }, state(part, 100))
    end
  end)
end)
