local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local stackbar = require("src/elements/stackbar")

local PURPLE = bardefs.BY_NAME.necrosis.rgb
local EMPTY = draw.COLOURS.emptyBlock

-- A necrosis bar with changes to its settings. Returns it, restyle(changes), and drawn(), which gives the colours
-- filled inside the canvas's edges in order, their widths and how often it was cleared.
local function necrosis(changes)
  local bar = stackbar.create(fake.component(), "necrosis")
  local canvas
  for _, c in ipairs(fake.created) do
    if c.parent == bar.layer then
      canvas = canvas or c
    end
  end
  local fills, widths, clears = {}, {}, 0
  canvas.AddRectangle = function(_, _, _, w, _, rgba)
    if rgba ~= draw.opaque(draw.COLOURS.border) then
      fills[#fills + 1] = rgba >> 8
      widths[#widths + 1] = w
    end
  end
  canvas.Clear = function()
    clears = clears + 1
    fills, widths = {}, {}
  end
  local function restyle(to)
    return bar.setLook(samples.look(nil, { necrosis = to }))
  end
  restyle(changes)
  return bar, restyle, function()
    return fills, widths, clears
  end
end

local function stacks(count, gold)
  return { key = "necrosis", count = count, max = 12, gold = gold, notch = 6, perBlock = 2 }
end

describe("stackbar", function()
  before_each(fake.reset)

  it("turns the whole casts gold and fills a block per two stacks, redrawing once per change", function()
    local bar, _, drawn = necrosis()
    bar.show(stacks(8, 6))
    local fills, _, clears = drawn()
    local gold = bardefs.GOLD
    assert.are.same({ gold, gold, gold, PURPLE, EMPTY, EMPTY }, fills)
    fake.writes = 0
    assert.is_false(bar.show(stacks(8, 6)))
    assert.are.same({ clears, 0 }, { select(3, drawn()), fake.writes })
    bar.show(stacks(8, 0))
    fills, _, clears = drawn()
    assert.are.same({ { PURPLE, PURPLE, PURPLE, PURPLE, EMPTY, EMPTY }, 2 }, { fills, clears })
  end)

  it("draws as one bar filled to its stacks, with the whole casts over them", function()
    local bar, _, drawn = necrosis({ shape = "bar", match = false, width = 122 })
    bar.show(stacks(9, 6))
    local fills, widths = drawn()
    assert.are.same({ { EMPTY, PURPLE, bardefs.GOLD }, { 120, 90, 60 } }, { fills, widths })
  end)

  it("marks one bar at the row's marks, white until the stacks reach them", function()
    local bar, _, drawn = necrosis({ shape = "bar" })
    local function marks(count)
      bar.show({ key = "corruption", count = count, max = 100, gold = 0, marks = { 10, 25 } })
      local fills, widths = drawn()
      local white = 0
      for i, rgb in ipairs(fills) do
        white = white + (rgb == draw.COLOURS.highlight and widths[i] == 2 and 1 or 0)
      end
      return white
    end
    assert.are.same({ 2, 1, 0 }, { marks(9), marks(18), marks(25) })
  end)

  it("takes the changed colour for every filled block at the stacks chosen", function()
    local bar, _, drawn = necrosis({ changeWhen = "above", changeAt = 6 })
    bar.show(stacks(4, 0))
    assert.are.same({ PURPLE, PURPLE, EMPTY, EMPTY, EMPTY, EMPTY }, (drawn()))
    bar.show(stacks(6, 6))
    local white = bardefs.CHANGED
    assert.are.same({ white, white, white, EMPTY, EMPTY, EMPTY }, (drawn()))
  end)

  it("says the next hit is buffed after its count even with its text off", function()
    local bar = necrosis({ height = 14 })
    bar.show({ key = "bow", count = 7, max = 8, gold = 7, words = "next hit" })
    assert.is_not_nil(samples.label("7, next hit"))
    bar.show({ key = "bow", count = 2, max = 8, gold = 0 })
    assert.is_nil(samples.label("2"))
  end)

  it("draws a bar too thin for its words as one bar instead, in place of the words", function()
    local bar, _, drawn = necrosis({ height = 6 })
    bar.show({ key = "bow", count = 7, max = 8, gold = 7, words = "next hit" })
    assert.is_nil(samples.label("7, next hit"))
    local fills, widths = drawn()
    assert.are.same({ EMPTY, PURPLE, bardefs.GOLD }, fills)
    assert.are.equal(widths[1] * 7 // 8, widths[3])
    bar.show({ key = "bow", count = 2, max = 8, gold = 0 })
    assert.are.equal(8, #drawn())
  end)

  it("shows a row's text in place of its count even with its text off", function()
    local bar = necrosis()
    local waiting = { key = "ammoStacks", count = 0, max = 12, gold = 0, text = "28" }
    bar.show(waiting)
    assert.is_not_nil(samples.label("28"))
    fake.writes = 0
    bar.show(waiting)
    assert.are.equal(0, fake.writes)
  end)

  it("grows its layer round a label taller than the bar, keeping the bar where it is placed", function()
    local bar = stackbar.create(fake.component(), "ammoStacks")
    bar.setLook(samples.look(nil, { ammoStacks = { height = 6 } }))
    bar.show({ key = "ammoStacks", count = 3, max = 12, gold = 0, timer = "cooldown", text = "Spore wait 8s" })
    local label = samples.label("Spore wait 8s")
    local layerH = bar.layer.height
    assert.is_true(label.y >= 0 and label.y + label.height <= layerH)
    assert.are.same({ 6, (layerH - 6) // 2 }, { bar.bounds.h, bar.bounds.y })
  end)

  it("fills a timer's blocks in its own colour, striped for a cooldown, and names a count", function()
    local bar = stackbar.create(fake.component(), "ammoStacks")
    bar.setLook(samples.look(nil, { ammoStacks = { timerColour = 0x112233, changeWhen = "above", changeAt = 1 } }))
    local canvas
    for _, c in ipairs(fake.created) do
      canvas = canvas or c.parent == bar.layer and c or nil
    end
    local fills, lines = {}, 0
    canvas.AddRectangle = function(_, _, _, _, _, rgba)
      if rgba ~= draw.opaque(draw.COLOURS.border) then
        fills[#fills + 1] = rgba >> 8
      end
    end
    canvas.AddLine = function()
      lines = lines + 1
    end
    bar.show({ key = "ammoStacks", count = 2, max = 12, gold = 0, timer = "buff", text = "Free cast 2s" })
    assert.are.same({ 0x112233, 0x112233, EMPTY, 0 }, { fills[1], fills[2], fills[3], lines })
    fills = {}
    bar.show({ key = "ammoStacks", count = 2, max = 12, gold = 0, timer = "cooldown", text = "Spore wait 5s" })
    assert.are.same({ bardefs.COOLDOWN, bardefs.COOLDOWN, EMPTY }, { fills[1], fills[2], fills[3] })
    assert.is_true(lines > 0)
    bar.show({ key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" })
    assert.is_not_nil(samples.label("Spore 7"))
  end)

  it("shows its count when asked, and takes a look without a model", function()
    local bar, restyle = necrosis()
    assert.is_true(restyle({ labels = samples.barLabels("necrosis", { value = { on = true } }), height = 16 }))
    bar.show(stacks(7, 6))
    assert.is_not_nil(samples.label("7"))
    assert.are.equal(16, bar.bounds.h)
    restyle({ labels = samples.barLabels("necrosis", {}) })
    assert.is_nil(samples.label("7"))
  end)
end)
