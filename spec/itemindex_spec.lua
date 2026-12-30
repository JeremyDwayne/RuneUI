local itemindex = require("src/options/itemindex")

describe("itemindex", function()
  it("finds what can be worn once, at the first id that can, a batch at a time", function()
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
    index.step(4)
    local scripture = { { sprite = -3, name = "Scripture of Jas", source = "Items" } }
    assert.are.same({ false, scripture, {} }, { index.done(), index.find("jas", 9, true), index.find("bro", 9, true) })
    index.step(4)
    assert.are.same({ true, scripture }, { index.done(), index.find("jas", 9, true) })
    assert.are.same({ -4 }, { index.find("bro", 9, true)[1].sprite })
    assert.are.same({}, index.find("logs", 9, true))
  end)

  it("finds every named item once by its first id, those starting with the query first, up to a limit", function()
    local items = { "Broken staff", "Staff", "Staff", "Staff of air", "Logs" }
    local index = itemindex.create(function(objID)
      return items[objID], false
    end, 5)
    index.step(5)
    assert.are.same({
      { sprite = -2, name = "Staff", source = "Items" },
      { sprite = -4, name = "Staff of air", source = "Items" },
      { sprite = -1, name = "Broken staff", source = "Items" },
    }, index.find("staff", 9))
    assert.are.equal(2, #index.find("staff", 2))
  end)

  it("finds an item by its words in any order, by a nickname, and one that starts with a g", function()
    local items = { "Granite maul", "Armadyl godsword" }
    local index = itemindex.create(function(objID)
      return items[objID], true
    end, 2)
    index.step(3)
    for query, sprite in pairs({ ["maul granite"] = -1, gran = -1, ags = -2, godsword = -2 }) do
      assert.are.equal(sprite, index.find(query, 9)[1].sprite, query)
    end
  end)
end)
