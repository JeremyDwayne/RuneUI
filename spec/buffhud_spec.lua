-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local auras = require("src/track/auras")
local buffhud = require("src/hud/buffhud")
local modules = require("src/data/modules")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

local function none()
  return {}
end

describe("buffhud", function()
  before_each(fake.reset)

  -- Edit mode outlines every element but one whose inUse is false.
  it("puts a row out of use with its module, and keeps the upkeep row for the missing buffs alone", function()
    local root = fake.component()
    local saved = settings.load(fakeStore())
    local elements, on = {}, modules.state(saved, {})
    local rows = buffhud.create(root, {
      saved = saved,
      on = on,
      wants = {},
      elements = elements,
      tooltip = view.tooltip(root),
      info = none,
      abilities = { book = { unlocked = none } },
      combat = { hidden = {}, onTarget = none },
      buffs = auras.tracker(),
      effects = { timers = none, debuffs = none },
      rules = none,
    })
    local function inUse()
      rows.update()
      local out = {}
      for _, name in ipairs({ "targetDebuffs", "playerDebuffs", "upkeepBuffs", "combatBuffs" }) do
        out[#out + 1] = elements[name].inUse
      end
      return out
    end
    assert.are.same({ true, true, true, true }, inUse())
    on.targetDebuffs, on.playerDebuffs, on.buffRows = false, false, false
    assert.are.same({ false, false, true, false }, inUse())
    on.missingBuffs = false
    assert.are.same({ false, false, false, false }, inUse())
  end)
end)
