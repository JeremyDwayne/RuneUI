local colour = require("src/lib/colour")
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
    local check = fields.colour({ { id = "red", label = "Red" }, "all" }).check
    assert.are.same({ "red", "all", 0x123456 }, { check("red"), check("all"), check(0x123456) })
    assert.are.same({}, { check("blue"), check(-1), check(101 << 24), fields.rule().check({ show = "never" }) })
  end)

  it("takes a see-through colour, and one that follows the combat style where a field offers that", function()
    local check = fields.colour({ "default", "style" }).check
    local clear = colour.with(0x123456, 0)
    assert.are.same({ clear, 0x123456 }, { check(clear), colour.plain(clear) })
    assert.are.same({ "style@40", "style" }, { check("style@40"), check(colour.with("style", 100)) })
    assert.are.same({}, { check("style@200x"), check("default@40"), fields.colour({ "default" }).check("style@40") })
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
