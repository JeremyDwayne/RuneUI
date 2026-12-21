local amulets = require("src/amulets")

local PLAIN, RED = 50467, 51051

-- A follower with first worn, and a function giving the amulet worn after wearing item as slots change, or after only
-- the backpack changes when item is nil.
local function wearing(first)
  local follower = amulets.follower()
  follower.update({ geared = true, worn = first, slots = {} })
  local function wear(item, slots)
    return follower.update({ geared = true, worn = item, slots = slots })
  end
  return follower, wear
end

describe("amulets.follower", function()
  it("tells two amulets of one colour apart as they swap through a backpack slot", function()
    local follower, wear = wearing(PLAIN)
    local first = follower.update()
    local second = wear(PLAIN, { [5] = PLAIN })
    assert.are_not.equal(first, second)
    assert.are.equal(first, wear(PLAIN, { [5] = PLAIN }))
    assert.are.equal(second, wear(PLAIN, { [5] = PLAIN }))
  end)

  it("follows amulets of one colour through a swap to another colour", function()
    local follower, wear = wearing(PLAIN)
    local first = follower.update()
    local red = wear(RED, { [3] = PLAIN })
    local second = wear(PLAIN, { [7] = RED })
    assert.are_not.equal(first, second)
    assert.are.equal(red, wear(RED, { [7] = PLAIN }))
    assert.are.equal(first, wear(PLAIN, { [3] = RED }))
  end)

  it("keeps the last amulet under another necklace, and through gear and backpack changes that move none", function()
    local follower, wear = wearing(PLAIN)
    local first = follower.update()
    assert.are.equal(first, wear(PLAIN, { [2] = false }))
    assert.are.equal(first, wear(nil, { [5] = PLAIN }))
    assert.are.equal(first, follower.update({ geared = false, slots = { [9] = false } }))
    assert.are.equal(first, wear(PLAIN, { [5] = false }))
  end)

  it("knows a colour again after the bank, when no other amulet of it is in the backpack", function()
    local follower, wear = wearing(RED)
    local red = follower.update()
    wear(PLAIN, {})
    assert.are.equal(red, wear(RED, {}))
  end)
end)
