local fake = require("spec/support/fake_ui")
local placepicker = require("src/ui/placepicker")
local samples = require("spec/support/samples")

describe("placepicker", function()
  before_each(fake.reset)

  -- The picker called name, with the places picked in it. press(column, row) clicks a square, from 0 each.
  local function open(name, square)
    local picked = {}
    local show = placepicker.create(fake.component(), 0, 0, name, function(place)
      picked[#picked + 1] = place
    end)
    local hit = fake.find(function(c)
      return fake.hasHook(c, "ONCLICK")
    end)
    return show,
      picked,
      function(column, row)
        fake.hook(hit, "ONCLICK", column * square + 4, row * square + 4)
      end
  end

  it("picks the place under the click, and nothing where there is no place", function()
    local _, inside, press = open("inside", 20)
    press(0, 0)
    press(1, 1)
    press(2, 2)
    assert.are.same({ 1, 5, 9 }, inside)
    -- One round a cell has none in the middle, and one for tags none at its corners.
    fake.reset()
    local _, outside, pressOutside = open("outside", 20)
    pressOutside(1, 1)
    pressOutside(2, 1)
    assert.are.same({ 6 }, outside)
    fake.reset()
    local _, tags, pressTags = open("tags", 14)
    pressTags(0, 0)
    pressTags(1, 0)
    pressTags(1, 1)
    pressTags(4, 3)
    assert.are.same({ "top1", "in1", "right3" }, tags)
  end)

  it("marks the chosen place dark gold in a thin gold edge, with a dot and no bright fill", function()
    local show = open("inside", 20)
    show(3)
    local canvas = fake.find(function(_, d)
      return d.rects ~= nil
    end)
    local drawn = {}
    for _, r in ipairs(canvas.rects) do
      -- What is inside the square at the top right.
      if r.x >= 40 and r.y < 18 then
        drawn[#drawn + 1] = { r.w, r.rgba >> 8 }
      end
    end
    assert.are.same(
      { { 18, samples.windowRgb("accent") }, { 16, samples.windowRgb("pick") }, { 10, samples.windowRgb("accent") } },
      drawn
    )
    fake.writes = 0
    show(3)
    assert.are.equal(0, fake.writes)
  end)
end)
