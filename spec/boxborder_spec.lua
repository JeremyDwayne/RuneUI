local fake = require("spec/support/fake_ui")
local boxborder = require("src/elements/boxborder")
local draw = require("src/ui/draw")
local samples = require("spec/support/samples")
local view = require("src/elements/view")

local DARK, LIGHT = draw.opaque(0x000000), draw.opaque(0xa6a6a6)

-- The rounded border shown on layer, or nil.
local function rounded(layer)
  return fake.find(function(c, d)
    return c.parent == layer and d.rects ~= nil and fake.shown(c)
  end)
end

-- canvas's pixels as rows of characters: "#" dark, "o" light, "." none.
local function pixels(canvas)
  local rows = {}
  for y = 1, canvas.height do
    rows[y] = {}
    for x = 1, canvas.width do
      rows[y][x] = "."
    end
  end
  for _, r in ipairs(canvas.rects) do
    assert.is_true(r.rgba == DARK or r.rgba == LIGHT)
    for y = r.y + 1, r.y + r.h do
      for x = r.x + 1, r.x + r.w do
        rows[y][x] = r.rgba == DARK and "#" or "o"
      end
    end
  end
  for y, row in ipairs(rows) do
    rows[y] = table.concat(row)
  end
  return rows
end

describe("boxborder", function()
  before_each(fake.reset)

  it("draws a light line inside a dark one with the corners cut", function()
    local layer = fake.component()
    local border = boxborder.create(layer)
    border.cover()
    assert.are.equal(2, border.place(0, 0, 12, 9, "rounded"))
    assert.are.same({
      "..########..",
      ".##oooooo##.",
      "##o......o##",
      "#o........o#",
      "#o........o#",
      "#o........o#",
      "##o......o##",
      ".##oooooo##.",
      "..########..",
    }, pixels(rounded(layer)))
  end)

  it("keeps the black line for Square and round a box under 8 px, and stays hidden without a write", function()
    local layer = fake.component()
    local border = boxborder.create(layer)
    border.cover()
    for _, case in ipairs({ { 20, 20, "square" }, { 20, 7, "rounded" } }) do
      assert.are.equal(1, border.place(0, 0, table.unpack(case)))
      assert.is_nil(rounded(layer))
    end
    border.place(0, 0, 20, 8, "rounded")
    assert.is_not_nil(rounded(layer))
    border.show(false)
    fake.writes = 0
    border.place(0, 0, 20, 8, "rounded")
    assert.are.same({ 0, nil }, { fake.writes, rounded(layer) })
  end)

  it("rounds a frame and a bar as the look asks, and a frame by a border of its own", function()
    local root = fake.component()
    local elements = view.resourceBars(root)
    elements.target = view.targetFrame(root)
    elements.target.update({ id = 1, name = "Vorago", fill = 0.5, valueText = "50%" })
    elements.resource.show({ fill = 0.6, text = "60%" })
    local function drawn(changes)
      local look = samples.look(changes)
      elements.target.setLook(look)
      elements.resource.setLook(look)
      return { rounded(elements.target.layer) ~= nil, rounded(elements.resource.layer) ~= nil }
    end
    assert.are.same({ true, true }, drawn({ hudBorder = "rounded" }))
    assert.are.same({ false, true }, drawn({ hudBorder = "rounded", border = "square" }))
    assert.are.same({ true, false }, drawn({ hudBorder = "square", border = "rounded" }))
    assert.are.same({ false, true }, drawn({ hudBorder = "rounded", border = "none" }))
  end)
end)
