local fake = require("spec/support/fake_ui")
local highlight = require("src/elements/highlight")

-- A size pixel tile at x, y to mark.
local function icon(x, y, size)
  return { layer = fake.component(), x = x, y = y, size = size }
end

describe("highlight", function()
  before_each(fake.reset)

  it("paints each border as a fixed shape, and none as nothing", function()
    local counts = {}
    for _, border in ipairs({ "light", "solid", "double", "dashed", "corners" }) do
      local tile = icon(0, 0, 38)
      highlight.show(tile, "frame", 0x5fd3ff, border)
      counts[border] = #tile.frame.rects
    end
    assert.are.same({ light = 4, solid = 4, double = 12, dashed = 26, corners = 8 }, counts)
    local tile = icon(0, 0, 36)
    highlight.show(tile, "frame", 0x5fd3ff, "none")
    assert.is_nil(tile.frame)
  end)

  it("draws just inside the black edge of the icon it marks", function()
    local tile = icon(4, 10, 36)
    highlight.show(tile, "frame", 0xf2c66d, "solid")
    local frame = tile.frame
    assert.are.same({ 5, 11, 34, 34 }, { frame.x, frame.y, frame.width, frame.height })
  end)

  it("repaints only for another size, colour or border, and hides when off", function()
    local tile = icon(4, 0, 36)
    highlight.show(tile, "frame", 0xf2c66d, "solid")
    fake.writes = 0
    highlight.show(tile, "frame", 0xf2c66d, "solid")
    assert.are.equal(0, fake.writes)
    highlight.show(tile, "frame", 0xffffff, "solid")
    assert.are.equal(2, tile.frame.clears)
    highlight.hide(tile, "frame")
    assert.is_false(fake.shown(tile.frame))
  end)
end)
