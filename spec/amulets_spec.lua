local amulets = require("src/amulets")

local PLAIN, RED = 50467, 51051

-- A follower of the amulet worn, with those at pack's slots in the backpack. Returns it and a function that moves the
-- amulets: wear(worn, pack, named, neck) gives the one worn after the slots in the list named changed, and the neck
-- unless neck is false.
local function carrying(worn, pack)
  local follower = amulets.follower()
  local function move(item, held, named, neck)
    local change = { worn = item, neck = neck ~= false, pack = {}, named = {}, maybe = {} }
    for slot = 1, 28 do
      change.pack[slot] = held[slot] or false
    end
    for _, slot in ipairs(named) do
      change.named[slot] = true
    end
    return follower.update(change), change
  end
  move(worn, pack, {})
  return follower, move
end

describe("amulets.follower", function()
  it("tells three amulets of one colour apart as they swap through the backpack", function()
    local follower, wear = carrying(PLAIN, { [5] = PLAIN, [9] = PLAIN })
    local pack = { [5] = PLAIN, [9] = PLAIN }
    local first = follower.update()
    local second = wear(PLAIN, pack, { 5 })
    local third = wear(PLAIN, pack, { 9 })
    assert.is_true(first ~= second and second ~= third and first ~= third)
    assert.are.equal(first, wear(PLAIN, pack, { 5 }))
    assert.are.equal(third, wear(PLAIN, pack, { 5 }))
  end)

  it("follows amulets of one colour through a swap to another colour", function()
    local follower, wear = carrying(PLAIN, { [3] = RED, [7] = PLAIN })
    local first = follower.update()
    local red = wear(RED, { [3] = PLAIN, [7] = PLAIN }, { 3 })
    local second = wear(PLAIN, { [3] = PLAIN, [7] = RED }, { 7 })
    assert.is_true(first ~= second and red.item == RED)
    assert.are.equal(red, wear(RED, { [3] = PLAIN, [7] = PLAIN }, { 7 }))
    assert.are.equal(first, wear(PLAIN, { [3] = RED, [7] = PLAIN }, { 3 }))
  end)

  it("follows a swap by the slot that might have changed while the count of the slots is not known", function()
    local follower, wear = carrying(PLAIN, { [5] = PLAIN })
    local first = follower.update()
    local _, change = wear(PLAIN, { [5] = PLAIN }, { 6 }, false)
    change.neck, change.maybe = true, { [5] = true }
    assert.are_not.equal(first, follower.update(change))
  end)

  it("follows a swap of one colour named over two updates running, and no neck or slot named alone", function()
    local pack = { [5] = PLAIN }
    local follower, wear = carrying(PLAIN, pack)
    local first = follower.update()
    assert.are.equal(first, wear(PLAIN, pack, {}))
    local second = wear(PLAIN, pack, { 5 }, false)
    assert.are_not.equal(first, second)
    assert.are.equal(second, wear(PLAIN, pack, { 5 }, false))
    follower.update()
    assert.are.equal(second, wear(PLAIN, pack, {}))
  end)

  it("keeps the last amulet under another necklace, and follows it to another slot meanwhile", function()
    local follower, wear = carrying(PLAIN, { [9] = PLAIN })
    local first = follower.update()
    assert.are.equal(first, wear(nil, { [5] = PLAIN, [9] = PLAIN }, { 5 }))
    assert.are.equal(first, wear(nil, { [6] = PLAIN, [9] = PLAIN }, { 5, 6 }, false))
    assert.are_not.equal(first, wear(PLAIN, { [6] = PLAIN }, { 9 }))
    assert.are.equal(first, wear(PLAIN, { [6] = PLAIN }, { 6 }))
  end)

  it("keeps the amulet as others of its colour come to the backpack while only other gear changes", function()
    local follower, wear = carrying(PLAIN, {})
    local first = follower.update()
    assert.are.equal(first, wear(PLAIN, { [5] = PLAIN }, { 5 }, false))
  end)

  it("knows a colour again after the bank", function()
    local follower, wear = carrying(RED, {})
    local red = follower.update()
    wear(PLAIN, {}, {})
    assert.are.equal(red, wear(RED, {}, {}))
  end)
end)
