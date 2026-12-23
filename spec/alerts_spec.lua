local alerts = require("src/settings/alerts")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")

local BLUE = tileborder.new(0x5fd3ff, 2, false)

describe("alerts", function()
  it("takes an icon's own, then its row's, then the Style page's only for a buff kept up", function()
    local shared = alerts.shared({ alertBorder = BLUE, alertFlash = "default" })
    assert.are.same({ BLUE, 0xffffff }, {
      alerts.of("alertBorder", true, nil, nil, shared),
      alerts.of("alertFlash", true, nil, timerbars.read(nil), shared),
    })
    assert.is_nil(alerts.of("alertBorder", false, nil, nil, shared))
    local row = timerbars.read({ alertBorder = { colour = 0xffffff, width = 1 }, alertFlash = 0xff8a1f })
    assert.are.equal(tileborder.new(0xffffff, 1, false), alerts.of("alertBorder", false, nil, row, shared))
    assert.are.equal(0xff8a1f, alerts.of("alertFlash", true, nil, row, shared))
    local art = tileicon.read({ alertFlash = "none" })
    assert.is_nil(alerts.of("alertFlash", true, art, row, shared))
    assert.are.equal(tileborder.new(0xffffff, 1, false), alerts.of("alertBorder", true, art, row, shared))
  end)

  it("draws nothing for a border with no width or a flash of None, which read as see-through", function()
    for field, off in pairs(alerts.OFF) do
      assert.is_nil(alerts.of(field, true, nil, { [field] = off }, alerts.DEFAULTS))
      assert.are.equal(100, alerts.rgb(field, off) >> 24)
    end
    assert.are.equal(0x5fd3ff, alerts.rgb("alertBorder", BLUE))
  end)
end)
