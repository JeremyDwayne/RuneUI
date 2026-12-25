local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local view = require("src/elements/view")

local label = samples.label

-- The tooltip's panel layer: the shown component on root 240 wide.
local function tooltipLayer(root)
  return fake.find(function(_, d)
    return d.parent == root and d.width == 240
  end)
end

describe("tooltip", function()
  -- The layer of the element the items are on.
  local item
  before_each(function()
    fake.reset()
    item = fake.component()
    item:SetPos(0, 0)
  end)

  it("shows a hovered item's tooltip only while Shift is held when made for the HUD", function()
    local root = fake.component()
    local tooltip = view.tooltip(root, true)
    local edge = fake.component()
    local shows = 0
    local hover = tooltip.hover({ { edge = edge } }, function()
      shows = shows + 1
      tooltip.show({ title = "Stunned" }, item, 0, 300, 42)
    end)
    fake.hook(edge, "ONMOUSEOVER")
    assert.are.same({ 0, nil }, { shows, hover.index })
    tooltip.shift(true)
    assert.are.same({ 1, 1 }, { shows, hover.index })
    assert.is_not_nil(tooltipLayer(root))
    tooltip.shift(false)
    assert.are.same({ nil, nil }, { hover.index, tooltipLayer(root) })
    tooltip.shift(true)
    fake.hook(edge, "ONMOUSELEAVE")
    tooltip.shift(false)
    tooltip.shift(true)
    assert.are.equal(2, shows)
  end)

  it("keeps the next item's tooltip when the cursor leaves the last one after entering it", function()
    local root = fake.component()
    local tooltip = view.tooltip(root, true)
    local a, b = fake.component(), fake.component()
    local function hover(edge)
      return tooltip.hover({ { edge = edge } }, function()
        tooltip.show({ title = "Stunned" }, item, 0, 300, 42)
      end)
    end
    local hoverA, hoverB = hover(a), hover(b)
    tooltip.shift(true)
    fake.hook(a, "ONMOUSEOVER")
    fake.hook(b, "ONMOUSEOVER")
    fake.hook(a, "ONMOUSELEAVE")
    assert.are.same({ nil, 1 }, { hoverA.index, hoverB.index })
    assert.is_not_nil(tooltipLayer(root))
    tooltip.shift(false)
    assert.are.same({ nil, nil }, { hoverB.index, tooltipLayer(root) })
  end)

  it("forgets an item as the cursor enters another over it, so a redraw never brings its tooltip back", function()
    local root = fake.component()
    local tooltip = view.tooltip(root, true)
    local under, over = fake.component(), fake.component()
    local hoverUnder = tooltip.hover({ { edge = under } }, function() end)
    local hoverOver = tooltip.hover({ { edge = over } }, function() end)
    tooltip.shift(true)
    fake.hook(under, "ONMOUSEOVER")
    fake.hook(over, "ONMOUSEOVER")
    assert.are.same({ nil, 1 }, { hoverUnder.index, hoverOver.index })
    tooltip.shift(false)
    assert.are.same({ nil, nil }, { hoverUnder.index, hoverOver.index })
  end)

  it("splits a tooltip's description into paragraphs at <br>, sized to their lines", function()
    local root = fake.component()
    local tooltip = view.tooltip(root)
    local first = "The power of Zamorak's flames causes a delayed eruption of chaos fire."
    tooltip.show(
      { title = "Flames of Zamorak", left = "Debuff on you", info = first .. "<br>Melts shields." },
      item,
      0,
      300,
      42
    )
    local a = label(first)
    local b = label("Melts shields.")
    assert.is_true(b.y >= a.y + 2 * 14)
    local twoParagraphs = tooltipLayer(root).height
    tooltip.show({ title = "Flames of Zamorak", left = "Debuff on you", info = "Melts shields." }, item, 0, 300, 42)
    assert.is_nil(label(first))
    assert.are.equal(twoParagraphs - 2 * 14 - 4, tooltipLayer(root).height)
  end)

  it("shows only the name and the status row for an effect with no description", function()
    local root = fake.component()
    local tooltip = view.tooltip(root)
    tooltip.show({ title = "Stunned", left = "Debuff on you", right = "4s", info = "Stuck." }, item, 0, 300, 42)
    tooltip.show({ title = "Stunned", left = "Debuff on you", right = "4s" }, item, 0, 300, 42)
    assert.is_nil(label("Stuck."))
    assert.are.equal(40, tooltipLayer(root).height)
  end)

  it("leaves out the status row when it has neither end", function()
    local root = fake.component()
    local tooltip = view.tooltip(root)
    tooltip.show({ title = "Command Skeleton Warrior", info = "Rage.", foot = "Ready" }, item, 0, 300, 42)
    assert.are.equal(24 + 4, label("Rage.").y)
    tooltip.show(
      { title = "Command Skeleton Warrior", left = "Cooldown 30s", info = "Rage.", foot = "Ready" },
      item,
      0,
      300,
      42
    )
    assert.are.equal(24 + 14 + 4, label("Rage.").y)
  end)

  it("lists the key's colours under the description, and drops them for the next item", function()
    local root = fake.component()
    local tooltip = view.tooltip(root)
    tooltip.show({ title = "Necrosis", info = "Stacks." }, item, 0, 300, 6)
    local bare = tooltipLayer(root).height
    local key = { { rgb = 0x9b59d0, label = "Builds" }, { rgb = 0xffb000, label = "Marker", mark = true } }
    tooltip.show({ title = "Necrosis", info = "Stacks.", key = key }, item, 0, 300, 6)
    assert.are.equal(bare + 2 * 6 + 2 * 15, tooltipLayer(root).height)
    assert.are.equal(15, label("Marker").y - label("Builds").y)
    tooltip.show({ title = "Necrosis", info = "Stacks." }, item, 0, 300, 6)
    assert.are.same({ bare, nil }, { tooltipLayer(root).height, label("Builds") })
  end)

  it("makes no client writes when the tooltip is shown again at the same icon", function()
    local tooltip = view.tooltip(fake.component())
    local content = { title = "Sunshine", left = "Cooldown 60s", info = "Boosts damage.<br>Lasts 30s.", foot = "Ready" }
    tooltip.show(content, item, 100, 300, 42)
    fake.writes = 0
    tooltip.show(content, item, 100, 300, 42)
    assert.are.equal(0, fake.writes)
  end)

  it("moves the tooltip to the front once shown, never while hidden", function()
    local tooltip = view.tooltip(fake.component())
    tooltip.show({ title = "Sunshine", key = { { rgb = 0x9b59d0, label = "Builds" } } }, item, 100, 300, 42)
    assert.is_nil(fake.find(function(_, d)
      return d.undrawn
    end))
    assert.is_not_nil(fake.find(function(_, d)
      return d.fronted and d.width == 240
    end))
  end)

  it("draws a cooldown's Ready line after a buff's tooltip showed first", function()
    local tooltip = view.tooltip(fake.component())
    tooltip.show({ title = "Sunshine", left = "Buff", right = "20s" }, item, 100, 300, 42)
    tooltip.show({ title = "Finger of Death", right = "Key 4", foot = "Ready" }, item, 100, 300, 42)
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "Ready" and not d.undrawn
    end))
  end)

  it("keeps the tooltip inside the screen's side edges", function()
    local root = fake.component()
    root:SetSize(1000, 800)
    local tooltip = view.tooltip(root)
    local function layerX()
      return tooltipLayer(root).x
    end
    tooltip.show({ title = "Sunshine" }, item, 950, 300, 42)
    assert.are.equal(760, layerX())
    tooltip.show({ title = "Sunshine" }, item, -20, 300, 42)
    assert.are.equal(0, layerX())
  end)
end)
