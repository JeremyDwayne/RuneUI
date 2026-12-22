local healthcolour = require("src/lib/healthcolour")

local function anything(value)
  return value
end

-- A value's marks as "percent colour" each.
local function marks(value)
  local out = {}
  for i, mark in ipairs(value.marks) do
    out[i] = mark.at .. " " .. mark.colour
  end
  return out
end

describe("healthcolour", function()
  it("reads the marks it can use from the highest percent down, and nothing with too few to blend", function()
    local function check(colour)
      return colour ~= "plaid" and colour or nil
    end
    local saved = {
      on = true,
      marks = {
        { at = 20, colour = "red" },
        { at = 100, colour = "black" },
        { at = 50, colour = "plaid" },
        { at = 20, colour = "gold" },
        { at = 101, colour = "gold" },
        { at = 2.5, colour = "gold" },
        "gold",
      },
    }
    local value = healthcolour.read(saved, check)
    assert.are.same({ true, false, { "100 black", "20 red" } }, { value.on, value.missing, marks(value) })
    assert.is_nil(healthcolour.read({ on = true, marks = { { at = 20, colour = "red" } } }, check))
    assert.is_nil(healthcolour.read("red", check))
  end)

  it("keeps the most marks it takes", function()
    local saved = { marks = {} }
    for i = 1, 9 do
      saved.marks[i] = { at = i, colour = "red" }
    end
    assert.are.equal(healthcolour.MOST, #healthcolour.read(saved, anything).marks)
  end)

  it("adds, moves, paints and removes a mark in a new value, moving one no further than its neighbours", function()
    local value = healthcolour.new("black", "red")
    local three, i = healthcolour.add(value, 60, "gold")
    assert.are.same({ 2, { "100 black", "60 gold", "20 red" } }, { i, marks(three) })
    assert.are.same({ "100 black", "99 gold", "20 red" }, marks(healthcolour.move(three, 2, 100)))
    assert.are.same({ "100 black", "21 gold", "20 red" }, marks(healthcolour.move(three, 2, 0)))
    assert.are.same({ "100 black", "60 gold", "0 red" }, marks(healthcolour.move(three, 3, -4)))
    assert.are.same({ "100 black", "60 blue", "20 red" }, marks(healthcolour.paint(three, 2, "blue")))
    assert.are.same({ "60 gold", "20 red" }, marks(healthcolour.remove(three, 1)))
    assert.are.same({ 21, 99 }, { healthcolour.range(three, 2) })
    assert.are.equal(three, healthcolour.move(three, 2, 60))
    assert.are.equal(three, healthcolour.set(three, "missing", false))
    assert.are.same({ "100 black", "20 red" }, marks(value))
    assert.are.same({ "100 black", "60 gold", "20 red" }, marks(three))
  end)
end)
