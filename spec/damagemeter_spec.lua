-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local adapter = require("src/game/adapter")
local damagemeter = require("src/hud/damagemeter")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local templates = require("src/settings/templates")

describe("damagemeter", function()
  local reads = {}
  before_each(function()
    fake.reset()
    for _, name in ipairs({ "metricsDamage", "bossName", "preciseValues" }) do
      reads[name] = adapter[name]
    end
  end)
  after_each(function()
    for name, read in pairs(reads) do
      adapter[name] = read
    end
  end)

  it("keeps following the fight while a profile without the meter is only being tried", function()
    local saved = settings.load(fakeStore({ appearance = { meter = true } }))
    local root = fake.component()
    local function none() end
    function adapter.metricsDamage()
      return "12,345", true, true
    end
    adapter.bossName, adapter.preciseValues = none, none
    local meter = damagemeter.create(root, root, {
      saved = saved,
      store = fakeStore(),
      character = "c1",
      placeAll = none,
      refresh = none,
    })
    meter.element.setLook(style.look(saved.appearance(), nil, saved.resourceBars()))
    local drawn
    local update = meter.element.update
    function meter.element.update(appearance, model, precise)
      drawn = model
      return update(appearance, model, precise)
    end
    local function ticks(n, inCombat)
      for _ = 1, n do
        meter.tick(inCombat)
        meter.update(saved.appearance(), inCombat and "Goblin" or nil)
      end
    end
    ticks(10, true)
    ticks(15, false)
    assert.are.equal("Goblin", drawn.name)
    saved.tryTemplate(templates.START)
    ticks(1, false)
    assert.are.same({ false, true }, { saved.appearance().meter, meter.follows() })
    saved.endTrial()
    ticks(1, false)
    assert.are.equal("Goblin", drawn.name)
    -- Another profile put in use without it lets go, and turning it on again starts from no fight.
    saved.setAppearance("meter", false)
    ticks(1, false)
    assert.is_false(meter.follows())
    saved.setAppearance("meter", true)
    ticks(1, false)
    assert.is_nil(drawn)
  end)
end)
