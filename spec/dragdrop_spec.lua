local fake = require("spec/support/fake_ui")
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")

-- A drag helper over one 30px icon at 100, 50, recording what it reports.
local function setup()
  local layer = fake.component()
  local seen = { finished = 0 }
  local drag = dragdrop.create(layer, 15, {
    press = function()
      return true
    end,
    ghost = function(item)
      return { icon = item.icon, initials = "" }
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
  local item = { edge = fake.component(layer), x = 100, y = 50, size = 30, icon = 13309 }
  item.edge:SetPos(100, 50)
  item.edge:SetSize(30, 30)
  drag.attach(item)
  fake.mouse.x = 105
  fake.mouse.y = 55
  fake.hook(item.edge, "ONCLICK", 5, 5)
  return drag, item, seen
end

describe("dragdrop", function()
  before_each(fake.reset)

  it("reports a click when released without moving", function()
    local _, item, seen = setup()
    fake.hook(item.edge, "ONRELEASE")
    assert.are.same({ true, nil, false }, { seen.clicked, seen.dropped, seen.started == true })
    assert.are.equal(1, seen.finished)
  end)

  it("keeps a grab area far larger than the icon centred under the cursor while dragging", function()
    local drag, item, seen = setup()
    fake.mouse.x = 145
    drag.follow()
    assert.is_true(seen.started)
    assert.are.same({ 145, 55 }, seen.at)
    local e = item.edge
    assert.are.equal(0, e.alpha)
    assert.is_true(e.x <= 145 - 60 and e.x + e.width >= 145 + 60)
    assert.is_true(e.y <= 55 - 60 and e.y + e.height >= 55 + 60)
    assert.is_not_nil(fake.find(function(_, d)
      return d.sprite == 13309
    end))
  end)

  it("drops at the cursor and puts the icon's hit area back", function()
    local drag, item, seen = setup()
    fake.mouse.x = 145
    fake.mouse.y = 90
    drag.follow()
    fake.hook(item.edge, "ONRELEASE")
    assert.are.same({ 145, 90 }, seen.dropped)
    assert.are.same(
      { 100, 50, 30, 30, 1 },
      { item.edge.x, item.edge.y, item.edge.width, item.edge.height, item.edge.alpha }
    )
    assert.are.equal(1, seen.finished)
    assert.is_nil(fake.find(function(_, d)
      return d.sprite == 13309
    end))
  end)

  it("draws an outline round a swap target, a line before an insert slot, and nothing for no target", function()
    local layer = fake.component()
    local feedback = dragdrop.feedback(layer, 30, 3)
    local function shownAccent()
      local n = 0
      for _, c in ipairs(fake.created) do
        if c.parent == layer and c.rgb == draw.WINDOW.accent and fake.shown(c) then
          n = n + 1
        end
      end
      return n
    end
    assert.are.equal(0, shownAccent())
    feedback.show({ kind = "swap", index = 2 }, 100, 50)
    assert.are.equal(4, shownAccent())
    feedback.show({ kind = "insert", index = 2 }, 100, 50)
    assert.are.equal(1, shownAccent())
    local line = fake.find(function(c, d)
      return c.parent == layer and d.rgb == draw.WINDOW.accent
    end)
    assert.are.same({ 97, 46, 2, 38 }, { line.x, line.y, line.width, line.height })
    feedback.show(nil)
    assert.are.equal(0, shownAccent())
  end)

  it("puts back an icon whose release never came as the next one is pressed", function()
    local drag, item, seen = setup()
    fake.mouse.x = 145
    drag.follow()
    local other = { edge = fake.component(), x = 0, y = 0, size = 30 }
    drag.attach(other)
    fake.hook(other.edge, "ONCLICK", 5, 5)
    assert.are.same({ 100, 30, 1, 1 }, { item.edge.x, item.edge.width, item.edge.alpha, seen.finished })
  end)

  it("cancels without dropping and makes no writes while idle or held still", function()
    local drag, item, seen = setup()
    fake.mouse.x = 145
    drag.follow()
    fake.writes = 0
    drag.follow()
    assert.are.equal(0, fake.writes)
    drag.cancel()
    assert.are.same({ nil, 1, 100 }, { seen.dropped, seen.finished, item.edge.x })
    fake.writes = 0
    drag.follow()
    assert.are.equal(0, fake.writes)
  end)
end)
