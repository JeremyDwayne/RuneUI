local fake = require("spec/support/fake_ui")
local highlight = require("src/highlight")

describe("highlight", function()
  before_each(fake.reset)

  it("paints each border as a fixed shape, and none as nothing", function()
    local counts = {}
    for _, border in ipairs({ "solid", "double", "dashed", "corners" }) do
      local holder = {}
      highlight.show(holder, "frame", fake.component(), true, 0, 0, 36, 36, 0x5fd3ff, border)
      counts[border] = #holder.frame.rects
    end
    assert.are.same({ solid = 4, double = 12, dashed = 22, corners = 8 }, counts)
    local holder = {}
    highlight.show(holder, "frame", fake.component(), true, 0, 0, 36, 36, 0x5fd3ff, "none")
    assert.is_nil(holder.frame)
  end)

  it("lights every other stretch of a reset's band in each turn, the two turns lighting all of it once", function()
    local lit = {}
    for _, border in ipairs({ "lights", "lightsShifted" }) do
      local holder = {}
      highlight.show(holder, "frame", fake.component(), true, 0, 0, 36, 40, 0x5fd3ff, border)
      local area = 0
      for i, r in ipairs(holder.frame.rects) do
        if i > 4 then
          area = area + r.w * r.h
        end
      end
      lit[border] = area
    end
    local band = 2 * 33 * 3 + 2 * 37 * 3
    assert.are.equal(band, lit.lights + lit.lightsShifted)
    assert.is_true(math.abs(lit.lights - lit.lightsShifted) <= 3 * 4)
  end)

  it("repaints only for another size, colour or border, and hides when off", function()
    local holder = {}
    local layer = fake.component()
    highlight.show(holder, "frame", layer, true, 4, 0, 36, 36, 0xf2c66d, "solid")
    fake.writes = 0
    highlight.show(holder, "frame", layer, true, 4, 0, 36, 36, 0xf2c66d, "solid")
    assert.are.equal(0, fake.writes)
    highlight.show(holder, "frame", layer, true, 4, 0, 36, 36, 0xffffff, "solid")
    assert.are.equal(2, holder.frame.clears)
    highlight.show(holder, "frame", layer, false)
    assert.is_false(fake.shown(holder.frame))
  end)
end)
