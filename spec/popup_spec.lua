require("spec/support/fake_ui")
local popup = require("src/ui/popup")

describe("popup", function()
  it("opens at a point, under a box, or over it with no room below, and stays on the screen", function()
    local function placed(at)
      return { popup.place(at, 200, 100, 1000, 800) }
    end
    assert.are.same({ 300, 400 }, placed({ x = 300, y = 400 }))
    assert.are.same({ 800, 700 }, placed({ x = 990, y = 790 }))
    assert.are.same({ 300, 440 }, placed({ x = 300, y = 400, h = 40 }))
    assert.are.same({ 0, 650 }, placed({ x = -20, y = 750, h = 40 }))
    assert.are.same({ 300, 700 }, placed({ x = 300, y = 90, h = 700 }))
    assert.are.same({ 0, 0 }, { popup.place({ x = 50, y = 50 }, 200, 100, 150, 80) })
  end)
end)
