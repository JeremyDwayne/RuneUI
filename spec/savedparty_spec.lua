local fakeStore = require("spec/support/fake_store")
local party = require("src/track/party")
local savedparty = require("src/settings/savedparty")

-- The default settings of tier id with changes.
local function tier(id, changes)
  local out = {}
  for _, from in ipairs({ party.TIER_DEFAULTS[id], changes }) do
    for field, value in pairs(from) do
      out[field] = value
    end
  end
  return out
end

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
    local store = fakeStore({ party = { tiers = { duo = { w = 9000, h = 40.5, columns = 3.0, showSelf = "yes" } } } })
    local s = savedparty.load(store)
    assert.are.same(tier("duo", { columns = 3 }), s.partyTiers().duo)
    s.setPartyTier("duo", "showSelf", true)
    s.setPartyTier("raid", "w", 70)
    local tiers = savedparty.load(store).partyTiers()
    assert.is_true(tiers.duo.showSelf)
    assert.are.same(tier("raid", { w = 70 }), tiers.raid)
  end)

  it("keeps how each tier's grid fills and grows, starting from the one every tier shared in earlier saves", function()
    local store = fakeStore({ party = { grid = { fill = "columns", growX = "sideways" } } })
    local s = savedparty.load(store)
    assert.are.same(tier("raid", { fill = "columns" }), s.partyTiers().raid)
    s.setPartyTier("duo", "fill", "rows")
    s.setPartyTier("duo", "growY", "up")
    local tiers = savedparty.load(store).partyTiers()
    assert.are.same(tier("duo", { fill = "rows", growY = "up" }), tiers.duo)
    assert.are.same(tier("raid", { fill = "columns" }), tiers.raid)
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

  it("keeps each tier's colour and text, dropping ones it does not know", function()
    local good = { colour = 0x123456, font = "noto", edge = "outline", textColour = "yellow" }
    local bad = { colour = "teal", font = "comic", numberSize = "big", edge = 3, lifepoints = "all" }
    local s = savedparty.load(fakeStore({ party = { tiers = { duo = good, raid = bad } } }))
    assert.are.same(tier("duo", good), s.partyTiers().duo)
    assert.are.same(tier("raid", {}), s.partyTiers().raid)
  end)

  it("starts a tier's name and number at the sizes an earlier save gave them", function()
    local old = { nameSize = 15, numberSize = 12, labels = { number = { size = 11 } } }
    local s = savedparty.load(fakeStore({ party = { tiers = { large = old } } }))
    local saved = s.partyTiers().large.labels
    assert.are.same({ 15, 11, "hud" }, { saved.name.size, saved.number.size, s.partyTiers().duo.labels.name.size })
  end)

  it("keeps where a tier's tags sit, starting a save from before them at the size's own place", function()
    local store = fakeStore({ party = { tiers = { party = { w = 90 }, duo = { tagPlace = "right9", tagMost = 11 } } } })
    local s = savedparty.load(store)
    s.setPartyTier("large", "tagPlace", "top2")
    s.setPartyTier("large", "tagSize", 12)
    local tiers = savedparty.load(store).partyTiers()
    assert.are.same({ "left2", "left2", 3, "top2", 12, "in7" }, {
      tiers.party.tagPlace,
      tiers.duo.tagPlace,
      tiers.duo.tagMost,
      tiers.large.tagPlace,
      tiers.large.tagSize,
      tiers.raid.tagPlace,
    })
  end)

  it("saves a tier's label, copies the labels to every size and puts them back", function()
    local store = fakeStore()
    local s = savedparty.load(store)
    local version = s.partyVersion()
    assert.is_true(s.setPartyLabel("duo", "name", "place", 7))
    assert.are_not.equal(version, s.partyVersion())
    assert.are.equal(7, savedparty.load(store).partyTiers().duo.labels.name.place)
    s.copyPartyLook("duo")
    local tiers = s.partyTiers()
    assert.are.same({ 7, 7 }, { tiers.raid.labels.name.place, tiers.party.labels.name.place })
    s.setPartyLabel("raid", "name", "place", 3)
    assert.are.equal(7, tiers.duo.labels.name.place)
    s.resetPartyLabels("duo")
    assert.are.equal(2, s.partyTiers().duo.labels.name.place)
  end)

  it("shows a previewed colour without saving it, and moves its version with each change", function()
    local store = fakeStore()
    local s = savedparty.load(store)
    local version = s.partyVersion()
    s.setPartyTier("duo", "colour", 0x123456, true)
    assert.are.same({ 0x123456, 0 }, { s.partyTiers().duo.colour, store.writes })
    assert.are_not.equal(version, s.partyVersion())
  end)

  it("copies a tier's colour and text to every size, leaving cell sizes", function()
    local store = fakeStore()
    local s = savedparty.load(store)
    s.setPartyTier("duo", "colour", "gold")
    s.setPartyTier("duo", "w", 150)
    s.copyPartyLook("duo")
    assert.are.same(tier("large", { colour = "gold" }), savedparty.load(store).partyTiers().large)
  end)
end)
