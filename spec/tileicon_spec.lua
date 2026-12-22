local tileicon = require("src/settings/tileicon")

describe("tileicon", function()
  it("reads a saved record, dropping what is malformed, and none that changes nothing", function()
    assert.are.same(
      { icon = -5, zoom = 300, x = 0, y = -50 },
      tileicon.read({ icon = -5, zoom = 900, x = "a", y = -80 })
    )
    assert.is_nil(tileicon.read({ icon = 0, zoom = 100, x = 0 }))
    assert.is_nil(tileicon.read("icon"))
  end)

  it("centres a zoomed icon in its tile and nudges it by a share of the tile", function()
    assert.are.same({ 0, 0, 40 }, { tileicon.box(40) })
    assert.are.same({ -20, -20, 80 }, { tileicon.box(40, { zoom = 200, x = 0, y = 0 }) })
    assert.are.same({ -10, -30, 80 }, { tileicon.box(40, { zoom = 200, x = 25, y = -25 }) })
  end)
end)
