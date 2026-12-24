local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local savedammo = require("src/settings/savedammo")
local view = require("src/elements/view")

local label = samples.label
local SPORE = { icon = -52299, name = "Deathspore arrows", short = "Spore", bar = "ammoStacks", count = 7, max = 12 }

local function text()
  local settings = savedammo.load(fakeStore()).ammo().text
  local element = view.ammoText(fake.component())
  element.setLook(samples.look())
  return element, settings
end

describe("ammotext", function()
  before_each(fake.reset)

  it("writes the name with its stacks as a number, or with blocks under it, writing nothing when unchanged", function()
    local element, settings = text()
    element.update(SPORE, settings, true, true)
    assert.is_not_nil(label("Deathspore arrows 7"))
    settings.stacks = "blocks"
    settings.short = true
    element.update(SPORE, settings, true, true)
    assert.is_not_nil(label("Spore"))
    assert.is_not_nil(fake.find(function(_, d)
      return d.rects ~= nil and #d.rects == 24
    end))
    fake.writes = 0
    element.update(SPORE, settings, true, true)
    assert.are.equal(0, fake.writes)
  end)

  it("keeps the edge its alignment names still as the text grows", function()
    local element, settings = text()
    local FUL = { icon = -53055, name = "Ful arrow", short = "Ful" }
    local function edges()
      local b = element.bounds
      return { b.x, b.x + b.w }
    end
    settings.align = "right"
    element.update(FUL, settings, true, true)
    local narrow = element.bounds.w
    assert.are.same({ -narrow, 0 }, edges())
    element.update(SPORE, settings, true, true)
    assert.is_true(element.bounds.w > narrow)
    assert.are.same({ -element.bounds.w, 0 }, edges())
    settings.align = "left"
    element.update(SPORE, settings, true, true)
    assert.are.same({ 0, element.bounds.w }, edges())
  end)

  it("keeps a small room before it first shows, and none while off", function()
    local element, settings = text()
    element.update(nil, settings, true, true)
    assert.are.same({ 60, 18, true }, { element.bounds.w, element.bounds.h, element.inUse })
    element.update(nil, settings, false, true)
    assert.are.same({ 0, false }, { element.bounds.w, element.inUse })
  end)

  it("writes the ammo's cooldown after its name in place of its stacks", function()
    local element, settings = text()
    local waiting = {
      icon = -52299,
      name = "Deathspore arrows",
      short = "Spore",
      bar = "ammoStacks",
      count = 0,
      max = 12,
      cooldown = "28",
    }
    element.update(waiting, settings, true, true)
    assert.is_not_nil(label("Deathspore arrows cooldown 28"))
    settings.short = true
    element.update(waiting, settings, true, true)
    assert.is_not_nil(label("Spore cooldown 28"))
    fake.writes = 0
    element.update(waiting, settings, true, true)
    assert.are.equal(0, fake.writes)
  end)

  it("puts the earned buff's name and time on a plate in the next hit highlight", function()
    local element, settings = text()
    element.update({
      icon = 1,
      name = "Icy Precision",
      short = "Icy",
      bar = "wenStacks",
      count = 10,
      max = 10,
      earned = { text = "9" },
    }, settings, true, true)
    local words = label("Icy Precision 9")
    assert.are.same({ 0x111316 }, { words.rgb })
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == 0xf2c66d and d.x == 0 and d.height == words.height
    end))
  end)

  it("takes a new alignment while it has nothing to show", function()
    local element, settings = text()
    settings.align = "left"
    element.update(nil, settings, true, true)
    settings.align = "right"
    assert.is_true(element.update(nil, settings, true, true))
    assert.are.equal(element.bounds.w, element.origin.x)
  end)
end)
