local fake = require("spec/support/fake_ui")
local names = require("spec/support/names").id.Sprite
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local view = require("src/elements/view")

local EMBLEM, CLASSIC = names.RS3_ICON_COMBAT_MODE_REVOLUTION, names.STONEMENUSIDEICONS_0
local ON = { names.RS3_BTN_COMBAT_BAR_ADRENALINE_1, names.RS3_HUD_COMBAT_BAR_ICON_AUTOATTACK_ON }
local OFF = { names.RS3_BTN_COMBAT_BAR_ADRENALINE_0, names.RS3_HUD_COMBAT_BAR_ICON_ADRENALINE }

-- The symbols at a new install's look with changes.
local function symbols(changes)
  local element = view.combatMode(fake.component())
  element.setLook(style.look(setmetatable(changes or {}, { __index = savedappearance.defaults() })))
  return element
end

-- What element shows: each sprite with the y it is at, from the back, and the letter with its colour.
local function shown(element)
  local sprites, letter = {}, nil
  for _, c in ipairs(fake.created) do
    if fake.under(c, element.layer) and fake.shown(c) then
      if c.sprite ~= nil then
        sprites[#sprites + 1] = { c.sprite, c.y }
      end
      letter = c.content and { c.content, c.rgb } or letter
    end
  end
  return sprites, letter
end

describe("modesymbols", function()
  before_each(fake.reset)

  it("shows the game's symbol for each mode over auto retaliate's, and none for Manual", function()
    local element = symbols()
    local cases = {
      { { mode = "revolution", retaliates = true }, { { EMBLEM, 0 }, { ON[1], 25 }, { ON[2], 25 } } },
      { { mode = "classic", retaliates = false }, { { CLASSIC, 0 }, { OFF[1], 25 }, { OFF[2], 25 } } },
      { { mode = nil, retaliates = true }, { { ON[1], 0 }, { ON[2], 0 } } },
      { { mode = "revolution", retaliates = nil }, { { EMBLEM, 0 } } },
    }
    for i, case in ipairs(cases) do
      element.update(case[1], true)
      assert.are.same(case[2], (shown(element)), "case " .. i)
      assert.are.same({ 24, #case[2] == 3 and 49 or 24 }, { element.bounds.w, element.bounds.h })
    end
  end)

  it("tells Auto Revolution by S or M for its targets, in the colour of revolution's mark", function()
    local element = symbols()
    element.update({ mode = "auto", multiple = false, retaliates = true }, true)
    local sprites, letter = shown(element)
    assert.are.same({ EMBLEM, { "S", style.HIGHLIGHT_GOLD } }, { sprites[1][1], letter })
    element.update({ mode = "auto", multiple = true, retaliates = true }, true)
    assert.are.equal("M", select(2, shown(element))[1])
    element.update({ mode = "revolution", retaliates = true }, true)
    assert.is_nil(select(2, shown(element)))
    local steel = symbols({ revolutionColour = "steel" })
    steel.update({ mode = "auto", retaliates = true }, true)
    assert.are.equal(style.highlightRgb({ revolutionColour = "steel" }, "revolutionColour"), select(2, shown(steel))[2])
  end)

  it("leaves out auto retaliate always, or only while it is off, and the mode, as set", function()
    local function count(changes, retaliates)
      local element = symbols(changes)
      element.update({ mode = "revolution", retaliates = retaliates }, true)
      return #shown(element)
    end
    assert.are.same({ 3, 1 }, { count({ retaliateSymbol = "on" }, true), count({ retaliateSymbol = "on" }, false) })
    assert.are.equal(1, count({ retaliateSymbol = "never" }, true))
    assert.are.equal(2, count({ combatModeSymbol = false }, true))
  end)

  it("keeps the room of one symbol while it has none to show, and none while it is off", function()
    local element = symbols({ retaliateSymbol = "on" })
    element.update({ mode = nil, retaliates = false }, true)
    assert.are.same({ 0, 24, true }, { #shown(element), element.bounds.h, element.inUse })
    element.update({ mode = "auto", retaliates = true }, false)
    assert.are.same({ 0, 0, false }, { #shown(element), element.bounds.h, element.inUse })
  end)

  it("makes no writes while the mode stays as it is", function()
    local element = symbols()
    element.update({ mode = "auto", retaliates = true }, true)
    fake.writes = 0
    assert.is_false(element.update({ mode = "auto", retaliates = true }, true))
    assert.are.equal(0, fake.writes)
  end)
end)
