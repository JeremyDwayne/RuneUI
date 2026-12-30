local fakeStore = require("spec/support/fake_store")
local savedlayout = require("src/settings/savedlayout")
local settings = require("src/settings/settings")

describe("savedmatches", function()
  it("starts resource bars and debuffs shown as timer bars as wide as their anchor, and no other", function()
    local s = settings.load(fakeStore())
    local function matches()
      return { s.matchOf("castbar"), s.matchOf("stacks"), s.matchOf("playerDebuffs"), s.matchOf("player") }
    end
    assert.are.same({ "anchor", "anchor", false, false }, matches())
    s.setBuffTimer("playerDebuffs", "show", "bars")
    assert.are.equal("anchor", s.matchOf("playerDebuffs"))
  end)

  it("saves what a width follows, dropping what names no part or itself", function()
    local store = fakeStore()
    local s = settings.load(store)
    local before = s.matchVersion()
    s.setMatch("player", "rotation")
    s.setMatch("castbar", false)
    assert.are_not.equal(before, s.matchVersion())
    s = settings.load(store)
    assert.are.same({ "rotation", false }, { s.matchOf("player"), s.matchOf("castbar") })
    store.data.matches = { player = "nothing", target = "target", boss = 4, meter = "player" }
    s = settings.load(store)
    assert.are.same(
      { false, false, false, "player" },
      { s.matchOf("player"), s.matchOf("target"), s.matchOf("boss"), s.matchOf("meter") }
    )
  end)

  it("gives the stack bars group what all its bars follow, and none where they differ", function()
    local s = settings.load(fakeStore())
    s.setMatch("souls", "rotation")
    assert.is_nil(s.matchOf("stacks"))
    s.setMatch("stacks", "player")
    for _, name in ipairs(s.groupedStacks()) do
      assert.are.equal("player", s.matchOf(name))
    end
  end)

  it("refuses a width that comes from the part's own, by what each follows, its anchor or its group", function()
    local s = settings.load(fakeStore())
    s.setMatch("target", "player")
    s.setMatch("rotation", "target")
    assert.are.same({ false, false, true }, {
      s.canMatch("player", "rotation"),
      s.canMatch("player", "player"),
      s.canMatch("player", "major"),
    })
    s.setMatch("player", "rotation")
    assert.is_false(s.matchOf("player"))
    -- Under the group the cast bar follows adrenaline, unless its anchor follows the group's own bars.
    local under = { target = "stacks", side = "bottom", align = "center", gap = 0, offset = 0 }
    local function castbar()
      s.setAnchor("castbar", under)
      return { s.canMatch("souls", "castbar"), s.canMatch("stacks", "castbar"), s.canMatch("souls", "stacks") }
    end
    assert.are.same({ true, true, false }, castbar())
    under.follow = true
    assert.are.same({ false, false, false }, castbar())
  end)

  it("has a copied bar follow what the first one does", function()
    local s = settings.load(fakeStore())
    s.setMatch("rotation", "player")
    local row = s.addBuffRow()
    s.setMatch(row, "target")
    assert.are.same({ "player", false, "target" }, {
      s.matchOf(s.duplicateCooldownBar("rotation")),
      s.matchOf(s.duplicateCooldownBar("major")),
      s.matchOf(s.duplicateBuffRow(row)),
    })
  end)

  it("goes back to its own size as the bar it follows is deleted, and to the start on a reset", function()
    local s = settings.load(fakeStore())
    local bar = s.addCooldownBar()
    s.setMatch("player", bar)
    s.setMatch("target", "rotation")
    s.deleteCooldownBar(bar)
    assert.are.same({ false, "rotation" }, { s.matchOf("player"), s.matchOf("target") })
    s.resetPositions()
    assert.are.same({ false, savedlayout.DEFAULT_POSITIONS.target }, { s.matchOf("target"), s.positions().target })
  end)
end)
