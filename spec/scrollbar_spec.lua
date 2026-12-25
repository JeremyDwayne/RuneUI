local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")
local scrollbar = require("src/ui/scrollbar")

describe("scrollbar", function()
  before_each(fake.reset)

  it("snaps a scroll to whole rows in the way it moved, so a step smaller than a row still moves", function()
    assert.are.same(
      { 44, 0, 88, 44 },
      { scrollbar.snap(32, 0, 44), scrollbar.snap(12, 44, 44), scrollbar.snap(88, 88, 44), scrollbar.snap(60, 88, 44) }
    )
  end)

  it("scrolls by its arrows, a click beside its thumb, the wheel, and a drag wherever the mouse goes", function()
    local root = fake.component()
    root.width, root.height = 1710, 1041
    local layer = draw.new(ui.Layer, root)
    draw.pos(layer, 300, 100)
    draw.size(layer, 216, 96)
    -- Between two arrows 16 px tall its track has 64 px and its thumb 32, so a drag scrolls 3 px for each of its own.
    local scroll, bar = 0, nil
    bar = scrollbar.create(layer, 200, 0, 96, function(to)
      scroll = bar.set(to, 192)
    end)
    bar.grip(layer, 200, 0)
    bar.set(0, 192)
    local function click(y)
      mouse.to(508, 100 + y)
      mouse.down()
      mouse.up()
      return scroll
    end
    local function pull(y, toY)
      mouse.pull(508, 100 + y, 900, 100 + toY, grab.follow)
      return scroll
    end
    assert.are.same({ 32, 0, 96, 0 }, { click(88), click(8), click(70), click(20) })
    mouse.to(508, 120)
    mouse.wheel(1)
    -- That took the thumb from under the mouse, where a click is now beside it.
    assert.are.same({ 48, 0 }, { scroll, click(20) })
    assert.are.equal(30, pull(40, 50))
    mouse.to(20, 1000)
    grab.follow()
    mouse.up()
    assert.are.equal(96, scroll)
    assert.are.equal(66, pull(60, 50))
    assert.is_true(grab.cancel())
    mouse.to(20, 20)
    grab.follow()
    assert.are.same({ 66, false }, { scroll, grab.cancel() })
  end)
end)
