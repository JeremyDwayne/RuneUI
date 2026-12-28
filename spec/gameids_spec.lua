local gameids = require("src/data/gameids")

describe("gameids", function()
  it("reads an id by its name, and nil where the client has none by it", function()
    assert.are.equal(id.Sprite.ABILITY_ICON_AGGRESSION, gameids.Sprite.ABILITY_ICON_AGGRESSION)
    assert.are.equal(-1, id.Sprite.RENAMED_IN_AN_UPDATE)
    assert.is_nil(gameids.Sprite.RENAMED_IN_AN_UPDATE)
  end)
end)
