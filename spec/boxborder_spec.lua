local fake = require("spec/support/fake_ui")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local samples = require("spec/support/samples")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local RED = 0xff0000
local ROUNDED, SQUARE = tileborder.HUD.rounded, tileborder.HUD.square
local INK = { [draw.opaque(0x000000)] = "#", [draw.opaque(ROUNDED.colour)] = "o", [draw.opaque(RED)] = "r" }

-- The border shown on layer, or nil.
local function shown(layer)
  return fake.find(function(c, d)
    return c.parent == layer and d.rects ~= nil and fake.shown(c)
  end)
end

-- canvas's pixels as rows of characters, INK's for its colours and "." for none.
local function pixels(canvas)
  local rows = {}
  for y = 1, canvas.height do
    rows[y] = {}
    for x = 1, canvas.width do
      rows[y][x] = "."
    end
  end
  for _, r in ipairs(canvas.rects) do
    for y = r.y + 1, r.y + r.h do
      for x = r.x + 1, r.x + r.w do
        rows[y][x] = assert(INK[r.rgba])
      end
    end
  end
  for y, row in ipairs(rows) do
    rows[y] = table.concat(row)
  end
  return rows
end

describe("boxborder", function()
  local layer, border
  before_each(function()
    fake.reset()
    layer = fake.component()
    border = boxborder.create(layer)
    border.cover()
  end)

  it("draws a light line inside a dark one with the corners cut", function()
    assert.are.equal(2, border.place(0, 0, 12, 9, ROUNDED))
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
    }, pixels(shown(layer)))
  end)

  it("draws either shape in the colour and width asked for, up to a quarter of its box", function()
    assert.are.equal(2, border.place(0, 0, 9, 8, tileborder.new(RED, 5, false)))
    assert.are.same({
      "rrrrrrrrr",
      "rrrrrrrrr",
      "rr.....rr",
      "rr.....rr",
      "rr.....rr",
      "rr.....rr",
      "rrrrrrrrr",
      "rrrrrrrrr",
    }, pixels(shown(layer)))
    -- The black under it stays inside the corners a rounded one cuts.
    local black = border.parts[1]
    assert.are.same({ 1, 1, 7, 6 }, { black.x, black.y, black.width, black.height })
    -- None is under a see-through line, which would show it in two tones.
    border.place(0, 0, 20, 20, tileborder.new(colour.with(RED, 50), 4, false))
    assert.are.same({ 4, 4, 12, 12 }, { black.x, black.y, black.width, black.height })
    assert.are.equal(3, border.place(0, 0, 12, 12, tileborder.new(RED, 2, false, true)))
    assert.are.same({ "..########..", ".##rrrrrr##.", "##rrrrrrrr##", "#rr......rr#" }, {
      table.unpack(pixels(shown(layer)), 1, 4),
    })
    assert.are.same({ 2, 1, 1, 8 }, {
      boxborder.widest(8, false),
      boxborder.widest(8, true),
      boxborder.widest(3, true),
      boxborder.widest(200, true),
    })
  end)

  it("draws a square line round a box under 8 px, and none with no width, nor the black under it", function()
    assert.are.equal(2, border.place(0, 0, 20, 8, ROUNDED))
    assert.are.equal(1, border.place(0, 0, 20, 7, ROUNDED))
    assert.are.equal(("#"):rep(20), pixels(shown(layer))[1])
    assert.are.equal(1, border.place(0, 0, 20, 20, tileborder.new(RED, 0, false, true)))
    for _, part in ipairs(border.parts) do
      assert.is_false(fake.shown(part))
    end
  end)

  it("stays hidden through a place, and writes nothing for the one it has", function()
    border.place(0, 0, 20, 8, ROUNDED)
    assert.is_not_nil(shown(layer))
    border.show(false)
    fake.writes = 0
    border.place(0, 0, 20, 8, ROUNDED)
    assert.are.same({ 0, nil }, { fake.writes, shown(layer) })
  end)

  it("draws a frame's and a bar's as the look asks, and a frame's own", function()
    local root = fake.component()
    local elements = view.resourceBars(root)
    elements.target = view.targetFrame(root)
    elements.target.update({ id = 1, name = "Vorago", fill = 0.5, valueText = "50%" })
    elements.resource.show({ fill = 0.6, text = "60%" })
    local function drawn(hud, frame)
      local look = samples.look({ hudBorder = hud, targetBorder = frame })
      elements.target.setLook(look)
      elements.resource.setLook(look)
      local out = {}
      for i, element in ipairs({ elements.target, elements.resource }) do
        local canvas = shown(element.layer)
        local width = element.layer.width // 2
        out[i] = canvas and pixels(canvas)[2]:sub(width, width) or "none"
      end
      return out
    end
    local red = tileborder.new(RED, 2, false)
    assert.are.same({ "o", "o" }, drawn(ROUNDED))
    assert.are.same({ ".", "o" }, drawn(ROUNDED, SQUARE))
    assert.are.same({ "o", "r" }, drawn(red, ROUNDED))
    assert.are.same({ "none", "o" }, drawn(ROUNDED, tileborder.new(RED, 0, false)))
  end)
end)
