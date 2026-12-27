require("src/game/interfaces")
local adapter = require("src/game/adapter")
local targetdeath = require("src/hud/targetdeath")

-- follow(id, lifepoints) runs a server tick with that target, or none for a nil id, and returns what the names over
-- heads were told, { dying, bar }, or nil for nothing. client holds the percent the game's panel gives and whether the
-- player is in a fight, with Zamorak's boss bar up.
local function create()
  local client, told = { percent = 100, fighting = true }, nil
  function adapter.targetPercent()
    return client.percent
  end
  function adapter.bossName()
    return "Zamorak"
  end
  local follow = targetdeath.create({
    setDying = function(dying, bar)
      told = { dying, bar }
    end,
  }, function()
    return client.fighting
  end)
  return function(id, lifepoints)
    told = nil
    follow({ hidden = id == nil, id = id, lifepoints = lifepoints })
    return told
  end,
    client
end

describe("targetdeath", function()
  local targetPercent, bossName = adapter.targetPercent, adapter.bossName
  after_each(function()
    adapter.targetPercent, adapter.bossName = targetPercent, bossName
  end)

  it("tells once of a target that had lifepoints and has none left", function()
    local follow = create()
    assert.is_nil(follow(7, 900))
    assert.are.same({ false }, follow(7, 300))
    assert.are.same({ true, "Zamorak" }, follow(7, 0))
    assert.is_nil(follow(7, 0))
    assert.is_nil(follow(nil))
  end)

  it("tells of a target that is gone only with none of its health left and the player still in the fight", function()
    for _, case in ipairs({ { 0, true, true }, { 0, false, false }, { 40, true, false } }) do
      local follow, client = create()
      follow(7, 900)
      client.percent, client.fighting = case[1], case[2]
      assert.are.equal(case[3], follow(nil) ~= nil)
      assert.is_nil(follow(nil))
    end
  end)

  it("takes no target for dead that was at 0 when the player turned to it, or whose lifepoints do not read", function()
    local follow, client = create()
    client.percent = 0
    follow(7, 900)
    assert.is_nil(follow(8, 0))
    assert.is_nil(follow(nil))
    assert.is_nil(follow(9))
    assert.is_nil(follow(nil))
  end)

  it("tells of a target that heals from 0 as alive again", function()
    local follow = create()
    follow(7, 900)
    follow(7, 0)
    follow(7, 5000)
    assert.are.same({ false }, follow(7, 5000))
  end)
end)
