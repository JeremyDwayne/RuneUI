local editor = require("src/lib/editor")

-- Three 42px tiles 44px apart starting at x = 0: centres at 21, 65 and 109.
local ROW = { count = 3, step = 44, size = 42, perRow = 3 }

describe("editor.gridDropTarget in one row", function()
  it("swaps when dropped on the middle of a tile", function()
    assert.are.same({ kind = "swap", index = 2 }, editor.gridDropTarget(ROW, 66, 0))
  end)

  it("inserts before or after a tile outside its middle, and at the end past the last tile", function()
    assert.are.same({ kind = "insert", index = 2 }, editor.gridDropTarget(ROW, 50, 0))
    assert.are.same({ kind = "insert", index = 3 }, editor.gridDropTarget(ROW, 80, 0))
    assert.are.same({ kind = "insert", index = 4 }, editor.gridDropTarget(ROW, 200, 0))
  end)

  it("inserts first into an empty row", function()
    local empty = { count = 0, step = 44, size = 42, perRow = 3 }
    assert.are.same({ kind = "insert", index = 1 }, editor.gridDropTarget(empty, 30, 0))
  end)
end)

describe("editor.gridDropTarget", function()
  -- Five 36px tiles 38px apart in rows of 3: two in the second row.
  local GRID = { count = 5, step = 38, size = 36, perRow = 3 }

  it("counts the index across rows for the row under the cursor", function()
    assert.are.same({ kind = "swap", index = 5 }, editor.gridDropTarget(GRID, 56, 50))
    assert.are.same({ kind = "insert", index = 6 }, editor.gridDropTarget(GRID, 200, 50))
  end)

  it("keeps a cursor above or below the grid on its first or last row", function()
    assert.are.same({ kind = "insert", index = 1 }, editor.gridDropTarget(GRID, 0, -20))
    assert.are.same({ kind = "swap", index = 4 }, editor.gridDropTarget(GRID, 18, 400))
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
