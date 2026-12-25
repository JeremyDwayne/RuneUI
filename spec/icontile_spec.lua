local fake = require("spec/support/fake_ui")
local colour = require("src/lib/colour")
local icontile = require("src/elements/icontile")
local tileborder = require("src/settings/tileborder")

local SQUARE = tileborder.HUD.square

-- c's x, y, width and height.
local function box(c)
  return { c.x, c.y, c.width, c.height }
end

describe("icontile", function()
  before_each(fake.reset)

  it("draws a border as wide as its setting inside the icon, which shrinks, or round it, which does not", function()
    local tile = icontile.create(fake.component())
    icontile.place(tile, 10, 20, 40, nil, SQUARE)
    assert.are.same({ { 10, 20, 40, 40 }, { 11, 21, 38, 38 } }, { box(tile.edge), box(tile.icon) })
    icontile.place(tile, 10, 20, 40, nil, tileborder.new(0x445566, 3, false))
    assert.are.same({ { 10, 20, 40, 40 }, { 13, 23, 34, 34 } }, { box(tile.edge), box(tile.icon) })
    assert.are.equal(0x445566, tile.edge.rgb)
    icontile.place(tile, 10, 20, 40, nil, tileborder.new(0x445566, 3, true))
    assert.are.same({ { 7, 17, 46, 46 }, { 10, 20, 40, 40 } }, { box(tile.edge), box(tile.background) })
    icontile.place(tile, 10, 20, 40, nil, tileborder.new(0x445566, 0, false))
    assert.are.same(box(tile.edge), box(tile.icon))
    icontile.place(tile, 10, 20, 40, nil, tileborder.new(0x445566, 0, false, true))
    assert.are.equal(0, #(tile.frame.rects or {}))
  end)

  it("keeps a border round the icon inside one that is snug, and to a quarter of a small one", function()
    local tile = icontile.create(fake.component())
    tile.snug = true
    icontile.place(tile, 0, 0, 12, nil, tileborder.new(0x445566, 8, true))
    assert.are.same({ { 0, 0, 12, 12 }, { 3, 3, 6, 6 } }, { box(tile.edge), box(tile.icon) })
  end)

  it(
    "shows nothing behind the icon on a clear background but its border, lined for a debuff, repainted on a change",
    function()
      local tile = icontile.create(fake.component(), true)
      local clear, border = colour.with(0x8f8674, 0), tileborder.new(0xffffff, 2, true)
      icontile.place(tile, 10, 10, 40, clear, border, true)
      -- The edge still takes the mouse for the tooltip.
      assert.are.same({ 0, 0, true }, { tile.edge.alpha, tile.background.alpha, fake.shown(tile.edge) })
      assert.is_false(fake.shown(tile.band))
      assert.are.same({ { 7, 7, 46, 46 }, 8 }, { box(tile.frame), #tile.frame.rects })
      fake.writes = 0
      icontile.place(tile, 10, 10, 40, clear, border, true)
      assert.are.equal(0, fake.writes)
      icontile.place(tile, 10, 10, 40, nil, SQUARE)
      assert.are.same({ 1, 1, false }, { tile.edge.alpha, tile.background.alpha, fake.shown(tile.frame) })
    end
  )

  it("puts a dark line outside a debuff's border, keeping its labels where a buff's are", function()
    local tile = icontile.create(fake.component(), true)
    icontile.place(tile, 10, 20, 40, nil, tileborder.DEBUFF, true)
    assert.are.same({ { 10, 20, 40, 40 }, { 11, 21, 38, 38 }, { 12, 22, 36, 36 } }, {
      box(tile.edge),
      box(tile.band),
      box(tile.icon),
    })
    assert.are.same({ 0x000000, 0xff8a1f }, { tile.edge.rgb, tile.band.rgb })
    assert.are.same({ 10, 20, 40 }, { icontile.labelBox(tile, false) })
    icontile.place(tile, 10, 20, 40, nil, tileborder.new(0x445566, 3, true), true)
    assert.are.same({ { 6, 16, 48, 48 }, { 7, 17, 46, 46 }, { 10, 20, 40, 40 } }, {
      box(tile.edge),
      box(tile.band),
      box(tile.icon),
    })
    -- A buff next in the same tile has none, nor does a border with a dark line of its own.
    icontile.place(tile, 10, 20, 40, nil, SQUARE)
    assert.is_false(fake.shown(tile.band))
    icontile.place(tile, 10, 20, 40, nil, tileborder.HUD.rounded, true)
    assert.are.same({ false, { 12, 22, 36, 36 } }, { fake.shown(tile.band), box(tile.icon) })
  end)

  it("moves the box labels sit in past a wide border, and the one they sit round out with it", function()
    local tile = icontile.create(fake.component())
    local function boxes()
      return { { icontile.labelBox(tile, false) }, { icontile.labelBox(tile, true) } }
    end
    icontile.place(tile, 0, 0, 40, nil, SQUARE)
    assert.are.same({ { 0, 0, 40 }, { 0, 0, 40 } }, boxes())
    icontile.place(tile, 0, 0, 40, nil, tileborder.new(0x445566, 3, false))
    assert.are.same({ { 2, 2, 36 }, { 0, 0, 40 } }, boxes())
    icontile.place(tile, 0, 0, 40, nil, tileborder.new(0x445566, 3, true))
    assert.are.same({ { 0, 0, 40 }, { -3, -3, 46 } }, boxes())
  end)
end)
