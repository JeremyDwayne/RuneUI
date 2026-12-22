local healthcolour = require("src/lib/healthcolour")

local function anything(value)
  return value
end

-- A part's marks as "percent colour" each.
local function marks(value, part)
  local out = {}
  for i, mark in ipairs(value[part]) do
    out[i] = mark.at .. " " .. mark.colour
  end
  return out
end

describe("healthcolour", function()
  it("reads the marks it can use from the highest percent down, and nothing with a part left without one", function()
    local function check(colour)
      return colour ~= "plaid" and colour or nil
    end
    local saved = {
      on = true,
      left = {
        { at = 20, colour = "red" },
        { at = 100, colour = "black" },
        { at = 50, colour = "plaid" },
        { at = 20, colour = "gold" },
        { at = 101, colour = "gold" },
        { at = 2.5, colour = "gold" },
        "gold",
      },
      missing = { { at = 100, colour = "default" } },
    }
    local value = healthcolour.read(saved, check)
    assert.are.same({ "100 black", "20 red" }, marks(value, "left"))
    assert.are.same({ true, { "100 default" } }, { value.on, marks(value, "missing") })
    assert.is_nil(healthcolour.read({ on = true, left = saved.left }, check))
    assert.is_nil(healthcolour.read("red", check))
  end)

  it("keeps the most marks a part takes", function()
    local saved = { left = {}, missing = { { at = 0, colour = "red" } } }
    for i = 1, 9 do
      saved.left[i] = { at = i, colour = "red" }
    end
    assert.are.equal(healthcolour.MOST, #healthcolour.read(saved, anything).left)
  end)

  it(
    "adds, moves, paints and removes a part's mark in a new value, moving it no further than its neighbours",
    function()
      local value = healthcolour.new("black", "red")
      local three, i = healthcolour.add(value, "left", 60, "gold")
      local function moved(...)
        return marks(healthcolour.move(three, "left", ...), "left")
      end
      assert.are.same({ 2, { "100 black", "60 gold", "20 red" } }, { i, marks(three, "left") })
      assert.are.same({ "100 black", "99 gold", "20 red" }, moved(2, 100))
      assert.are.same({ "100 black", "21 gold", "20 red" }, moved(2, 0))
      assert.are.same({ "100 black", "60 gold", "0 red" }, moved(3, -4))
      assert.are.same({ "100 black", "60 blue", "20 red" }, marks(healthcolour.paint(three, "left", 2, "blue"), "left"))
      assert.are.same({ "60 gold", "20 red" }, marks(healthcolour.remove(three, "left", 1), "left"))
      assert.are.same({ 21, 99 }, { healthcolour.range(three, "left", 2) })
      assert.are.equal(three, healthcolour.move(three, "left", 2, 60))
      assert.are.equal(three, healthcolour.turn(three, true))
      assert.are.same({ "100 black", "20 red" }, marks(value, "left"))
      assert.are.same({ "100 black", "60 gold", "20 red" }, marks(three, "left"))
      local both = healthcolour.add(three, "missing", 12, "red")
      assert.are.same({ "100 default", "12 red" }, marks(both, "missing"))
      assert.are.equal(three.left, both.left)
    end
  )
end)
