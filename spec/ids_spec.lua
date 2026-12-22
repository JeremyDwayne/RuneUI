local ids = require("src/data/ids")

describe("ids", function()
  it("gives an item's icon as minus its id, and leaves out what the client has no name for", function()
    assert.are.equal(-52303, ids.item(52303))
    assert.is_nil(ids.item(nil))
    assert.are.same({ 1, 3 }, ids.list(nil, 1, nil, 3, nil))
  end)
end)
