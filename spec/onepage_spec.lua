-- What a single page of the options window does and the others do not.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")

describe("one page of the options", function()
  local docked

  before_each(function()
    fake.reset()
    docked = false
  end)

  -- Options with the window open on the page called id.
  local function open(id, changes)
    changes = changes or {}
    changes.targetDocked = function()
      return docked
    end
    local r = rig.create(changes)
    r.window.open(id)
    rig.frame()
    return r, r.saved
  end

  it("gives a window a style of its own from + Add window, and takes it away with its mark", function()
    local _, saved = open("windows")
    saved.setAppearance("windowOpacity", 70)
    rig.press("All windows")
    rig.press("+ Add window")
    rig.press("Add")
    rig.escape()
    assert.is_true(rig.shows("Public chat", "Frame colour", "Background colour", "Background opacity", "70"))
    assert.are.same({ true, false }, { rig.shows("Inherit (All)"), rig.shows("Frame brightness") })
    local function own()
      return saved.windowStyles().CHAT_WINDOW
    end
    rig.press("Inherit opacity from All")
    assert.are.equal(70, own().windowOpacity)
    rig.press("Inherit opacity from All")
    assert.are.equal("hud", own().windowOpacity)
    saved.setWindowStyle("CHAT_WINDOW", "windowFrameColour", "blue")
    rig.press("Public chat", 2)
    rig.press("Public chat", 3)
    assert.is_true(rig.shows("Frame brightness"))
    -- The sample window over it has the name in its title too.
    rig.press("Public chat", 2)
    rig.mark("Public chat", 1)
    assert.is_nil(own())
    assert.is_true(rig.shows("All windows", "Frame colour"))
  end)

  it("leaves out the background colour of a window whose rows cover its background, and does not preview it", function()
    local _, saved = open("windows")
    saved.setAppearance("windowBackgroundColour", 0x123456)
    saved.addWindow("TELEMETRY_WINDOW")
    local function previewed()
      return fake.find(function(_, d)
        return d.fill and d.rgb == 0x123456 and d.width > 200
      end) ~= nil
    end
    rig.press("All windows")
    rig.press("Metrics")
    assert.are.same(
      { true, false },
      { rig.shows("Frame colour", "Background opacity"), rig.shows("Background colour") }
    )
    assert.is_false(previewed())
    -- The sample window over it has the name in its title too.
    rig.press("Metrics", 2)
    rig.press("All windows")
    assert.is_true(previewed())
  end)

  it("goes back to all windows when the window it shows is taken off in Add a window", function()
    local _, saved = open("windows")
    rig.press("All windows")
    rig.press("+ Add window")
    rig.press("Add")
    rig.press("Added")
    rig.escape()
    assert.are.same({}, saved.windowStyles())
    assert.is_true(rig.shows("All windows", "Frame colour"))
  end)

  it("says how to dock the game's target panel, or to move it off the target once it is", function()
    local r = open("plates")
    local function says(words)
      return fake.find(function(_, d)
        return d.content and d.content:find(words, 1, true) == 1
      end) ~= nil
    end
    assert.are.same({ true, true }, { rig.shows("Undocked"), says("To put it over your target") })
    docked = true
    r.window.checkPage()
    rig.frame()
    assert.are.same({ true, true }, { rig.shows("Docked"), says("To move it off your target") })
  end)

  it("says nothing of docking the panel while the nameplate is off, as its padlock hides with it", function()
    local _, saved = open("plates")
    assert.is_true(rig.shows("Undocked"))
    saved.setAppearance("targetPlate", false)
    rig.press("Enemies")
    rig.press("Target")
    assert.are.same({ true, false }, { rig.shows("Hide game target panel"), rig.shows("Undocked") })
  end)

  it("keeps the target's nameplate showing with the target's frame off, but not over the game's own panel", function()
    local _, saved = open("plates", {
      state = function()
        return { hasTarget = true }
      end,
    })
    -- Whether the page says the nameplate shows, or that the game's panel does, with the setting called field off.
    local function says(field)
      saved.setAppearance(field, false)
      rig.press("Enemies")
      rig.press("Target")
      return rig.shows("Showing"), rig.shows("Hidden: the game's target panel shows")
    end
    assert.are.same({ true, false }, { says("targetFrame") })
    assert.are.same({ true, false }, { says("unitFrames") })
    assert.are.same({ false, true }, { says("hideTargetPanel") })
  end)

  it("opens the fight history on its list, not on a fight", function()
    local given = nil
    open("meter", {
      history = function(...)
        given = select("#", ...)
      end,
    })
    rig.press("Fight history")
    assert.are.equal(0, given)
  end)

  it("counts the enemies hidden by a right click, and shows them all again", function()
    local r, saved = open("plates")
    saved.setNpcHidden("Goblin", true)
    saved.setNpcHidden("Cow", true)
    r.window.checkPage()
    rig.press("Enemies")
    rig.press("Show 2 hidden")
    assert.are.equal(0, saved.hiddenNpcCount())
    assert.is_false(rig.shows("Hidden enemies"))
  end)

  it("lists the stack bars by combat style, and one for an item only once the player has worn it", function()
    local _, saved = open("bars")
    rig.press("Stack bars")
    rig.press("Residual souls")
    assert.are.same({ true, false }, { rig.shows("Necromancy", "Ranged", "Melee"), rig.shows("Magic") })
    rig.escape()
    saved.seeBar("corruption")
    rig.press("Residual souls")
    assert.is_true(rig.shows("Magic", "Essence Corruption"))
  end)

  it("shows a bar as wide as it draws, and keeps a width set there as its own", function()
    local r, saved = open("bars")
    saved.setMatch("castbar", "resource")
    rig.press("Cast bar")
    local drawn = r.deps.elements.castbar.width()
    fake.press("+")
    assert.are.same({ false, drawn + 1 }, { saved.matchOf("castbar"), saved.resourceBars().castbar.width })
  end)

  it("leaves what debuffs follow as timer bars alone as their icons get another size", function()
    local _, saved = open("buffs")
    rig.press("Debuffs")
    local before = saved.appearance().playerDebuffsIcon
    rig.press("+", 2)
    assert.are_not.equal(before, saved.appearance().playerDebuffsIcon)
    saved.setBuffTimer("playerDebuffs", "show", "bars")
    assert.are.equal("anchor", saved.matchOf("playerDebuffs"))
  end)
end)
