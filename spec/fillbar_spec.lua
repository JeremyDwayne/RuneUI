local fake = require("spec/support/fake_ui")
local colour = require("src/lib/colour")
local fillbar = require("src/ui/fillbar")

describe("fillbar", function()
  it("repaints a gradient once when it changes size", function()
    fake.reset()
    local bar = fillbar.create(fake.component(), 0x2f63a8, 0x111111, 1, 1, 100, 20)
    bar.setTexture("vertical")
    bar.setFill(0.5)
    fake.writes = 0
    bar.setBox(1, 1, 200, 30)
    local canvas = fake.find(function(_, d)
      return d.width == 200 and d.height == 30 and d.hooks
    end)
    assert.is_not_nil(canvas)
    local writes = fake.writes
    bar.setBox(1, 1, 200, 30)
    assert.are.equal(writes, fake.writes)
    local cover = fake.find(function(_, d)
      return d.x == 101 and d.width == 100 and d.height == 30
    end)
    assert.is_not_nil(cover)
  end)

  it("paints a gradient no further than the fill over a see-through track, which cannot cover the rest", function()
    local bar = fillbar.create(fake.component(), 0x2f63a8, 0x111111, 1, 1, 100, 20)
    bar.setTexture("vertical")
    bar.setTrack(colour.with(0x111111, 0))
    bar.setFill(0.4)
    local canvas, cover = bar.parts[2], bar.parts[3]
    assert.are.same({ 40, false }, { canvas.gradients[1].w, fake.shown(cover) })
    fake.writes = 0
    bar.setFill(0.4)
    assert.are.equal(0, fake.writes)
  end)

  it("eases to a new fill and stops there, jumping when it has none to ease from", function()
    local bar = fillbar.create(fake.component(), 0x2f63a8, 0x111111, 0, 0, 100, 20)
    local solid = bar.parts[1]
    bar.easeTo(0.8)
    assert.are.equal(80, solid.width)
    bar.easeTo(0.2)
    assert.are.equal(80, solid.width)
    local widths = {}
    for i = 1, 4 do
      bar.step(fillbar.EASE / 4)
      widths[i] = solid.width
    end
    assert.are.same({ 53, 35, 23, 20 }, widths)
    fake.writes = 0
    bar.easeTo(0.2)
    assert.is_nil(bar.step(0.02))
    assert.are.equal(0, fake.writes)
    bar.easeTo(1)
    bar.setFill(0.5)
    assert.is_nil(bar.step(0.02))
    assert.are.equal(50, solid.width)
  end)
end)
