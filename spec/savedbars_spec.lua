local fakeStore = require("spec/support/fake_store")
local bardefs = require("src/bardefs")
local savedbars = require("src/savedbars")

describe("savedbars", function()
  it("starts every bar on but the ammo stacks, at its defaults, and keeps what is set", function()
    local store = fakeStore()
    local s = savedbars.load(store)
    for _, def in ipairs(bardefs.BARS) do
      assert.are.same(bardefs.defaults(def.name), s.bars()[def.name])
      assert.are.equal(def.name ~= "ammoStacks", s.bars()[def.name].on)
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
    s.setBar("globalbar", "text", true)
    s.setBar("resource", "rule", { show = "never" })
    local bars = s.bars()
    assert.are.same({ 14, 5, "blocks" }, { bars.castbar.height, bars.souls.changeAt, bars.souls.shape })
    assert.are.same({ nil, "always" }, { bars.globalbar.text, bars.resource.rule.show })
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
    s.previewBar("resource", "colour", 0x111111)
    assert.are.equal(0x111111, s.bars().resource.colour)
    assert.are.equal("default", savedbars.load(store).bars().resource.colour)
    s.setBar("resource", "colour", 0x111111)
    assert.are.equal(0x111111, savedbars.load(store).bars().resource.colour)
    s.setBar("souls", "height", 20)
    s.resetBar("resource")
    assert.are.same({ "default", 20 }, { s.bars().resource.colour, s.bars().souls.height })
  end)
end)
