local fake = require("spec/support/fake_ui")
local highlight = require("src/highlight")

describe("highlight", function()
  before_each(fake.reset)

  it("paints each border as a fixed shape, and none as nothing", function()
    local counts = {}
    for _, border in ipairs({ "light", "solid", "double", "dashed", "corners" }) do
      local holder = {}
      highlight.show(holder, "frame", fake.component(), true, 0, 0, 38, 38, 0x5fd3ff, border)
      counts[border] = #holder.frame.rects
    end
    assert.are.same({ light = 4, solid = 4, double = 12, dashed = 26, corners = 8 }, counts)
    local holder = {}
    highlight.show(holder, "frame", fake.component(), true, 0, 0, 36, 36, 0x5fd3ff, "none")
    assert.is_nil(holder.frame)
  end)

  it("draws just inside the black edge of the icon it marks", function()
    local holder = {}
    highlight.show(holder, "frame", fake.component(), true, 4, 10, 36, 30, 0xf2c66d, "solid")
    local frame = holder.frame
    assert.are.same({ 5, 11, 34, 28 }, { frame.x, frame.y, frame.width, frame.height })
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
