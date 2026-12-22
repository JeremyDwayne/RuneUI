require("spec/support/fake_ui")
local scrollbar = require("src/ui/scrollbar")

describe("scrollbar", function()
  it("snaps a scroll to whole rows in the way it moved, so a step smaller than a row still moves", function()
    assert.are.same(
      { 44, 0, 88, 44 },
      { scrollbar.snap(32, 0, 44), scrollbar.snap(12, 44, 44), scrollbar.snap(88, 88, 44), scrollbar.snap(60, 88, 44) }
    )
  end)
end)
