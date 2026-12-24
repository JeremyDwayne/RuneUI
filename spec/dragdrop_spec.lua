local fake = require("spec/support/fake_ui")
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")

-- A clear hit area 30px square at x, 50 on layer, as a src/ui/dragdrop item with the icon 13309.
local function item(layer, x)
  local it = { edge = draw.rect(layer, 0, x, 50, 30, 30), box = { x = x, y = 50, w = 30, h = 30 }, icon = 13309 }
  it.edge.alpha = 0
  return it
end

-- Drags for one item at 100, 50, pressed at 105, 55. seen records what they report. Returns the drags, the item, seen
-- and the layer.
local function setup()
  local layer = fake.component()
  local seen = { finished = 0 }
  local drag = dragdrop.create(layer, 15, {
    ghost = function(held)
      return { icon = held.icon, initials = "" }
    end,
    start = function()
      seen.started = true
    end,
    move = function(_, x, y)
      seen.at = { x, y }
    end,
    drop = function(_, x, y)
      seen.dropped = { x, y }
    end,
    click = function()
      seen.clicked = true
    end,
    finish = function()
      seen.finished = seen.finished + 1
    end,
  })
  local it = item(layer, 100)
  drag.attach(it)
  fake.mouse.x, fake.mouse.y = 105, 55
  fake.hook(it.edge, "ONCLICK", 5, 5)
  return drag, it, seen, layer
end

describe("dragdrop", function()
  before_each(fake.reset)

  it("reports a click when released without moving", function()
    local _, it, seen = setup()
    fake.hook(it.edge, "ONRELEASE")
    assert.are.same({ true, nil, nil, 1 }, { seen.clicked, seen.dropped, seen.started, seen.finished })
  end)

  it("keeps a grab area far larger than the icon centred under the cursor while dragging", function()
    local drag, it, seen = setup()
    fake.mouse.x = 145
    drag.follow()
    assert.is_true(seen.started)
    assert.are.same({ 145, 55 }, seen.at)
    local e = it.edge
    assert.is_true(e.x <= 145 - 60 and e.x + e.width >= 145 + 60)
    assert.is_true(e.y <= 55 - 60 and e.y + e.height >= 55 + 60)
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == 13309
    end))
  end)

  it("drops at the cursor and puts the icon's hit area back", function()
    local drag, it, seen = setup()
    fake.mouse.x, fake.mouse.y = 145, 90
    drag.follow()
    fake.hook(it.edge, "ONRELEASE")
    assert.are.same({ 145, 90 }, seen.dropped)
    assert.are.same({ 100, 50, 30, 30 }, { it.edge.x, it.edge.y, it.edge.width, it.edge.height })
    assert.are.equal(1, seen.finished)
    assert.is_nil(fake.find(function(_, d)
      return d.sprite == 13309
    end))
  end)

  it("draws an outline round a swap target, a line before an insert slot, and nothing for no target", function()
    local layer = fake.component()
    local show = dragdrop.feedback(layer)
    local box = { x = 100, y = 50, w = 30, h = 20 }
    -- What shows in the accent colour, each { x, y, w, h }.
    local function marks()
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.parentOf(c) == layer and c.rgb == draw.WINDOW.accent and fake.shown(c) then
          out[#out + 1] = { c.x, c.y, c.width, c.height }
        end
      end
      return out
    end
    assert.are.same({}, marks())
    show({ kind = "swap", index = 2 }, box)
    assert.are.equal(4, #marks())
    show({ kind = "insert", index = 2 }, box)
    assert.are.same({ { 98, 46, 2, 28 } }, marks())
    show(nil)
    assert.are.same({}, marks())
  end)

  it("puts back an icon whose release never came as the next one is pressed", function()
    local drag, it, seen, layer = setup()
    fake.mouse.x = 145
    drag.follow()
    local other = item(layer, 0)
    drag.attach(other)
    fake.hook(other.edge, "ONCLICK", 5, 5)
    assert.are.same({ 100, 30, 1 }, { it.edge.x, it.edge.width, seen.finished })
  end)

  it("cancels without dropping and makes no writes while idle or held still", function()
    local drag, it, seen = setup()
    fake.mouse.x = 145
    drag.follow()
    fake.writes = 0
    drag.follow()
    assert.are.equal(0, fake.writes)
    assert.is_true(drag.cancel())
    assert.are.same({ nil, 1, 100 }, { seen.dropped, seen.finished, it.edge.x })
    fake.writes = 0
    drag.follow()
    assert.are.same({ 0, false }, { fake.writes, drag.cancel() })
  end)
end)
