local fakeStore = require("spec/support/fake_store")
local savedauras = require("src/settings/savedauras")
local savedbuffgroups = require("src/settings/savedbuffgroups")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")

describe("savedauras", function()
  it("keeps the first category learned for each buff icon across loads, dropping malformed entries", function()
    local store = fakeStore({ auras = { ["1"] = "sideways", ["2"] = 5 } })
    local s = savedauras.load(store)
    s.learnAura(30093, "upkeep")
    s.learnAura(30093, "combat")
    s.learnAura(26466, "hidden")
    assert.are.same({ ["30093"] = "upkeep", ["26466"] = "hidden" }, savedauras.load(store).auras())
  end)

  it("moves a buff between rows and marks Keep up across loads, dropping malformed entries", function()
    local store = fakeStore({ keepUp = { ["1"] = "yes" } })
    local s = savedauras.load(store)
    s.learnAura(30099, "combat")
    s.setAuraCategory(30099, "hidden")
    s.setKeepUp(30099, true)
    s.setKeepUp(26466, true)
    s.setKeepUp(26466, false)
    local reloaded = savedauras.load(store)
    assert.are.same({ { ["30099"] = "hidden" }, { ["30099"] = true } }, { reloaded.auras(), reloaded.keepUp() })
  end)

  it(
    "keeps a family up from Keep up on any of its members, reading an older Keep up on a member as its family",
    function()
      local antifire, antipoison, salve = 30093, 30094, -49039
      local store = fakeStore({ keepUp = { [tostring(antipoison)] = true } })
      local s = savedauras.load(store)
      assert.are.same({ { "antipoison" }, {} }, { s.missingBuffs().families, s.keepUp() })
      s.setKeepUp(antifire, true)
      assert.are.same({ true, true, false }, { s.keepsUp(antifire), s.keepsUp(antipoison), s.keepsUp(salve) })
      s.setKeepUp(salve, true)
      s.setKeepUp(antipoison, false)
      assert.are.same({ "antifire", "overload" }, savedauras.load(store).missingBuffs().families)
      assert.is_true(savedauras.load(store).keepsUp(salve))
    end
  )

  it(
    "saves an older Keep up on a family member as its family at once, its member seen, whatever is saved next",
    function()
      local antifire, boneShield = 30093, 30099
      local store = fakeStore({ keepUp = { [tostring(antifire)] = true } })
      local s = savedauras.load(store)
      assert.are.equal(antifire, s.seenFamilies().antifire)
      s.setKeepUp(boneShield, true)
      local reloaded = savedauras.load(store)
      assert.are.same({ { "antifire" }, { [tostring(boneShield)] = true } }, {
        reloaded.missingBuffs().families,
        reloaded.keepUp(),
      })
      assert.are.equal(antifire, reloaded.seenFamilies().antifire)
    end
  )

  it("keeps the families a profile keeps up across loads, dropping unknown ones", function()
    local store = fakeStore({ missingBuffs = { families = { "antifire", "nope", "antifire", 5 }, always = 1 } })
    assert.are.same({ families = { "antifire" } }, savedauras.load(store).missingBuffs())
    local s = savedauras.load(store)
    local held = s.missingBuffs()
    s.setMissingBuffs({ "overload", "familiar" })
    assert.are.same({ families = { "overload", "familiar" } }, held)
    assert.are.same(held, savedauras.load(store).missingBuffs())
  end)

  it("records the member of each family seen, saving only a change, and lets a shared member fill only gaps", function()
    local salve, antifire = -49039, 30093
    local store = fakeStore({ seenFamilies = { antifire = 1, overload = salve, nope = salve } })
    local s = savedauras.load(store)
    assert.are.same({ overload = salve }, s.seenFamilies())
    s.seeBuff(antifire)
    s.seeBuff(salve)
    local writes = store.writes
    s.seeBuff(salve)
    s.seeBuff(26466)
    assert.are.equal(writes, store.writes)
    local seen = { overload = salve, antifire = antifire, prayerRenewal = salve, antipoison = salve }
    assert.are.same(seen, savedauras.load(store).seenFamilies())
  end)

  it("lists each debuff seen once and keeps tracked choices per kind, dropping malformed entries", function()
    local store = fakeStore({ trackedTarget = { ["1"] = 5 } })
    local s = savedauras.load(store)
    s.seeDebuff("target", 26104)
    local writes = store.writes
    s.seeDebuff("target", 26104)
    assert.are.equal(writes, store.writes)
    s.setTracked("target", 30098, false)
    s.seeDebuff("target", 30098)
    s.setTracked("player", 26103, true)
    local reloaded = savedauras.load(store)
    assert.are.same({ ["26104"] = "seen", ["30098"] = false }, reloaded.tracked("target"))
    assert.are.same({ ["26103"] = true }, reloaded.tracked("player"))
  end)

  it("drops icon keys that are not whole numbers from every icon map, keeping item icons", function()
    local s = savedauras.load(fakeStore({
      auras = { abc = "upkeep", ["-49039"] = "upkeep" },
      keepUp = { ["1.5"] = true, ["-52299"] = true },
      trackedTarget = { abc = true, ["30098"] = "seen" },
    }))
    assert.are.same({
      { ["-49039"] = "upkeep" },
      { ["-52299"] = true },
      { ["30098"] = "seen" },
    }, { s.auras(), s.keepUp(), s.tracked("target") })
  end)

  it("keeps each kind's icon order across loads, dropping entries that are not whole numbers", function()
    local store = fakeStore({ orderTarget = { 30098.0, "x", 1.5, 14395 } })
    local s = savedauras.load(store)
    s.setOrder("buffs", { 27432, -49039 })
    local orders = savedauras.load(store).orders()
    assert.are.same({ { 27432, -49039 }, { 30098, 14395 }, {} }, { orders.buffs, orders.target, orders.player })
  end)

  it("counts each change to aura rows, tracking or order, and not a repeat of a known icon", function()
    local s = savedauras.load(fakeStore())
    local function counts(change, ...)
      local before = s.auraVersion()
      s[change](...)
      return s.auraVersion() > before
    end
    assert.is_true(counts("learnAura", 30099, "combat"))
    assert.is_false(counts("learnAura", 30099, "upkeep"))
    assert.is_true(counts("seeDebuff", "target", 26104))
    assert.is_false(counts("seeDebuff", "target", 26104))
    assert.is_true(counts("setAuraCategory", 30099, "hidden"))
    assert.is_true(counts("setTracked", "target", 26104, true))
    assert.is_true(counts("setOrder", "buffs", { 30099 }))
  end)

  it("keeps the weapons each icon shows with by kind, dropping malformed ones", function()
    local store = fakeStore({ auraRules = { buffs = { ["30099"] = 5, x = {}, ["30100"] = { hands = "dual" } } } })
    local s = savedauras.load(store)
    assert.are.equal("any", s.auraRule("buffs", 30099).hands)
    assert.are.equal("dual", s.auraRule("buffs", 30100).hands)
    s.setAuraRule("target", 30099, showrules.read({ styles = { melee = true } }))
    s = savedauras.load(store)
    assert.are.same({ melee = true }, s.auraRule("target", 30099).styles)
    assert.is_nil(s.auraRule("player", 30099).styles)
  end)

  it("keeps an ability's weapons and Keep up by its key, as a custom group holds it, across loads", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    s.setAuraRule("buffs", "DEFENCE_RESONANCE", showrules.read({ hands = "two" }))
    s.setKeepUp("DEFENCE_RESONANCE", true)
    s = savedauras.load(store)
    assert.are.same(
      { "two", true, false },
      { s.auraRule("buffs", "DEFENCE_RESONANCE").hands, s.keepsUp("DEFENCE_RESONANCE"), s.keepsUp("DEFENCE_REFLECT") }
    )
    assert.are.same({ "buffs", "DEFENCE_RESONANCE" }, { savedauras.kindOf("DEFENCE_RESONANCE") })
    assert.are.same({ "target", 14310 }, { savedauras.kindOf("target:14310") })
  end)

  it("keeps each row's timer bars across loads, saving only what differs", function()
    local store = fakeStore({ auraTimers = { playerDebuffs = { show = "bars", width = 9000, grow = "sideways" } } })
    local s = savedauras.load(store)
    local debuffs = s.auraTimers("playerDebuffs")
    assert.are.same({ "bars", 1000, "down" }, { debuffs.show, debuffs.width, debuffs.grow })
    assert.is_true(s.setAuraTimer("combatBuffs", "style", "thin"))
    assert.is_false(s.setAuraTimer("combatBuffs", "style", "thin"))
    assert.is_false(s.setAuraTimer("combatBuffs", "grow", "centerdown"))
    assert.are.equal("style", debuffs.colourBy)
    assert.is_true(s.setAuraTimer("combatBuffs", "colourBy", "row"))
    assert.is_false(s.setAuraTimer("combatBuffs", "colourBy", "rainbow"))
    assert.are.same(
      { playerDebuffs = { show = "bars", width = 1000 }, combatBuffs = { style = "thin", colourBy = "row" } },
      store.data.auraTimers
    )
    assert.are.equal("thin", savedauras.load(store).auraTimers("combatBuffs").style)
  end)

  it("matches a debuff row's bars to what it is anchored to until the player gives them a width", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local function matches()
      return { s.auraTimers("playerDebuffs").match, s.auraTimers("targetDebuffs").match }
    end
    assert.are.same({ true, true, false }, { matches()[1], matches()[2], s.auraTimers("combatBuffs").match })
    s.setAuraTimer("playerDebuffs", "match", false)
    s = savedauras.load(store)
    assert.are.same({ false, true }, matches())
    assert.are.same({ playerDebuffs = { match = false } }, store.data.auraTimers)
  end)

  it("gives a debuff in a custom group its own row's border until the group has one", function()
    local s = savedauras.load(fakeStore())
    local name = s.addBuffGroup()
    local white, gold = tileborder.new(0xffffff, 2, false), tileborder.new(0xf2c66d, 1, false)
    local function borders()
      local out = {}
      for i, kind in ipairs({ "buffs", "player", "target" }) do
        out[i] = s.rowTile(name, "border", kind)
      end
      return out
    end
    assert.are.same({ tileborder.HUD.square, tileborder.DEBUFF, tileborder.DEBUFF }, borders())
    s.setAuraTimer("targetDebuffs", "border", white)
    assert.are.same({ tileborder.HUD.square, tileborder.DEBUFF, white }, borders())
    assert.are.equal(white, s.rowTile("targetDebuffs", "border", "target"))
    s.setAuraTimer(name, "border", gold)
    assert.are.same({ gold, gold, gold }, borders())
  end)

  it("keeps each buff's bar colour and each combat style's across loads, a style's starting as the game's", function()
    local store = fakeStore({ auraColours = { ["1"] = "red" }, styleColours = { magic = -5, bogus = 1 } })
    local s = savedauras.load(store)
    assert.are.same({ nil, style.STYLE_COLOURS.magic }, { s.auraColour(30099), s.styleColour("magic") })
    assert.is_true(s.setAuraColour(30099, 0x123456))
    assert.is_false(s.setAuraColour(30099, 0x123456))
    assert.is_true(s.setAuraColour(26466, 0x222222, true))
    -- A preview of no colour of its own, as a cancelled drag shows, puts the buff back to none.
    assert.is_true(s.setAuraColour(26466, nil, true))
    assert.is_nil(s.auraColour(26466))
    assert.is_true(s.setAuraColour("DEFENCE_RESONANCE", 0x333333))
    assert.is_true(s.setStyleColour("ranged", 0x00ff00))
    assert.is_false(s.setStyleColour("bogus", 0x00ff00))
    local reloaded = savedauras.load(store)
    assert.are.same(
      { 0x123456, 0x00ff00, style.STYLE_COLOURS.defensive },
      { reloaded.auraColour(30099), reloaded.styleColour("ranged"), reloaded.styleColour("defensive") }
    )
    assert.is_nil(reloaded.auraColour(26466))
    assert.are.equal(0x333333, reloaded.auraColour("DEFENCE_RESONANCE"))
  end)

  it("keeps the background and border of a row's icons and of one buff's, until each goes back", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local border = tileborder.new(0x112233, 3, true)
    assert.is_nil(s.auraIcon(30099))
    assert.is_true(s.setAuraTimer("combatBuffs", "border", border))
    assert.is_true(s.setAuraIcon(30099, "background", 0x445566))
    assert.is_true(s.setAuraIcon(30099, "border", border))
    local writes = store.writes
    assert.is_true(s.setAuraIcon(30099, "background", 0x777777, true))
    assert.are.equal(writes, store.writes)
    s = savedauras.load(store)
    local art, row = s.auraIcon(30099), s.auraTimers("combatBuffs")
    assert.are.same({ 0x445566, border, border }, { art.background, art.border, timerbars.tile(row, "border") })
    assert.are.equal(tileicon.BACKGROUND, timerbars.tile(row, "background"))
    s.setAuraIcon(30099, "background", nil)
    s.setAuraIcon(30099, "border", nil)
    s.setAuraTimer("combatBuffs", "border", "default")
    s = savedauras.load(store)
    assert.is_nil(s.auraIcon(30099))
    assert.are.equal(tileborder.HUD.square, timerbars.tile(s.auraTimers("combatBuffs"), "border"))
  end)

  it("moves a custom buff group to another place in the list, across loads", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local first, second = s.addBuffGroup(), s.addBuffGroup()
    assert.is_true(s.moveBuffGroup(second, 1))
    assert.are.same({ second, first }, savedauras.load(store).buffGroupNames())
  end)

  it("copies a custom buff group with its buffs and settings, each free to change alone", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local first = s.addBuffGroup()
    s.setBuffGroup(first, "title", "Defensives and more")
    s.setInBuffGroup(first, 14222, true)
    s.setAuraTimer(first, "show", "bars")
    local copy = s.duplicateBuffGroup(first)
    s.setInBuffGroup(first, 26466, true)
    s.setBuffGroupLabel(first, "Time", "size", 16)
    local group = savedauras.load(store).buffGroup(copy)
    assert.are.same(
      { "buffs2", "Defensives and copy", { 14222 }, "bars", "hud" },
      { copy, group.title, group.sprites, group.timers.show, group.labels.Time.size }
    )
  end)

  it("makes, renames, fills and deletes custom buff groups, keeping them across loads", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local first = s.addBuffGroup()
    local version = s.buffGroupsVersion()
    assert.are.same({ "buffs1", "Buff bar 1" }, { first, s.buffGroup(first).title })
    assert.is_true(s.setBuffGroup(first, "title", "  Defensives up  "))
    assert.is_false(s.setBuffGroup(first, "title", "   "))
    assert.is_true(s.setInBuffGroup(first, 14222, true))
    assert.is_true(s.setInBuffGroup(first, 26466, true))
    assert.is_false(s.setInBuffGroup(first, 14222, true))
    s.setBuffGroupOrder(first, { 26466, 14222 })
    s.setBuffGroup(first, "size", 99)
    assert.is_true(s.setAuraTimer(first, "show", "bars"))
    assert.is_true(s.setBuffGroupLabel(first, "Time", "size", 16))
    assert.is_true(s.buffGroupsVersion() > version)
    local second = s.addBuffGroup()
    assert.are.equal("buffs2", second)
    s.addBuffGroup()
    assert.is_true(s.deleteBuffGroup(second))
    assert.is_false(s.deleteBuffGroup(second))

    local reloaded = savedauras.load(store)
    assert.are.same({ "buffs1", "buffs3" }, reloaded.buffGroupNames())
    local group = reloaded.buffGroup(first)
    assert.are.same(
      { "Defensives up", { 26466, 14222 }, 56, "bars", 16 },
      { group.title, group.sprites, group.size, reloaded.auraTimers(first).show, group.labels.Time.size }
    )
    assert.are.same({ "integer", "integer" }, { math.type(s.buffGroup(first).size), math.type(group.size) })
    -- Saved as only what differs from the defaults.
    assert.are.same({
      id = 1,
      title = "Defensives up",
      sprites = { 26466, 14222 },
      size = 56,
      timers = { show = "bars" },
      labels = { Time = { size = 16 } },
    }, store.data.buffGroups[1])
    assert.are.same({ id = 3, title = "Buff bar 3", sprites = {} }, store.data.buffGroups[2])
    assert.is_nil(savedbuffgroups.groupNumber("custom1"))
  end)

  it("holds a debuff beside a buff of the same icon in a custom group, sharing its bar colour", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local name = s.addBuffGroup()
    local onYou, onTarget = savedbuffgroups.debuffEntry("player", 14310), savedbuffgroups.debuffEntry("target", 14310)
    s.setInBuffGroup(name, 14310, true)
    s.setInBuffGroup(name, onYou, true)
    assert.is_false(s.buffGroupsReadTarget())
    s.setInBuffGroup(name, onTarget, true)
    assert.is_true(s.buffGroupsReadTarget())
    s.setBuffGroup(name, "on", false)
    assert.is_false(s.buffGroupsReadTarget())
    s.setAuraColour(onYou, 0x123456)
    assert.are.equal(0x123456, s.auraColour(14310))
    store.data.buffGroups[1].sprites[4] = "enemy:14310"
    assert.are.same({ 14310, onYou, onTarget }, savedauras.load(store).buffGroup(name).sprites)
    assert.are.same({ "target", 14310 }, { savedbuffgroups.debuffOf(onTarget) })
    assert.is_nil(savedbuffgroups.debuffOf("DEFENCE_RESONANCE"))
  end)

  it("turns a custom group off and on, saving it only while off", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local name = s.addBuffGroup()
    assert.is_true(s.buffGroup(name).on)
    assert.is_nil(store.data.buffGroups[1].on)
    s.setBuffGroup(name, "on", false)
    assert.are.same({ false, false }, { store.data.buffGroups[1].on, savedauras.load(store).buffGroup(name).on })
    s.setBuffGroup(name, "on", true)
    assert.is_nil(store.data.buffGroups[1].on)
  end)

  it("keeps ability keys in a custom group beside sprites, in its order", function()
    local store = fakeStore()
    local s = savedauras.load(store)
    local name = s.addBuffGroup()
    assert.is_true(s.setInBuffGroup(name, "DEFENCE_RESONANCE", true))
    assert.is_true(s.setInBuffGroup(name, 26466, true))
    s.setBuffGroupOrder(name, { 26466, "DEFENCE_RESONANCE", "lower case", {} })
    assert.are.same({ 26466, "DEFENCE_RESONANCE" }, savedauras.load(store).buffGroup(name).sprites)
  end)
end)
