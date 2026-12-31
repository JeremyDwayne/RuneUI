-- The list that opens under a select box: src/ui/picklist, over src/ui/rowlist, whose entries src/ui/listdrag moves.
local fake = require("spec/support/fake_ui")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")
local picklist = require("src/ui/picklist")
local samples = require("spec/support/samples")
local scrollbar = require("src/ui/scrollbar")

-- A window's worth of layer.
local function screen()
  local root = fake.component()
  root:SetSize(1000, 600)
  return root
end

-- A list of n entries called Bar 1 and on, open under a box, each after the first fixed with dots to drag it by, over a
-- last one that adds another. seen has what is picked and the moves asked for.
local function open(n, options)
  local entries, seen = {}, { moved = {} }
  for i = 1, n do
    entries[i] = { id = "bar" .. i, label = "Bar " .. i, moves = i > (options.fixed or 0) }
  end
  entries[n + 1] = {
    label = "+ New bar",
    press = function()
      seen.picked = "new"
    end,
  }
  local list = picklist.create(screen(), { w = 1000, h = 600 })
  options.pick = function(id)
    seen.picked = id
  end
  options.move = function(id, to)
    seen.moved[#seen.moved + 1] = ("%s to %d"):format(id, to)
    for i, entry in ipairs(entries) do
      if entry.id == id then
        table.insert(entries, to, table.remove(entries, i))
        break
      end
    end
    list.show(entries)
  end
  list.open({ x = 20, y = 10, w = 200, h = 26 }, entries, options)
  return list, seen
end

-- The labels of the entries that show, from the top.
local function shown()
  local labels = {}
  fake.find(function(_, d)
    labels[#labels + 1] = d.content and d.content:match("^%+? ?%a+ %a*%d*$") and d.content or nil
    return false
  end)
  return labels
end

-- How many rows down the white outline of the entry being dragged is, or nil.
local function outlined()
  local top = fake.find(function(c)
    return fake.shown(c) and c.rgb == samples.windowRgb("ring") and c.height == 2
  end)
  return top and top.y // 28 + 1
end

-- How many entries have dots to drag them by.
local function dotted()
  local count = 0
  fake.find(function(_, d)
    count = count + (d.rects ~= nil and #d.rects == 6 and 1 or 0)
    return false
  end)
  return count
end

-- Presses the dots of the entry reading label and moves the mouse down by rows, two pixels under where it was in one.
local function hold(label, rows)
  local at = fake.place(fake.parentOf(samples.label(label)))
  local x, y = at.x + 14, at.y + 14
  mouse.pull(x, y, x, y + rows * 28 + 2, grab.follow)
end

describe("picklist", function()
  before_each(fake.reset)

  it("closes on a pick, and runs an entry of its own in place of one", function()
    local list, seen = open(3, { chosen = "bar2", most = 8 })
    assert.is_true(samples.chosen(samples.label("Bar 2")))
    fake.press("Bar 3")
    assert.are.same({ "bar3", false }, { seen.picked, list.isOpen() })
    local _, other = open(3, { most = 8 })
    fake.press("+ New bar")
    assert.are.equal("new", other.picked)
  end)

  it("ticks an entry without picking it", function()
    local on = false
    local list, picked = picklist.create(screen(), { w = 1000, h = 600 }), nil
    local tick = {
      get = function()
        return on
      end,
      set = function(to)
        on = to
      end,
    }
    list.open({ x = 20, y = 10, w = 200, h = 26 }, { { id = "one", label = "One", tick = tick } }, {
      pick = function(id)
        picked = id
      end,
    })
    fake.tick(fake.tickBeside("One"))
    assert.are.same({ true, true }, { on, list.isOpen() })
    assert.is_nil(picked)
  end)

  it("opens a long list scrolled to the entry in use", function()
    open(30, { chosen = "bar20", most = 6 })
    local labels = shown()
    assert.are.equal(6, #labels)
    assert.is_true(samples.chosen(samples.label("Bar 20")))
  end)

  it("is no wider than the window, with a name that has no room for all of it cut", function()
    local list = picklist.create(screen(), { w = 240, h = 600 })
    local long = "Deep Sea Fishing additional catch chance"
    local entries = { { id = "long", label = long, note = "88" }, { id = "short", label = "Porter", note = "2" } }
    list.open({ x = 20, y = 10, w = 200, h = 26 }, entries, {})
    local name = fake.find(function(c)
      return fake.shown(c) and (c.content or ""):find("^Deep Sea .*%.%.$") ~= nil
    end)
    local layer = fake.parentOf(fake.parentOf(name))
    assert.are.same({ 240, true }, { layer.width + 4, samples.label("Porter") ~= nil })
    list = picklist.create(screen(), { w = 600, h = 600 })
    list.open({ x = 20, y = 10, w = 200, h = 26 }, entries, {})
    assert.is_not_nil(samples.label(long))
  end)

  it(
    "scrolls a row at a time as its thumb is dragged, never back and forth, with the cursor off the list too",
    function()
      open(13, { most = 12 })
      local thumb = fake.place(fake.find(function(c)
        return fake.hasHook(c, "ONRELEASE") and c.width == scrollbar.WIDTH
      end))
      local x, y, tops = thumb.x + 8, thumb.y + 40, {}
      local function frame()
        grab.follow()
        local top = shown()[1]
        if top ~= tops[#tops] then
          tops[#tops + 1] = top
        end
      end
      mouse.pull(x, y, x + 90, y + 60, frame, 1)
      assert.are.same({ "Bar 1", "Bar 2", "Bar 3" }, tops)
      mouse.up()
      frame()
      assert.are.equal(3, #tops)
    end
  )

  it(
    "moves an entry by its dots, but for the fixed ones and the one that adds, showing the order as it does",
    function()
      local _, seen = open(4, { most = 8, fixed = 1 })
      assert.are.equal(3, dotted())
      hold("Bar 2", 2)
      assert.are.same({ "Bar 1", "Bar 3", "Bar 4", "Bar 2", "+ New bar" }, shown())
      assert.are.same({ {}, 4 }, { seen.moved, outlined() })
      mouse.up()
      assert.is_nil(outlined())
      assert.are.same({ "Bar 1", "Bar 3", "Bar 4", "Bar 2", "+ New bar" }, shown())
      -- No higher than the fixed one, and no lower than the one that adds.
      hold("Bar 4", -9)
      mouse.up()
      hold("Bar 4", 9)
      mouse.up()
      assert.are.same({ "bar2 to 4", "bar4 to 2", "bar4 to 4" }, seen.moved)
      -- A press at the left of a fixed one picks it.
      hold("Bar 1", 1)
      assert.are.equal("bar1", seen.picked)
    end
  )

  it("moves the entry whose dots were pressed, though the wheel scrolls the list meanwhile", function()
    local _, seen = open(12, { most = 6 })
    hold("Bar 2", 1)
    fake.hook(fake.mouse.held, "ONSCROLLWHEEL", 3)
    assert.are.same({ "Bar 8", "Bar 9", "Bar 2", "Bar 10" }, { table.unpack(shown(), 1, 4) })
    mouse.up()
    assert.are.same({ "bar2 to 9" }, seen.moved)
  end)

  it("puts an entry back as the drag is cancelled or the list closes on it", function()
    local list, seen = open(4, { most = 8 })
    hold("Bar 1", 2)
    assert.is_true(grab.cancel())
    assert.are.equal("Bar 1", shown()[1])
    mouse.up()
    hold("Bar 1", 2)
    list.close()
    mouse.up()
    assert.are.same({ {}, false }, { seen.moved, list.isOpen() })
  end)
end)
