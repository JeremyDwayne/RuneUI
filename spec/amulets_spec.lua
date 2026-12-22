local amulets = require("src/track/amulets")

local PLAIN, RED = 50467, 51051

-- A follower of the amulet worn, with those at pack's slots in the backpack. Returns it and a function that moves the
-- amulets: wear(worn, pack, alike) gives the one worn after, alike when two of one colour may have swapped.
local function carrying(worn, pack)
  local follower = amulets.follower()
  local function wear(item, held, alike)
    local change = { worn = item, pack = {}, alike = alike == true }
    for slot = 1, 28 do
      change.pack[slot] = held[slot] or false
    end
    return follower.update(change)
  end
  wear(worn, pack)
  return follower, wear
end

describe("amulets.follower", function()
  it("follows two amulets of one colour swapping back and forth", function()
    local pack = { [5] = PLAIN, [9] = RED }
    local follower, wear = carrying(PLAIN, pack)
    local first = follower.update()
    local second = wear(PLAIN, pack, true)
    assert.are_not.equal(first, second)
    assert.are.equal(second, wear(PLAIN, pack))
    assert.are.equal(first, wear(PLAIN, pack, true))
  end)

  it("follows amulets of one colour through a swap to another colour", function()
    local follower, wear = carrying(PLAIN, { [3] = RED, [7] = PLAIN })
    local first = follower.update()
    local red = wear(RED, { [3] = PLAIN, [7] = PLAIN })
    local second = wear(PLAIN, { [3] = PLAIN, [7] = RED })
    assert.is_true(first ~= second and red.item == RED)
    assert.are.equal(red, wear(RED, { [3] = PLAIN, [7] = PLAIN }))
    assert.are.equal(first, wear(PLAIN, { [3] = RED, [7] = PLAIN }))
  end)

  it("takes a swap with one of several of its colour for an amulet not known yet", function()
    local pack = { [5] = PLAIN, [9] = PLAIN }
    local follower, wear = carrying(PLAIN, pack)
    local first = follower.update()
    local second = wear(PLAIN, pack, true)
    assert.is_true(first ~= second and first ~= wear(PLAIN, pack, true))
  end)

  it("keeps the amulet when both change with none of its colour in the backpack", function()
    local follower, wear = carrying(PLAIN, { [5] = RED })
    assert.are.equal(follower.update(), wear(PLAIN, { [5] = RED }, true))
  end)

  it("keeps the last amulet under another necklace, and follows it to another slot meanwhile", function()
    local follower, wear = carrying(PLAIN, { [9] = PLAIN })
    local first = follower.update()
    assert.are.equal(first, wear(nil, { [5] = PLAIN, [9] = PLAIN }))
    assert.are.equal(first, wear(nil, { [6] = PLAIN, [9] = PLAIN }))
    assert.are_not.equal(first, wear(PLAIN, { [6] = PLAIN }))
    assert.are.equal(first, wear(PLAIN, { [6] = PLAIN }, true))
  end)

  it("knows a colour again after the bank", function()
    local follower, wear = carrying(RED, {})
    local red = follower.update()
    wear(PLAIN, {})
    assert.are.equal(red, wear(RED, {}))
  end)
end)
