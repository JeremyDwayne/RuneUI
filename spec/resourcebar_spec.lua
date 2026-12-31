local colour = require("src/lib/colour")
local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/settings/bardefs")
local labels = require("src/settings/labels")
local resourcebar = require("src/elements/resourcebar")

local marks = samples.marks
local look = samples.look

local AMBER = bardefs.BY_NAME.resource.rgb

-- An adrenaline bar with a flat fill, so it is found by its colour, and changes to its settings.
local function adrenaline(changes)
  local bar = resourcebar.create(fake.component(), "resource")
  bar.setLook(look({ texture = "flat" }, { resource = changes }))
  return bar
end

local function filled(rgb)
  return fake.find(function(_, d)
    return d.rgb == rgb
  end)
end

describe("resourcebar", function()
  before_each(fake.reset)

  it("draws each marker as a faint line across the bar, dark once the fill reaches it", function()
    local bar = adrenaline()
    bar.show({ fill = 0.6, text = "60%", markers = { { at = 0.5 }, { at = 1 } } })
    assert.are.same({ 1, 1 }, marks(bar, 12))
    bar.show({ fill = 1, text = "100%", markers = { { at = 0.5 }, { at = 1 } } })
    assert.are.same({ 1, 1 }, marks(bar, 12), "the fill has yet to move")
    bar.ease(1)
    assert.are.same({ 2, 0 }, marks(bar, 12))
    fake.writes = 0
    bar.ease(0.02)
    assert.are.equal(0, fake.writes)
  end)

  it("resizes, placing its markers across the new width", function()
    local bar = adrenaline()
    bar.show({ fill = 0.4, text = "40%", markers = { { at = 0.5 }, { at = 1 } } })
    assert.is_true(bar.setLook(look(nil, { resource = { width = 402, height = 30 } })))
    assert.are.same({ 402, 402, 30 }, { bar.layer.width - 2 * bar.origin.x, bar.bounds.w, bar.bounds.h })
    local xs = {}
    for _, c in ipairs(fake.created) do
      if fake.under(c, bar.layer) and c.width == 1 and c.height == 28 then
        xs[#xs + 1] = c.x
      end
    end
    assert.are.same({ 201, 400 }, xs)
  end)

  it("changes colour at or above the percent chosen, and below it", function()
    local bar = adrenaline({ changeWhen = "above", changeAt = 60, changeColour = 0x123456 })
    bar.show({ fill = 0.59, text = "59%" })
    assert.are.same({ true, false }, { filled(AMBER) ~= nil, filled(0x123456) ~= nil })
    bar.show({ fill = 0.6, text = "60%" })
    bar.ease(1)
    assert.are.same({ false, true }, { filled(AMBER) ~= nil, filled(0x123456) ~= nil })
    local below = { changeWhen = "below", changeAt = 60, changeColour = 0x123456 }
    bar.setLook(look({ texture = "flat" }, { resource = below }))
    assert.are.same({ true, false }, { filled(AMBER) ~= nil, filled(0x123456) ~= nil })
  end)

  it("takes Auto's dark text only while the fill is under it, wherever it was moved", function()
    local bar = resourcebar.create(fake.component(), "resource")
    local function rgbAt(x, fill)
      local value = labels.with(look().bars.resource.labels.value, "x", x)
      bar.setLook(look({ texture = "flat", textColour = "auto" }, { resource = { labels = { value = value } } }))
      bar.show({ fill = fill, text = "50%", markers = {} })
      bar.ease(1)
      return samples.label("50%").rgb
    end
    local light = rgbAt(0, 0.1)
    assert.are.same({ colour.DARK_TEXT, light }, { rgbAt(-60, 0.5), rgbAt(60, 0.5) })
  end)

  it("takes Auto's light text once a dark texture darkens the fill, and dark text under a faint one", function()
    local bar = resourcebar.create(fake.component(), "resource")
    local function rgbUnder(strength)
      bar.setLook(look({ textColour = "auto", barTexture = "water", barTextureStrength = strength }))
      bar.show({ fill = 1, text = "100%", markers = {} })
      return samples.label("100%").rgb
    end
    assert.are.equal(colour.DARK_TEXT, rgbUnder(10))
    assert.are_not.equal(colour.DARK_TEXT, rgbUnder(100))
  end)

  it("draws adrenaline's percent at 11 pt across the bar, a pixel low to sit in the middle of its fill", function()
    local bar = resourcebar.create(fake.component(), "resource")
    bar.setLook(look())
    bar.show({ fill = 0.5, text = "50%", markers = {} })
    local label = samples.label("50%")
    assert.are.same(
      { 0, 1, 278, 14, ui.AlignMode.CENTRE, "NOTOSANS_BOLD_11" },
      { label.x - bar.origin.x, label.y - bar.origin.y, label.width, label.height, label.alignHorizontal, label.font }
    )
  end)

  it("hides its text when turned off", function()
    local bar = adrenaline({ labels = samples.barLabels("resource", { value = { on = false } }) })
    bar.show({ fill = 0.5, text = "50%" })
    assert.is_nil(samples.label("50%"))
  end)

  it("places its text as its label says, and darkens it once the fill passes where the text ends", function()
    local moved = samples.barLabels("resource", { value = { place = 4 } })
    local bar = adrenaline({ labels = moved, colour = 0xffea00 })
    bar.show({ fill = 0.1, text = "50%" })
    local text = samples.label("50%")
    assert.are.same(
      { 4, 1, 270, 14, ui.AlignMode.TOPLEFT },
      { text.x - bar.origin.x, text.y - bar.origin.y, text.width, text.height, text.alignHorizontal }
    )
    assert.are.equal(0xffffff, text.rgb)
    fake.reset()
    bar = adrenaline({ labels = moved, colour = 0xffea00 })
    bar.show({ fill = 0.2, text = "50%" })
    assert.are.equal(colour.DARK_TEXT, samples.label("50%").rgb)
  end)

  it("keeps its place hidden or gives it up, and jumps to its fill when it shows again", function()
    local bar = adrenaline()
    bar.show({ fill = 0.5, text = "50%" })
    local width = filled(AMBER).width
    assert.is_false(bar.conceal(true))
    assert.are.same({ true, 278, 14 }, { bar.layer.hidden, bar.bounds.w, bar.bounds.h })
    assert.is_true(bar.conceal(false))
    assert.are.same({ 0, 0 }, { bar.bounds.w, bar.bounds.h })
    assert.is_true(bar.show({ fill = 1, text = "100%" }))
    assert.are.equal(2 * width, filled(AMBER).width)
    fake.writes = 0
    assert.is_false(bar.show({ fill = 1, text = "100%" }))
    assert.are.equal(0, fake.writes)
  end)
end)
