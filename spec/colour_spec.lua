local colour = require("src/lib/colour")

describe("colour", function()
  it("parses #RRGGBB in either case, with or without the hash, and formats it back", function()
    assert.are.equal(0x2f63a8, colour.parseHex("#2F63A8"))
    assert.are.equal(0x2f63a8, colour.parseHex(" 2f63a8 "))
    assert.are.equal("#2F63A8", colour.formatHex(0x2f63a8))
    assert.are.equal("#000000", colour.formatHex(0))
  end)

  it("rejects anything that is not six hex digits", function()
    for _, bad in ipairs({ "#2f63a", "#2f63a8f", "#2g63a8", "", "blue" }) do
      assert.is_nil(colour.parseHex(bad))
    end
  end)

  it("round-trips a colour through hue, saturation and value", function()
    for _, rgb in ipairs({ 0x2f63a8, 0xa4511c, 0xffffff, 0x000000, 0xff0000, 0x6b3fa0 }) do
      assert.are.equal(rgb, colour.rgb(colour.hsv(rgb)))
    end
    local h, s, v = colour.hsv(0x00ff00)
    assert.are.same({ 120, 1, 1 }, { h, s, v })
  end)

  it("goes from 1 for two alike to 21 for black and white, in either order", function()
    local contrasts =
      { colour.contrast(0x808080, 0x808080), colour.contrast(0, 0xffffff), colour.contrast(0xffffff, 0) }
    assert.are.same({ 1, 21, 21 }, contrasts)
  end)

  it("wants dark text over a fill above the luminance cut", function()
    assert.is_true(colour.dark(0xffb000))
    assert.is_true(colour.dark(0xdfe4ea))
    assert.is_false(colour.dark(0x2f63a8))
    assert.is_false(colour.dark(0xa4511c))
  end)

  it("brightens a colour by a quarter, white at most, and leaves its opacity", function()
    assert.are.same({ 0x4c4e4f, 0xad915a, 0xffffff }, {
      colour.brighter(0x3d3e3f),
      colour.brighter(0x8a7448),
      colour.brighter(0xffffff),
    })
    assert.are.equal(colour.with(0x4c4e4f, 40), colour.brighter(colour.with(0x3d3e3f, 40)))
  end)

  it("tints a sprite to the colour wanted, or as near as the sprite's own light parts allow", function()
    local art = 0xfad394
    assert.are.equal(0xffffff, colour.tint(art, art))
    assert.are.equal(0x80ffff, colour.tint(0x7dffff, art))
    -- How see-through the colour is stays with it.
    assert.are.equal(60, colour.opacity(colour.tint(colour.with(art, 60), art)))
  end)

  it("keeps a colour's hue in the tint for a sprite too dark to come out as bright", function()
    assert.are.equal(0xffaf00, colour.hueTint(0xffb000, 0x333333))
    assert.are.equal(colour.tint(0x402010, 0x808080), colour.hueTint(0x402010, 0x808080))
    -- What a bar looks like with it over all of that, over half, and with a sprite as bright as the bar.
    assert.are.equal(0x332300, colour.under(0xffb000, 0x333333, 100))
    assert.are.equal(0x996a00, colour.under(0xffb000, 0x333333, 50))
    assert.are.equal(0x402010, colour.under(0x402010, 0x808080, 100))
  end)
end)
