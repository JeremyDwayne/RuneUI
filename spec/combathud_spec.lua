-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local auras = require("src/track/auras")
local combathud = require("src/hud/combathud")
local cooldowns = require("src/track/cooldowns")
local settings = require("src/settings/settings")
local targeteffects = require("src/track/targeteffects")
local view = require("src/elements/view")

local function none()
  return {}
end
local function zero()
  return 0
end

describe("combathud", function()
  before_each(fake.reset)

  -- What the upkeep buffs hang from depends on the player frame, which keeps its bounds while hidden.
  it("asks for the HUD to be placed again as the player frame goes off or on, and not on a steady tick", function()
    local root = fake.component()
    local saved = settings.load(fakeStore())
    local tooltip = view.tooltip(root)
    local elements = {
      player = view.playerFrame(root),
      target = view.targetFrame(root),
      ammoIcon = view.ammoIcon(root),
      ammoText = view.ammoText(root),
    }
    for name, bar in pairs(view.resourceBars(root)) do
      elements[name] = bar
    end
    elements.stacks = view.stackGroup(root, saved.groupedStacks)
    local on = { playerFrame = true }
    local combat = combathud.create(root, {
      saved = saved,
      on = on,
      wants = {},
      elements = elements,
      tooltip = tooltip,
      abilities = {
        tracker = cooldowns.tracker(none),
        book = { version = zero, lockVersion = zero, available = zero, unlocked = zero },
      },
      buffs = auras.tracker(),
      effects = targeteffects.tracker(function() end),
      state = {},
      rules = none,
      adopt = function(element)
        return element
      end,
      look = none,
    })
    local function moved()
      return (select(3, combat.update())) == true
    end
    moved()
    local out = { moved() }
    on.playerFrame = false
    out[2], out[3] = moved(), moved()
    on.playerFrame = true
    out[4], out[5] = moved(), moved()
    assert.are.same({ false, true, false, true, false }, out)
  end)
end)
