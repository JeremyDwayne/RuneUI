local editor = require("src/lib/editor")

-- The boxes of count icons 36 px square and 38 px apart, in lines of three: centres at 18, 56 and 94.
local function icons(count)
  local boxes = {}
  for i = 0, count - 1 do
    boxes[i + 1] = { x = i % 3 * 38, y = i // 3 * 38, w = 36, h = 36 }
  end
  return boxes
end

describe("editor.dropTarget", function()
  it("swaps with an icon over its middle, and goes before or after it elsewhere", function()
    assert.are.same({ kind = "swap", index = 2 }, editor.dropTarget(icons(3), 57, 10))
    assert.are.same({ kind = "insert", index = 2 }, editor.dropTarget(icons(3), 45, 10))
    assert.are.same({ kind = "insert", index = 3 }, editor.dropTarget(icons(3), 68, 10))
    assert.are.same({ kind = "insert", index = 4 }, editor.dropTarget(icons(3), 200, 10))
    assert.are.same({ kind = "insert", index = 1 }, editor.dropTarget({}, 30, 10))
  end)

  it("counts on across lines, for the line under the cursor or the nearest one", function()
    assert.are.same({ kind = "swap", index = 5 }, editor.dropTarget(icons(5), 56, 50))
    assert.are.same({ kind = "insert", index = 6 }, editor.dropTarget(icons(5), 200, 50))
    assert.are.same({ kind = "insert", index = 1 }, editor.dropTarget(icons(5), 0, -20))
    assert.are.same({ kind = "swap", index = 4 }, editor.dropTarget(icons(5), 18, 400))
  end)
end)

describe("editor.dropAction", function()
  local list = { "A", "B", "C" }

  it("swaps with the tile under the cursor", function()
    assert.are.same({ op = "swap", other = "C" }, editor.dropAction(list, "A", { kind = "swap", index = 3 }))
  end)

  it("accounts for the dragged tile's own slot when moving it later in the list", function()
    assert.are.same({ op = "move", index = 2 }, editor.dropAction(list, "A", { kind = "insert", index = 3 }))
    assert.are.same({ op = "move", index = 1 }, editor.dropAction(list, "C", { kind = "insert", index = 1 }))
  end)

  it("does nothing when a tile is dropped on itself or back in its own slot", function()
    assert.is_nil(editor.dropAction(list, "B", { kind = "swap", index = 2 }))
    assert.is_nil(editor.dropAction(list, "B", { kind = "insert", index = 3 }))
  end)
end)
