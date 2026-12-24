local fakeStore = require("spec/support/fake_store")
local bardefs = require("src/settings/bardefs")
local savedresourcebars = require("src/settings/savedresourcebars")

describe("savedresourcebars", function()
  it("starts every bar on but the ammo ones, at its defaults, and keeps what is set", function()
    local store = fakeStore()
    local s = savedresourcebars.load(store)
    for _, def in ipairs(bardefs.BARS) do
      assert.are.same(bardefs.defaults(def.name), s.resourceBars()[def.name])
      assert.are.equal(not def.ammo, s.resourceBars()[def.name].on)
    end
    local version = s.resourceBarsVersion()
    s.setResourceBar("necrosis", "on", false)
    s.setResourceBar("necrosis", "colour", 0x123456)
    s.setResourceBar("necrosis", "rule", { show = "combat", hands = "dual" })
    assert.are_not.equal(version, s.resourceBarsVersion())
    local necrosis = savedresourcebars.load(store).resourceBars().necrosis
    assert.are.same({ false, 0x123456, "combat", "dual" }, {
      necrosis.on,
      necrosis.colour,
      necrosis.rule.show,
      necrosis.rule.hands,
    })
  end)

  it("clamps a number to its bar's range and refuses a value or setting the bar does not have", function()
    local s = savedresourcebars.load(fakeStore())
    s.setResourceBar("castbar", "height", 2)
    s.setResourceBar("souls", "changeAt", 12)
    s.setResourceBar("souls", "shape", "circle")
    s.setResourceBar("globalbar", "texture", "flat")
    s.setResourceBar("resource", "rule", { show = "never" })
    local bars = s.resourceBars()
    assert.are.same({ 14, 5, "blocks" }, { bars.castbar.height, bars.souls.changeAt, bars.souls.shape })
    assert.are.same({ nil, "always" }, { bars.globalbar.texture, bars.resource.rule.show })
  end)

  it("reads malformed saved settings as defaults", function()
    local s = savedresourcebars.load(fakeStore({
      resourceBars = { resource = { width = "wide", height = 26.0, colour = "teal", rule = 4 }, souls = 7, bogus = {} },
    }))
    local resource = bardefs.defaults("resource")
    resource.height = 26
    assert.are.same(resource, s.resourceBars().resource)
    assert.are.same(bardefs.defaults("souls"), s.resourceBars().souls)
    assert.is_nil(s.resourceBars().bogus)
  end)

  it("previews a value without saving it", function()
    local store = fakeStore()
    local s = savedresourcebars.load(store)
    s.setResourceBar("resource", "colour", 0x111111, true)
    assert.are.equal(0x111111, s.resourceBars().resource.colour)
    assert.are.equal("default", savedresourcebars.load(store).resourceBars().resource.colour)
    s.setResourceBar("resource", "colour", 0x111111)
    assert.are.equal(0x111111, savedresourcebars.load(store).resourceBars().resource.colour)
  end)

  it("starts a bar's labels at the text and size an earlier save gave it", function()
    local s = savedresourcebars.load(fakeStore({
      resourceBars = {
        resource = { text = false, textSize = 15 },
        souls = { text = true },
        castbar = { textSize = 12, labels = { time = { size = 16 } } },
      },
    }))
    local bars = s.resourceBars()
    assert.are.same({ false, 15, true, "hud", 12, 16 }, {
      bars.resource.labels.value.on,
      bars.resource.labels.value.size,
      bars.souls.labels.value.on,
      bars.souls.labels.value.size,
      bars.castbar.labels.name.size,
      bars.castbar.labels.time.size,
    })
  end)

  it("saves a bar's label, and shows a previewed one unsaved", function()
    local store = fakeStore()
    local s = savedresourcebars.load(store)
    assert.is_true(s.setResourceBarLabel("castbar", "time", "colour", 0x123456, true))
    assert.are.equal(0, store.writes)
    assert.is_true(s.setResourceBarLabel("castbar", "time", "colour", 0x123456))
    assert.is_false(s.setResourceBarLabel("globalbar", "value", "on", false))
    assert.are.equal(0x123456, savedresourcebars.load(store).resourceBars().castbar.labels.time.colour)
  end)
end)
