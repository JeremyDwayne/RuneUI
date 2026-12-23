local fake = require("spec/support/fake_ui")
local highlight = require("src/elements/highlight")
local icontile = require("src/elements/icontile")
local tileborder = require("src/settings/tileborder")

-- A size pixel tile at x, y to mark, in a square border.
local function icon(x, y, size)
  local tile = icontile.create(fake.component())
  icontile.place(tile, x, y, size, nil, tileborder.HUD.square)
  return tile
end

describe("highlight", function()
  before_each(fake.reset)

  it("paints each border as a fixed shape, and none as nothing", function()
    local counts = {}
    for _, border in ipairs({ "light", "solid", "double", "dashed", "corners" }) do
      local tile = icon(0, 0, 38)
      highlight.show(tile, "mark", 0x5fd3ff, border)
      counts[border] = #tile.mark.rects
    end
    assert.are.same({ light = 4, solid = 4, double = 12, dashed = 26, corners = 8 }, counts)
    local tile = icon(0, 0, 36)
    highlight.show(tile, "mark", 0x5fd3ff, "none")
    assert.is_nil(tile.mark)
  end)

  it("draws just inside the black edge of the icon it marks", function()
    local tile = icon(4, 10, 36)
    highlight.show(tile, "mark", 0xf2c66d, "solid")
    local frame = tile.mark
    assert.are.same({ 5, 11, 34, 34 }, { frame.x, frame.y, frame.width, frame.height })
  end)

  it("marks an icon in its alert's colour and width, up to a quarter of it, and not at all without one", function()
    local tile = icon(0, 0, 18)
    local edge = tileborder.new(0x5fd3ff, 8, false)
    local function mark(state, border)
      highlight.show(tile, "mark", highlight.alert(state, border))
      return tile.mark ~= nil and fake.shown(tile.mark) and { #tile.mark.rects > 4, tile.mark.rects[1].h }
    end
    assert.is_false(mark("on", edge))
    assert.are.same({ false, 4 }, mark("ending", edge))
    assert.are.same({ true, 1 }, mark("missing", tileborder.new(0x5fd3ff, 1, false)))
    assert.is_false(mark("missing", nil))
  end)

  it("repaints only for another size, colour or border, and hides when off", function()
    local tile = icon(4, 0, 36)
    highlight.show(tile, "mark", 0xf2c66d, "solid")
    fake.writes = 0
    highlight.show(tile, "mark", 0xf2c66d, "solid")
    assert.are.equal(0, fake.writes)
    highlight.show(tile, "mark", 0xffffff, "solid")
    assert.are.equal(2, tile.mark.clears)
    highlight.hide(tile, "mark")
    assert.is_false(fake.shown(tile.mark))
  end)
end)
