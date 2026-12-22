local fakeStore = require("spec/support/fake_store")
local savedfights = require("src/settings/savedfights")

-- A finished src/track/fights fight on boss: Galeshot, then Greater Ricochet twice.
local function fight(boss, damage)
  return {
    name = boss,
    boss = true,
    ticks = 570,
    damage = damage or 4100000,
    casts = { { 0, "RANGED_GALESHOT" }, { 3, "RANGED_GREATER_RICOCHET" }, { 6, "RANGED_GREATER_RICOCHET" } },
    abilities = {
      RANGED_GALESHOT = { name = "Galeshot", icon = 2 },
      RANGED_GREATER_RICOCHET = { name = "Greater Ricochet" },
    },
  }
end

describe("savedfights", function()
  it("saves a fight with its date and casts and reads it back for the same character", function()
    local store = fakeStore()
    local s = savedfights.load(store, "c0000aaaa")
    s.add(fight("Vorago"), 9060, "22:43")
    assert.are.equal(2, store.writes)
    local reloaded = savedfights.load(store, "c0000aaaa").list()
    assert.are.equal(1, #reloaded)
    local saved = reloaded[1]
    assert.are.same(
      { "Vorago", 9060, "22:43", 570, 4100000 },
      { saved.boss, saved.day, saved.time, saved.ticks, saved.damage }
    )
    assert.are.same({
      { key = "RANGED_GALESHOT", name = "Galeshot", icon = 2 },
      { key = "RANGED_GREATER_RICOCHET", name = "Greater Ricochet" },
    }, saved.abilities)
    assert.are.same(
      { { 0, "RANGED_GALESHOT" }, { 3, "RANGED_GREATER_RICOCHET" }, { 6, "RANGED_GREATER_RICOCHET" } },
      savedfights.log(saved)
    )
    assert.are.equal(0, #savedfights.load(store, "c0000bbbb").list())
  end)

  it("lists fights newest first and drops the oldest past the most it keeps", function()
    local store = fakeStore()
    local s = savedfights.load(store, "c0000aaaa")
    for i = 1, savedfights.MAX + 2 do
      s.add(fight("Vorago", i), 9060, nil)
    end
    local list = savedfights.load(store, "c0000aaaa").list()
    assert.are.equal(savedfights.MAX, #list)
    assert.are.same({ savedfights.MAX + 2, 3 }, { list[1].damage, list[#list].damage })
    local keys = 0
    for _ in pairs(store.data) do
      keys = keys + 1
    end
    assert.are.equal(savedfights.MAX + 1, keys)
  end)

  it("deletes one fight, and clears them all", function()
    local store = fakeStore()
    local s = savedfights.load(store, "c0000aaaa")
    s.add(fight("Vorago", 1), 9060, nil)
    s.add(fight("Raksha", 2), 9060, nil)
    s.delete(s.list()[1].id)
    local list = savedfights.load(store, "c0000aaaa").list()
    assert.are.same({ 1, "Vorago" }, { #list, list[1].boss })
    s.clear()
    assert.are.equal(0, #savedfights.load(store, "c0000aaaa").list())
    assert.is_nil(next(store.data))
  end)

  it("drops a fight that does not read and keeps the rest", function()
    local store = fakeStore()
    local s = savedfights.load(store, "c0000aaaa")
    s.add(fight("Vorago", 1), 9060, nil)
    s.add(fight("Raksha", 2), 9060, nil)
    s.add(fight("Yakamaru", 3), 9060, nil)
    store.data["fight.c0000aaaa.2"] = { v = 1, boss = "Raksha", ticks = "long", damage = 2 }
    store.data["fight.c0000aaaa.3"] = nil
    table.insert(store.data["fights.c0000aaaa"].ids, "x")
    local list = savedfights.load(store, "c0000aaaa").list()
    assert.are.same({ 1, "Vorago" }, { #list, list[1].boss })
  end)

  it("saves nothing for a fight that would not read back", function()
    local store = fakeStore()
    local s = savedfights.load(store, "c0000aaaa")
    assert.is_nil(s.add(fight(("x"):rep(61)), 9060, nil))
    assert.are.same({ 0, 0 }, { #s.list(), store.writes })
  end)

  it("saves nothing before the character is known", function()
    local store = fakeStore()
    local s = savedfights.load(store, nil)
    s.add(fight("Vorago"), 9060, nil)
    assert.are.same({ 0, 0 }, { #s.list(), store.writes })
  end)

  it("gives a RuneDay as its day and month", function()
    assert.are.equal("27 Feb", savedfights.dateText(0))
    assert.are.equal("18 Dec", savedfights.dateText(9060))
    assert.are.equal("29 Feb", savedfights.dateText(8037))
    assert.is_nil(savedfights.dateText(nil))
  end)
end)
