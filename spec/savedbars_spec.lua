local fakeStore = require("spec/support/fake_store")
local bardefs = require("src/settings/bardefs")
local savedbars = require("src/settings/savedbars")

describe("savedbars", function()
  it("starts every bar on but the ammo ones, at its defaults, and keeps what is set", function()
    local store = fakeStore()
    local s = savedbars.load(store)
    for _, def in ipairs(bardefs.BARS) do
      assert.are.same(bardefs.defaults(def.name), s.bars()[def.name])
      assert.are.equal(not def.ammo, s.bars()[def.name].on)
    end
    local version = s.barsVersion()
    s.setBar("necrosis", "on", false)
    s.setBar("necrosis", "colour", 0x123456)
    s.setBar("necrosis", "rule", { show = "combat", hands = "dual" })
    assert.are_not.equal(version, s.barsVersion())
    local necrosis = savedbars.load(store).bars().necrosis
    assert.are.same({ false, 0x123456, "combat", "dual" }, {
      necrosis.on,
      necrosis.colour,
      necrosis.rule.show,
      necrosis.rule.hands,
    })
  end)

  it("clamps a number to its bar's range and refuses a value or setting the bar does not have", function()
    local s = savedbars.load(fakeStore())
    s.setBar("castbar", "height", 2)
    s.setBar("souls", "changeAt", 12)
    s.setBar("souls", "shape", "circle")
    s.setBar("globalbar", "texture", "flat")
    s.setBar("resource", "rule", { show = "never" })
    local bars = s.bars()
    assert.are.same({ 14, 5, "blocks" }, { bars.castbar.height, bars.souls.changeAt, bars.souls.shape })
    assert.are.same({ nil, "always" }, { bars.globalbar.texture, bars.resource.rule.show })
  end)

  it("reads malformed saved settings as defaults", function()
    local s = savedbars.load(fakeStore({
      resourceBars = { resource = { width = "wide", height = 26.0, colour = "teal", rule = 4 }, souls = 7, bogus = {} },
    }))
    local resource = bardefs.defaults("resource")
    resource.height = 26
    assert.are.same(resource, s.bars().resource)
    assert.are.same(bardefs.defaults("souls"), s.bars().souls)
    assert.is_nil(s.bars().bogus)
  end)

  it("previews a value without saving it, and resets one bar alone", function()
    local store = fakeStore()
    local s = savedbars.load(store)
    s.setBar("resource", "colour", 0x111111, true)
    assert.are.equal(0x111111, s.bars().resource.colour)
    assert.are.equal("default", savedbars.load(store).bars().resource.colour)
    s.setBar("resource", "colour", 0x111111)
    assert.are.equal(0x111111, savedbars.load(store).bars().resource.colour)
    s.setBar("souls", "height", 20)
    s.resetBar("resource")
    assert.are.same({ "default", 20 }, { s.bars().resource.colour, s.bars().souls.height })
  end)

  it("starts a bar's labels at the text and size an earlier save gave it", function()
    local s = savedbars.load(fakeStore({
      resourceBars = {
        resource = { text = false, textSize = 15 },
        souls = { text = true },
        castbar = { textSize = 12, labels = { time = { size = 16 } } },
      },
    }))
    local bars = s.bars()
    assert.are.same({ false, 15, true, "hud", 12, 16 }, {
      bars.resource.labels.value.on,
      bars.resource.labels.value.size,
      bars.souls.labels.value.on,
      bars.souls.labels.value.size,
      bars.castbar.labels.name.size,
      bars.castbar.labels.time.size,
    })
  end)

  it("saves a bar's label, shows a previewed one unsaved, and puts its labels back", function()
    local store = fakeStore()
    local s = savedbars.load(store)
    assert.is_true(s.setBarLabel("castbar", "time", "colour", 0x123456, true))
    assert.are.equal(0, store.writes)
    assert.is_true(s.setBarLabel("castbar", "time", "colour", 0x123456))
    assert.is_false(s.setBarLabel("globalbar", "value", "on", false))
    assert.are.equal(0x123456, savedbars.load(store).bars().castbar.labels.time.colour)
    s.resetBarLabels("castbar")
    assert.are.equal("hud", s.bars().castbar.labels.time.colour)
  end)
end)
