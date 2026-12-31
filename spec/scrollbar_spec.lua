local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")
local scrollbar = require("src/ui/scrollbar")

describe("scrollbar", function()
  -- A scrollbar for a view 96 px tall over 192 px, in rows step tall, on a layer at 300, 100. Between two arrows 16 px
  -- tall its track has 64 px and its thumb 32, so a drag scrolls 3 px for each of its own. Returns { scroll, bar },
  -- where it is scrolled to and the scrollbar.
  local function create(step)
    local root = fake.component()
    root.width, root.height = 1710, 1041
    local layer = draw.new(ui.Layer, root)
    draw.pos(layer, 300, 100)
    draw.size(layer, 216, 96)
    local view = {}
    view.bar = scrollbar.create(layer, 200, 0, 96, function(to)
      view.scroll = view.bar.set(to, 192)
    end, step)
    view.bar.grip(layer, 200, 0)
    view.scroll = view.bar.set(0, 192)
    return view
  end

  -- How far down its track each piece of the thumb starts, and where the last ends, or nil while it is hidden.
  local function thumb()
    local tops = {}
    for i, name in ipairs({ "SCROLLBAR_DRAGGER_V2_0", "SCROLLBAR_DRAGGER_V2_1", "SCROLLBAR_DRAGGER_V2_2" }) do
      local piece = fake.find(function(c)
        return c.sprite == id.Sprite[name] and fake.shown(c)
      end)
      if piece == nil then
        return nil
      end
      assert(i == 1 or piece.y == tops[i] + 16, "a gap in the thumb")
      tops[i], tops[i + 1] = piece.y - 16, piece.y - 16 + piece.height
    end
    return tops
  end

  before_each(fake.reset)

  it("leaves the mouse what is under the part of its thumb that a layer it is in cuts off", function()
    local root = fake.component()
    root.width, root.height = 1710, 1041
    local under, clicked = draw.hitArea(draw.rect(root, 0, 300, 140, 216, 60)), false
    draw.on(under, "ONCLICK", function()
      clicked = true
    end)
    local page = draw.new(ui.Layer, root)
    draw.pos(page, 300, 100)
    draw.size(page, 216, 40)
    local bar = scrollbar.create(page, 200, 0, 96, function() end)
    bar.grip(page, 200, 0)
    bar.set(0, 192)
    mouse.to(508, 125)
    mouse.to(508, 145)
    mouse.down()
    assert.is_true(clicked)
  end)

  it("scrolls by its arrows, a click beside its thumb, the wheel, and a drag wherever the mouse goes", function()
    local view = create()
    local function click(y)
      mouse.to(508, 100 + y)
      mouse.down()
      mouse.up()
      return view.scroll
    end
    local function pull(y, toY)
      mouse.pull(508, 100 + y, 900, 100 + toY, grab.follow)
      return view.scroll
    end
    assert.are.same({ 32, 0, 96, 0 }, { click(88), click(8), click(70), click(20) })
    mouse.to(508, 120)
    mouse.wheel(1)
    -- That took the thumb from under the mouse, where a click is now beside it.
    assert.are.same({ 48, 0 }, { view.scroll, click(20) })
    assert.are.equal(30, pull(40, 50))
    mouse.to(20, 1000)
    grab.follow()
    mouse.up()
    assert.are.equal(96, view.scroll)
    assert.are.equal(66, pull(60, 50))
    assert.is_true(grab.cancel())
    mouse.to(20, 20)
    grab.follow()
    assert.are.same({ 66, false }, { view.scroll, grab.cancel() })
  end)

  it("moves a row for an arrow, which scrolls by less than one", function()
    local view = create(48)
    for _, each in ipairs({ { 88, 48 }, { 88, 96 }, { 8, 48 } }) do
      mouse.to(508, 100 + each[1])
      mouse.down()
      mouse.up()
      assert.are.equal(each[2], view.scroll)
    end
  end)

  it("keeps a held thumb with the cursor over whole rows, each at one place, and puts it on one once let go", function()
    local view = create(48)
    local rows, tops = {}, {}
    mouse.pull(508, 130, 900, 130, grab.follow)
    -- A pixel at a time off the scrollbar, down and back up.
    for _, y in ipairs({ 4, 7, 8, 9, 12, 23, 24, 25, 24, 23, 12, 9, 8, 7, 4 }) do
      mouse.to(900 + y % 2, 130 + y)
      grab.follow()
      rows[#rows + 1], tops[#tops + 1] = view.scroll // 48, thumb()[1]
    end
    assert.are.same({ 0, 0, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 0, 0 }, rows)
    assert.are.same({ 4, 7, 8, 9, 12, 23, 24, 25, 24, 23, 12, 9, 8, 7, 4 }, tops)
    mouse.to(900, 142)
    mouse.up()
    assert.are.same({ 48, { 16, 21, 43, 48 } }, { view.scroll, thumb() })
  end)

  it("hides its thumb and lets go of it once everything fits", function()
    local view = create(48)
    mouse.pull(508, 130, 900, 135, grab.follow)
    view.bar.set(0, 96)
    assert.are.same({ false }, { grab.cancel(), thumb() })
    mouse.to(508, 130)
    mouse.down()
    assert.is_false(grab.cancel())
  end)
end)
