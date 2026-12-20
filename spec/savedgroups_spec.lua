local fakeStore = require("spec/support/fake_store")
local presets = require("src/presets")
local savedgroups = require("src/savedgroups")

-- A store whose saved bars are bars, { [name] = saved bar }.
local function barsStore(bars)
  local data = { bars = { names = {} } }
  for name, bar in pairs(bars) do
    data["bar/" .. name] = bar
  end
  return fakeStore(data)
end

-- Magic's major holds X and Y and its rotation A, B and C; the shared utility holds U.
local function edited()
  return savedgroups.load(barsStore({
    major = { styles = { magic = { "X", "Y" } } },
    rotation = { styles = { magic = { "A", "B", "C" } } },
    utility = { keys = { "U" } },
  }))
end

describe("savedgroups", function()
  it("fills every style and Utility from the presets on the first load", function()
    local s = savedgroups.load(fakeStore())
    for style, lists in pairs(presets.STYLES) do
      assert.are.same(lists.major, s.keys("major", style), style)
      assert.are.same(lists.rotation, s.keys("rotation", style), style)
    end
    assert.are.same(presets.UTILITY, s.keys("utility", "melee"))
  end)

  it("fills from the presets only while nothing is saved, so a list emptied on purpose stays empty", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    for _, key in ipairs(presets.STYLES.ranged.rotation) do
      s.remove("rotation", "ranged", key)
    end
    assert.are.same({}, savedgroups.load(store).keys("rotation", "ranged"))
  end)

  it("shows a per-style group as empty until a style is known", function()
    assert.are.same({}, savedgroups.load(fakeStore()).keys("major", nil))
  end)

  it("holds an ability on as many bars as it is added to, once on each", function()
    local s = edited()
    assert.is_true(s.add("rotation", "magic", "X"))
    assert.is_true(s.add("utility", "magic", "X"))
    assert.is_false(s.add("rotation", "magic", "X"))
    assert.are.same({ "A", "B", "C", "X" }, s.keys("rotation", "magic"))
    assert.are.same({ "X", "Y" }, s.keys("major", "magic"))
    assert.are.same({ "U", "X" }, s.keys("utility", "ranged"))
    assert.are.same({}, s.keys("rotation", "ranged"))
    s.remove("major", "magic", "X")
    assert.are.same({ "Y" }, s.keys("major", "magic"))
    assert.are.same({ "A", "B", "C", "X" }, s.keys("rotation", "magic"))
  end)

  it("holds 60 abilities on a bar and 40 added bars", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    for i = 1, 60 do
      s.add("utility", nil, "K" .. i)
    end
    for _ = 1, 39 do
      s.addGroup()
    end
    local reloaded = savedgroups.load(store)
    assert.are.equal(60 + #presets.UTILITY, #reloaded.keys("utility", nil))
    assert.are.equal(43, #reloaded.groupNames())
  end)

  it("saves only the bar a change is made to", function()
    local store = barsStore({ major = {} })
    local s = savedgroups.load(store)
    local writes = store.writes
    s.setGroup("major", "gap", 5)
    assert.are.equal(writes + 1, store.writes)
    assert.are.equal(5, store.data["bar/major"].gap)
  end)

  it("duplicates a bar with its settings and lists, apart from the first", function()
    local s = edited()
    s.setGroup("rotation", "size", 50)
    local copy = s.duplicateGroup("rotation")
    assert.are.same({ "custom1", "Rotation copy", 50 }, { copy, s.group(copy).title, s.group(copy).size })
    s.remove(copy, "magic", "A")
    assert.are.same({ "A", "B", "C" }, s.keys("rotation", "magic"))
    assert.are.same({ "B", "C" }, s.keys(copy, "magic"))
  end)

  it("moves and swaps abilities within a group's list", function()
    local s = edited()
    s.move("C", "rotation", "magic", 1)
    assert.are.same({ "C", "A", "B" }, s.keys("rotation", "magic"))
    s.swap("C", "B", "rotation", "magic")
    assert.are.same({ "B", "A", "C" }, s.keys("rotation", "magic"))
  end)

  it("keeps both lists when a group switches between shared and per style", function()
    local s = edited()
    s.setGroup("rotation", "shared", true)
    assert.are.same({}, s.keys("rotation", "magic"))
    s.add("rotation", "magic", "S")
    s.setGroup("rotation", "shared", false)
    assert.are.same({ "A", "B", "C" }, s.keys("rotation", "magic"))
    s.setGroup("rotation", "shared", true)
    assert.are.same({ "S" }, s.keys("rotation", "ranged"))
  end)

  it("clamps display settings, says whether one changed, and restores them from the store as integers", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    s.setGroup("major", "size", 80)
    s.setGroup("major", "perRow", 0)
    assert.is_false(s.setGroup("major", "grow", "sideways"))
    assert.is_true(s.setGroup("major", "grow", "left"))
    assert.is_false(s.setGroup("major", "grow", "left"))
    store.data["bar/major"].size = 56.0
    local major = savedgroups.load(store).group("major")
    assert.are.same({ 56, 1, "left" }, { major.size, major.perRow, major.grow })
    assert.are.equal("integer", math.type(major.size))
  end)

  it("saves a whole size and row length as integers, as loading reads them", function()
    local s = savedgroups.load(fakeStore())
    s.setGroup("major", "size", 40.0)
    s.setGroup("major", "perRow", 3.0)
    local major = s.group("major")
    assert.are.same({ "integer", "integer" }, { math.type(major.size), math.type(major.perRow) })
  end)

  it("starts with Defensives as an added bar, and deletes only added ones with their saved values", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    assert.are.same({ "Defensives", presets.DEFENSIVES }, { s.group("custom1").title, s.group("custom1").keys })
    assert.are.same({ "custom2", "custom3" }, { s.addGroup(), s.addGroup() })
    s.setGroup("custom2", "title", "Defensives and more than twenty")
    s.deleteGroup("custom1")
    s.deleteGroup("major")
    assert.is_nil(store.data["bar/custom1"])
    local reloaded = savedgroups.load(store)
    assert.are.same({ "major", "rotation", "utility", "custom2", "custom3" }, reloaded.groupNames())
    assert.are.equal("Defensives and more", reloaded.group("custom2").title)
    assert.is_true(reloaded.group("custom2").shared)
    assert.are.equal("custom4", reloaded.addGroup())
  end)

  it("saves a learned ability only when its name or icon changed", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    local writes = store.writes
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    assert.are.equal(writes, store.writes)
  end)
end)
