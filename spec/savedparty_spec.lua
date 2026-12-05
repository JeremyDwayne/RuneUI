local fakeStore = require("spec/support/fake_store")
local savedparty = require("src/savedparty")

describe("savedparty", function()
  it("empties the keys that held other players' names and leaves everything else", function()
    local store = fakeStore({
      partyRoles = { oakhelm = "BT" },
      partyPreset3 = { name = "Amascut", tags = { brunt = "G2" } },
      partyPreset4 = {},
      party = { grid = { fill = "columns" } },
    })
    savedparty.load(store)
    assert.are.same({}, store.data.partyRoles)
    assert.are.same({}, store.data.partyPreset3)
    assert.are.same({ grid = { fill = "columns" } }, store.data.party)
    assert.are.equal(2, store.writes)
    savedparty.load(store)
    assert.are.equal(2, store.writes)
  end)

  it("keeps each tier's size, columns and Show my frame, dropping values out of range", function()
    local store = fakeStore({ party = { tiers = { duo = { w = 9000, columns = 3.0, showSelf = "yes" } } } })
    local s = savedparty.load(store)
    assert.are.same({ w = 112, h = 46, columns = 3, rows = 2, showSelf = false }, s.partyTiers().duo)
    s.setPartyTier("duo", "showSelf", true)
    s.setPartyTier("raid", "w", 70)
    local tiers = savedparty.load(store).partyTiers()
    assert.is_true(tiers.duo.showSelf)
    assert.are.same({ w = 70, h = 22, columns = 5, rows = 5, showSelf = true }, tiers.raid)
  end)

  it("keeps how the grid fills and grows, with the default for a value it does not know", function()
    local store = fakeStore({ party = { grid = { fill = "columns", growX = "sideways" } } })
    local s = savedparty.load(store)
    assert.are.same({ fill = "columns", growX = "right", growY = "down" }, s.partyGrid())
    s.setPartyGrid("growY", "up")
    assert.are.same({ fill = "columns", growX = "right", growY = "up" }, savedparty.load(store).partyGrid())
  end)

  it("keeps the sidebar on and open until changed, and saves once per change", function()
    local store = fakeStore()
    local s = savedparty.load(store)
    assert.are.same({ on = true, collapsed = false }, s.sidebar())
    assert.are.equal(0, store.writes)
    s.setSidebar("collapsed", true)
    assert.are.equal(1, store.writes)
    assert.are.same({ on = true, collapsed = true }, savedparty.load(store).sidebar())
  end)
end)
