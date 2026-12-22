local fields = require("src/settings/fields")

local LIMITS = { min = 10, max = 90, step = 5 }

describe("fields", function()
  it("clamps a number, rounds it too, or refuses one out of range or off its steps", function()
    local clamped, rounded, strict =
      fields.number(LIMITS).check, fields.rounded(LIMITS).check, fields.strict(LIMITS).check
    assert.are.same({ 90, 12.5, 40 }, { clamped(200), clamped(12.5), clamped(40.0) })
    assert.are.same({ 90, 13, 40 }, { rounded(200), rounded(12.5), rounded(40.0) })
    assert.are.same({ nil, nil, nil, 40 }, { strict(200), strict(12.5), strict(12), strict(40.0) })
    assert.is_nil(clamped("40"))
  end)

  it("takes an id or a colour, and refuses a rule that never shows", function()
    local colour = fields.colour({ { id = "red", label = "Red" }, "all" }).check
    assert.are.same({ "red", "all", 0x123456 }, { colour("red"), colour("all"), colour(0x123456) })
    assert.are.same({}, { colour("blue"), colour(-1), colour(0x1000000), fields.rule().check({ show = "never" }) })
  end)

  it("reads a record over the given defaults, then the fields' own, and saves only what differs", function()
    local schema = { on = fields.bool(true), size = fields.number(LIMITS, 30) }
    local defaults = { size = 50 }
    assert.are.same({ on = true, size = 50 }, fields.read(schema, { on = "yes", size = false }, defaults))
    local record = fields.read(schema, { on = false, size = 30 }, defaults)
    assert.are.same({ on = false, size = 30 }, fields.saving(schema, record, defaults))
    assert.are.same({ on = false }, fields.saving(schema, record))
    assert.is_nil(fields.saving(schema, fields.read(schema, nil)))
  end)
end)
