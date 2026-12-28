local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/settings/bardefs")
local castbar = require("src/elements/castbar")
local draw = require("src/ui/draw")
local style = require("src/settings/style")

local asphyxiate = samples.asphyxiate
local marks = samples.marks
local look = samples.look
local label = samples.label
local BLUE = bardefs.BY_NAME.castbar.rgb

-- A cast bar 18 tall with flat fills coloured by each channel's combat style, so a fill is found by its colour.
local function castBar()
  local bar = castbar.create(fake.component())
  bar.setLook(look({ texture = "flat" }, { castbar = { height = 18, colour = "style" } }))
  return bar
end

describe("castbar", function()
  before_each(fake.reset)

  it("shows the channel's name and length, hides between channels, and makes no writes when steady", function()
    local bar = castBar()
    bar.update(asphyxiate())
    assert.is_not_nil(label("Asphyxiate"))
    assert.is_not_nil(label("4.2s"))
    fake.writes = 0
    bar.update(asphyxiate())
    assert.are.equal(0, fake.writes)
    bar.update(nil)
    assert.is_true(bar.layer.hidden)
    fake.writes = 0
    bar.update(nil)
    assert.are.equal(0, fake.writes)
    assert.are.same({ x = 0, y = 0, w = 278, h = 18 }, bar.bounds)
  end)

  it("places, aligns and colours its name and time as their labels say, in its own font", function()
    local bar = castbar.create(fake.component())
    local own =
      samples.barLabels("castbar", { name = { place = 6, x = -80, colour = "yellow" }, time = { on = false } })
    bar.setLook(look({}, { castbar = { height = 18, font = "cinzel", labels = own } }))
    bar.update(asphyxiate())
    local name = label("Asphyxiate")
    assert.are.same({ 9, 1, 183, 16, ui.AlignMode.BOTTOMRIGHT, "CINZEL_13PT_BOLD", 0xffea00 }, {
      name.x - bar.origin.x,
      name.y - bar.origin.y,
      name.width,
      name.height,
      name.alignHorizontal,
      name.font,
      name.rgb,
    })
    assert.is_nil(label("4.2s"))
  end)

  it("fills each step up to the next tick, steps its time with the ticks as the game does, and ends at 0", function()
    local bar = castBar()
    bar.update(asphyxiate())
    local fill = fake.find(function(_, d)
      return d.rgb == BLUE
    end)
    local width = fill.width
    bar.step(0.3)
    bar.update(asphyxiate())
    assert.is_not_nil(label("4.2s"))
    assert.is_true(fill.width < width, "a channel empties")
    bar.update(asphyxiate(nil, 5))
    assert.is_not_nil(label("3s"))
    bar.step(5)
    assert.is_false(bar.layer.hidden)
    bar.update(asphyxiate(nil, 1))
    bar.step(0.7)
    assert.is_true(bar.layer.hidden)
    bar.update(asphyxiate())
    assert.is_true(bar.layer.hidden)
    bar.update(asphyxiate(227280))
    assert.is_false(bar.layer.hidden)
  end)

  it("fills from left to right for an ability that casts at its end, with each hit's mark that way round", function()
    local bar = castBar()
    local function snipe(ticksLeft)
      local model = asphyxiate(nil, ticksLeft)
      model.isCast = true
      return model
    end
    bar.update(snipe())
    local fill = fake.find(function(_, d)
      return d.rgb == BLUE
    end)
    local width = fill.width
    assert.are.same({ 0, 3 }, marks(bar))
    bar.update(snipe(5))
    assert.is_true(fill.width > width)
    assert.are.same({ 1, 2 }, marks(bar))
  end)

  it("shows Cancelled for a cancelled channel, then fades the bar out and hides it", function()
    local bar = castBar()
    bar.update(asphyxiate())
    local name = label("Asphyxiate")
    bar.update({ start = 227269, cancelled = true })
    assert.is_not_nil(label("Cancelled"))
    assert.are.same({ 0, 0 }, marks(bar))
    bar.update(nil)
    bar.step(0.6)
    assert.are.same({ false, 1 }, { bar.layer.hidden, name.alpha or 1 })
    bar.step(0.2)
    assert.is_true(name.alpha > 0 and name.alpha < 1)
    bar.step(0.3)
    assert.is_true(bar.layer.hidden)
    bar.update(asphyxiate())
    assert.is_true(bar.layer.hidden)
    bar.update(asphyxiate(227280))
    assert.are.same({ false, 1 }, { bar.layer.hidden, name.alpha })
  end)

  it("colours the fill by the channel's combat style, and blue when it has none", function()
    local bar = castBar()
    local model = asphyxiate()
    model.style = "necromancy"
    bar.update(model)
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == style.STYLE_COLOURS.necromancy
    end))
    bar.update(asphyxiate(227280))
    assert.is_nil(fake.find(function(_, d)
      return d.rgb == style.STYLE_COLOURS.necromancy
    end))
    assert.is_not_nil(fake.find(function(_, d)
      return d.rgb == BLUE
    end))
  end)

  it("fills in a chosen colour over its ability's colour, and back", function()
    local bar = castBar()
    bar.update(asphyxiate())
    local function filled(rgb)
      return fake.find(function(c, d)
        return fake.under(c, bar.layer) and d.rgb == rgb
      end) ~= nil
    end
    assert.is_true(filled(BLUE))
    bar.setLook(look({ texture = "flat" }, { castbar = { colour = 0x123456 } }))
    assert.are.same({ true, false }, { filled(0x123456), filled(BLUE) })
    bar.setLook(look({ texture = "flat" }, { castbar = { colour = "style" } }))
    assert.is_true(filled(BLUE))
  end)

  it("keeps a spark at the fill's edge whose glow flashes on each server tick", function()
    local bar = castBar()
    bar.update(asphyxiate())
    bar.step(0.3)
    local core = fake.find(function(_, d)
      return d.rgb == draw.COLOURS.highlight and d.width == 2 and d.height == 16
    end)
    local x = core.parent.x
    bar.step(0.2)
    assert.is_true(core.parent.x < x)
    local function glow(alpha)
      return fake.find(function(_, d)
        return d.width == 1 and d.height == 16 and d.alpha == alpha
      end)
    end
    bar.update(asphyxiate(nil, 6))
    assert.is_not_nil(glow(0.9))
    bar.step(0.3)
    assert.are.same({ false, true }, { glow(0.9) ~= nil, glow(0.45) ~= nil })
  end)

  it("ignores a cancelled channel it never showed", function()
    local bar = castBar()
    bar.update({ start = 227269, cancelled = true })
    assert.is_true(bar.layer.hidden)
  end)

  it("marks each hit inside the cast bar but not at its ends, dark until a channel's fill has left it", function()
    local bar = castBar()
    bar.update(asphyxiate())
    assert.are.same({ 3, 0 }, marks(bar))
    bar.update(asphyxiate(nil, 5))
    assert.are.same({ 2, 1 }, marks(bar))
    fake.writes = 0
    bar.step(0.02)
    assert.are.equal(2, fake.writes, "the fill and the spark")
    bar.update({ start = 1, name = "Greater Concentrated Blast", duration = 1.8, hits = { 0, 0.6, 1.2 } })
    assert.are.same({ 2, 0 }, marks(bar))
    bar.update({ start = 2, name = "Asphyxiate", duration = 3.6 })
    assert.are.same({ 0, 0 }, marks(bar))
  end)

  it("resizes the bar, keeping its icon and its backing a square as tall as the bar inside its border", function()
    local bar = castBar()
    bar.update(asphyxiate())
    assert.is_true(bar.setLook(look(nil, { castbar = { match = false, width = 400, height = 34 } })))
    assert.are.same({ 400, 34, 400, 34 }, { bar.layer.width, bar.layer.height, bar.bounds.w, bar.bounds.h })
    local squares = 0
    for _, c in ipairs(fake.created) do
      if fake.under(c, bar.layer) and c.width == 32 and c.height == 32 then
        squares = squares + 1
      end
    end
    assert.are.equal(2, squares)
  end)

  it("makes no writes stepping between channels", function()
    local bar = castBar()
    bar.update(nil)
    fake.writes = 0
    bar.step(0.02)
    assert.are.equal(0, fake.writes)
  end)
end)
