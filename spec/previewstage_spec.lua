local fake = require("spec/support/fake_ui")
local previewstage = require("src/options/previewstage")

describe("previewstage.line", function()
  local STAGE = { w = 344, h = 102 }

  -- Where the elements of bounds, one under another, start down the stage, with the ring round the one at chosen.
  local function tops(bounds, chosen)
    local elements = {}
    for i, b in ipairs(bounds) do
      elements[i] = { layer = fake.component(), bounds = b }
    end
    local ring = chosen and previewstage.ring(fake.component())
    previewstage.line(elements, STAGE, 4, false, ring, chosen)
    local out = {}
    for i, element in ipairs(elements) do
      out[i] = element.layer.y + element.bounds.y
    end
    return out
  end

  before_each(fake.reset)

  it("puts what fits in the middle", function()
    assert.are.same({ 31 }, tops({ { x = 0, y = -10, w = 300, h = 40 } }))
    assert.are.same({ 19, 53 }, tops({ { x = 0, y = 0, w = 300, h = 30 }, { x = 0, y = 0, w = 300, h = 30 } }))
  end)

  it("fills the stage with what is too tall for it, and keeps in sight the part it is placed by", function()
    local bar = { x = 0, y = 0, w = 300, h = 40 }
    assert.are.same({ 0 }, tops({ { x = 0, y = 0, w = 300, h = 160, first = bar } }))
    assert.are.same({ 102 - 160 }, tops({ { x = 0, y = -120, w = 300, h = 160, first = bar } }))
    assert.are.same({ 51 - 20 - 100 }, tops({ { x = 0, y = -100, w = 300, h = 240, first = bar } }))
    local row = { x = 0, y = 0, w = 300, h = 60 }
    assert.are.same({ -43, 21, 85 }, tops({ row, row, row }, 2))
    -- With room for the ring round one at an end.
    assert.are.same({ 4, 68, 132 }, tops({ row, row, row }, 1))
    assert.are.same({ -90, -26, 38 }, tops({ row, row, row }, 3))
  end)
end)
