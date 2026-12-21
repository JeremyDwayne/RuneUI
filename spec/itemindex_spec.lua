local itemindex = require("src/itemindex")

describe("itemindex", function()
  it("lists each name once, at the first id that can be worn, a batch at a time", function()
    -- Scripture of Jas: 1 unlocks, 2 is noted and 3 is worn. 4 is a sword, 5 a log and 6 no item.
    local items = {
      { "Scripture of Jas", false },
      { "Scripture of Jas", false },
      { "Scripture of Jas", true },
      { "Bronze sword", true },
      { "Logs", false },
    }
    local index = itemindex.create(function(objID)
      local item = items[objID]
      if item ~= nil then
        return item[1], item[2]
      end
    end, 6)
    assert.is_false(index.step(4))
    assert.are.same({ -3 }, { index.rows()[1].sprite })
    assert.is_true(index.step(4))
    assert.is_true(index.done())
    local rows = index.rows()
    assert.are.same({ "Scripture of Jas", "Bronze sword" }, { rows[1].name, rows[2].name })
    assert.are.same({ -3, -4, "Items", true }, { rows[1].sprite, rows[2].sprite, rows[2].source, rows[2].findOnly })
  end)
end)
