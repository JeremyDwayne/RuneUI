-- The list that opens under a select box: src/ui/picklist, over the rows of src/ui/rowlist and the grips of
-- src/ui/listdrag.
local fake = require("spec/support/fake_ui")
local picklist = require("src/ui/picklist")
local samples = require("spec/support/samples")

-- A window's worth of layer.
local function screen()
  local root = fake.component()
  root:SetSize(1000, 600)
  return root
end

-- A list of n entries called Bar 1 and on, open under a box, with a grip on each after the first fixed, over a last one
-- that adds another. seen has what is picked, the moves asked for, and their order after each.
local function open(n, options)
  local entries, seen = {}, { moved = {} }
  for i = 1, n do
    entries[i] = { id = "bar" .. i, label = "Bar " .. i }
  end
  entries[n + 1] = {
    label = "+ New bar",
    press = function()
      seen.picked = "new"
    end,
  }
  local list = picklist.create(screen())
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

local function grips()
  local list = {}
  fake.find(function(c, d)
    list[#list + 1] = d.width == 20 and fake.hasHook(c, "ONRELEASE") and c or nil
    return false
  end)
  return list
end

-- Presses the nth grip and moves the cursor down by dy. Returns the grip.
local function hold(list, n, dy)
  local grip = grips()[n]
  fake.mouse.x, fake.mouse.y = 100, 300
  fake.hook(grip, "ONCLICK", 10, 10)
  fake.mouse.y = 300 + dy
  list.follow()
  return grip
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

  it("opens a long list scrolled to the entry in use", function()
    open(30, { chosen = "bar20", most = 6 })
    local labels = shown()
    assert.are.equal(6, #labels)
    assert.is_true(samples.chosen(samples.label("Bar 20")))
  end)

  it("moves an entry by its grip, but for the fixed ones and the one that adds", function()
    local list, seen = open(4, { most = 8, fixed = 1 })
    assert.are.equal(3, #grips())
    fake.hook(hold(list, 1, 60), "ONRELEASE")
    assert.are.same({ "bar2 to 4" }, seen.moved)
    assert.are.same({ "Bar 1", "Bar 3", "Bar 4", "Bar 2", "+ New bar" }, shown())
    -- No higher than the fixed one, and no lower than the one that adds.
    fake.hook(hold(list, 2, -200), "ONRELEASE")
    fake.hook(hold(list, 1, 200), "ONRELEASE")
    assert.are.same({ "bar2 to 4", "bar4 to 2", "bar4 to 4" }, seen.moved)
  end)

  it("moves the entry whose grip was pressed, though the wheel scrolls the list meanwhile", function()
    local list, seen = open(12, { most = 6 })
    local grip = hold(list, 2, 5)
    fake.hook(grip, "ONSCROLLWHEEL", 3)
    fake.mouse.y = 310
    list.follow()
    fake.hook(grip, "ONRELEASE")
    assert.are.same({ "Bar 8", "bar2 to 8" }, { shown()[1], seen.moved[1] })
  end)

  it("leaves the order as it was as it closes on a held grip", function()
    local list, seen = open(4, { most = 8 })
    hold(list, 1, 60)
    assert.is_true(list.cancel())
    hold(list, 1, 60)
    list.close()
    assert.are.same({ {}, false }, { seen.moved, list.isOpen() })
  end)
end)
