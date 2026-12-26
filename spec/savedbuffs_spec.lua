local fakeStore = require("spec/support/fake_store")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedbuffs = require("src/settings/savedbuffs")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")

describe("savedbuffs", function()
  it("keeps the category of each buff icon across loads, dropping malformed entries", function()
    local store = fakeStore({ auras = { ["1"] = "sideways", ["2"] = 5 } })
    local s = savedbuffs.load(store)
    s.setBuffCategory(30093, "upkeep")
    s.setBuffCategory(26466, "hidden")
    assert.are.same({ ["30093"] = "upkeep", ["26466"] = "hidden" }, savedbuffs.load(store).buffCategories())
  end)

  it("shows new skilling and event buffs unless told not to, so an earlier profile does as before", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    assert.is_true(s.showsOtherBuffs())
    s.setOtherBuffs(false)
    assert.is_false(savedbuffs.load(store).showsOtherBuffs())
  end)

  it("moves a buff between rows and marks Keep up across loads, dropping malformed entries", function()
    local store = fakeStore({ keepUp = { ["1"] = "yes" } })
    local s = savedbuffs.load(store)
    s.setBuffCategory(30099, "hidden")
    s.setKeepUp(30099, true)
    s.setKeepUp(26466, true)
    s.setKeepUp(26466, false)
    local reloaded = savedbuffs.load(store)
    assert.are.same(
      { { ["30099"] = "hidden" }, { ["30099"] = true } },
      { reloaded.buffCategories(), reloaded.keepUp() }
    )
  end)

  it(
    "keeps a family up from Keep up on any of its members, reading an older Keep up on a member as its family",
    function()
      local antifire, antipoison, salve = 30093, 30094, -49039
      local store = fakeStore({ keepUp = { [tostring(antipoison)] = true } })
      local s = savedbuffs.load(store)
      assert.are.same({ { "antipoison" }, {} }, { s.keptFamilies(), s.keepUp() })
      s.setKeepUp(antifire, true)
      assert.are.same({ true, true, false }, { s.keepsUp(antifire), s.keepsUp(antipoison), s.keepsUp(salve) })
      s.setKeepUp(salve, true)
      s.setKeepUp(antipoison, false)
      assert.are.same({ "antifire", "overload" }, savedbuffs.load(store).keptFamilies())
      assert.is_true(savedbuffs.load(store).keepsUp(salve))
    end
  )

  it(
    "saves an older Keep up on a family member as its family at once, its member seen, whatever is saved next",
    function()
      local antifire, boneShield = 30093, 30099
      local store = fakeStore({ keepUp = { [tostring(antifire)] = true } })
      local s = savedbuffs.load(store)
      assert.are.equal(antifire, s.seenFamilies().antifire)
      s.setKeepUp(boneShield, true)
      local reloaded = savedbuffs.load(store)
      assert.are.same({ { "antifire" }, { [tostring(boneShield)] = true } }, {
        reloaded.keptFamilies(),
        reloaded.keepUp(),
      })
      assert.are.equal(antifire, reloaded.seenFamilies().antifire)
    end
  )

  it("keeps the families a profile keeps up across loads, dropping unknown ones", function()
    local store = fakeStore({ missingBuffs = { families = { "antifire", "nope", "antifire", 5 }, always = 1 } })
    local s = savedbuffs.load(store)
    assert.are.same({ "antifire" }, s.keptFamilies())
    s.setKeptFamilies({ "overload", "familiar" })
    assert.are.same({ "overload", "familiar" }, s.keptFamilies())
    assert.are.same({ "overload", "familiar" }, savedbuffs.load(store).keptFamilies())
  end)

  it("records the member of each family seen, saving only a change, and lets a shared member fill only gaps", function()
    local salve, antifire = -49039, 30093
    local store = fakeStore({ seenFamilies = { antifire = 1, overload = salve, nope = salve } })
    local s = savedbuffs.load(store)
    assert.are.same({ overload = salve }, s.seenFamilies())
    s.seeBuff(antifire)
    s.seeBuff(salve)
    local writes = store.writes
    s.seeBuff(salve)
    s.seeBuff(26466)
    assert.are.equal(writes, store.writes)
    local seen = { overload = salve, antifire = antifire, prayerRenewal = salve, antipoison = salve }
    assert.are.same(seen, savedbuffs.load(store).seenFamilies())
  end)

  it("keeps the effect each kind's icon stands for across loads, saving only a change", function()
    local store = fakeStore({ buffEffects = { buffs = { ["5"] = "SPRITE_FOCUS", ["6"] = 3, x = "WISE" }, nope = {} } })
    local s = savedbuffs.load(store)
    assert.are.same({ "SPRITE_FOCUS", nil }, { s.buffEffect("buffs", 5), s.buffEffect("buffs", 6) })
    local writes = store.writes
    s.setBuffEffect("buffs", 5, "SPRITE_FOCUS")
    assert.are.equal(writes, store.writes)
    s.setBuffEffect("player", 5, "WISE")
    s = savedbuffs.load(store)
    assert.are.same({ "SPRITE_FOCUS", "WISE" }, { s.buffEffect("buffs", 5), s.buffEffect("player", 5) })
  end)

  it("lists each debuff seen once and keeps tracked choices per kind, dropping malformed entries", function()
    local store = fakeStore({ trackedTarget = { ["1"] = 5 } })
    local s = savedbuffs.load(store)
    s.seeDebuff("target", 26104)
    local writes = store.writes
    s.seeDebuff("target", 26104)
    assert.are.equal(writes, store.writes)
    s.setTracked("target", 30098, false)
    s.seeDebuff("target", 30098)
    s.setTracked("player", 26103, true)
    local reloaded = savedbuffs.load(store)
    assert.are.same({ ["26104"] = "seen", ["30098"] = false }, reloaded.tracked("target"))
    assert.are.same({ ["26103"] = true }, reloaded.tracked("player"))
  end)

  it("drops icon keys that are not whole numbers from every icon map, keeping item icons", function()
    local s = savedbuffs.load(fakeStore({
      auras = { abc = "upkeep", ["-49039"] = "upkeep" },
      keepUp = { ["1.5"] = true, ["-52299"] = true },
      trackedTarget = { abc = true, ["30098"] = "seen" },
    }))
    assert.are.same({
      { ["-49039"] = "upkeep" },
      { ["-52299"] = true },
      { ["30098"] = "seen" },
    }, { s.buffCategories(), s.keepUp(), s.tracked("target") })
  end)

  it("keeps each kind's icon order across loads, dropping entries that are not whole numbers", function()
    local store = fakeStore({ orderTarget = { 30098.0, "x", 1.5, 14395 } })
    local s = savedbuffs.load(store)
    s.setOrder("buffs", { 27432, -49039 })
    local orders = savedbuffs.load(store).orders()
    assert.are.same({ { 27432, -49039 }, { 30098, 14395 }, {} }, { orders.buffs, orders.target, orders.player })
  end)

  it("counts each change to buff rows, tracking or order, and not a repeat of a known icon", function()
    local s = savedbuffs.load(fakeStore())
    local function counts(change, ...)
      local before = s.buffsVersion()
      s[change](...)
      return s.buffsVersion() > before
    end
    assert.is_true(counts("seeDebuff", "target", 26104))
    assert.is_false(counts("seeDebuff", "target", 26104))
    assert.is_true(counts("setBuffCategory", 30099, "hidden"))
    assert.is_true(counts("setTracked", "target", 26104, true))
    assert.is_true(counts("setOrder", "buffs", { 30099 }))
  end)

  it("keeps the weapons each icon shows with by kind, dropping malformed ones", function()
    local store = fakeStore({ auraRules = { buffs = { ["30099"] = 5, x = {}, ["30100"] = { hands = "dual" } } } })
    local s = savedbuffs.load(store)
    assert.are.equal("any", s.buffRule("buffs", 30099).hands)
    assert.are.equal("dual", s.buffRule("buffs", 30100).hands)
    s.setBuffRule("target", 30099, showrules.read({ styles = { melee = true } }))
    s = savedbuffs.load(store)
    assert.are.same({ melee = true }, s.buffRule("target", 30099).styles)
    assert.is_nil(s.buffRule("player", 30099).styles)
  end)

  it("keeps an ability's weapons and Keep up by its key, as an added row holds it, across loads", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    s.setBuffRule("buffs", "DEFENCE_RESONANCE", showrules.read({ hands = "two" }))
    s.setKeepUp("DEFENCE_RESONANCE", true)
    s = savedbuffs.load(store)
    assert.are.same(
      { "two", true, false },
      { s.buffRule("buffs", "DEFENCE_RESONANCE").hands, s.keepsUp("DEFENCE_RESONANCE"), s.keepsUp("DEFENCE_REFLECT") }
    )
    assert.are.same({ "buffs", "DEFENCE_RESONANCE" }, { savedbuffs.kindOf("DEFENCE_RESONANCE") })
    assert.are.same({ "target", 14310 }, { savedbuffs.kindOf("target:14310") })
  end)

  it("keeps each row's timer bars across loads, saving only what differs", function()
    local store = fakeStore({ auraTimers = { playerDebuffs = { show = "bars", width = 9000, grow = "sideways" } } })
    local s = savedbuffs.load(store)
    local debuffs = s.buffTimers("playerDebuffs")
    assert.are.same({ "bars", 1000, "down" }, { debuffs.show, debuffs.width, debuffs.grow })
    assert.is_true(s.setBuffTimer("combatBuffs", "style", "thin"))
    assert.is_false(s.setBuffTimer("combatBuffs", "style", "thin"))
    assert.is_false(s.setBuffTimer("combatBuffs", "grow", "centerdown"))
    assert.are.equal("style", debuffs.colourBy)
    assert.is_true(s.setBuffTimer("combatBuffs", "colourBy", "row"))
    assert.is_false(s.setBuffTimer("combatBuffs", "colourBy", "rainbow"))
    assert.are.same(
      { playerDebuffs = { show = "bars", width = 1000 }, combatBuffs = { style = "thin", colourBy = "row" } },
      store.data.auraTimers
    )
    assert.are.equal("thin", savedbuffs.load(store).buffTimers("combatBuffs").style)
  end)

  it("matches a debuff row's bars to what it is anchored to until the player gives them a width", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local function matches()
      return { s.buffTimers("playerDebuffs").match, s.buffTimers("targetDebuffs").match }
    end
    assert.are.same({ true, true, false }, { matches()[1], matches()[2], s.buffTimers("combatBuffs").match })
    s.setBuffTimer("playerDebuffs", "match", false)
    s = savedbuffs.load(store)
    assert.are.same({ false, true }, matches())
    assert.are.same({ playerDebuffs = { match = false } }, store.data.auraTimers)
  end)

  it("gives a debuff in an added row its own row's border until the added one has its own", function()
    local s = savedbuffs.load(fakeStore())
    local name = s.addBuffRow()
    local white, gold = tileborder.new(0xffffff, 2, false), tileborder.new(0xf2c66d, 1, false)
    local function borders()
      local out = {}
      for i, kind in ipairs({ "buffs", "player", "target" }) do
        out[i] = s.rowTile(name, "border", kind)
      end
      return out
    end
    assert.are.same({ tileborder.HUD.square, tileborder.DEBUFF, tileborder.DEBUFF }, borders())
    s.setBuffTimer("targetDebuffs", "border", white)
    assert.are.same({ tileborder.HUD.square, tileborder.DEBUFF, white }, borders())
    assert.are.equal(white, s.rowTile("targetDebuffs", "border", "target"))
    s.setBuffTimer(name, "border", gold)
    assert.are.same({ gold, gold, gold }, borders())
  end)

  it("keeps each buff's bar colour and each combat style's across loads, a style's starting as the game's", function()
    local store = fakeStore({ auraColours = { ["1"] = "red" }, styleColours = { magic = -5, bogus = 1 } })
    local s = savedbuffs.load(store)
    assert.are.same({ nil, style.STYLE_COLOURS.magic }, { s.buffColour(30099), s.styleColour("magic") })
    assert.is_true(s.setBuffColour(30099, 0x123456))
    assert.is_false(s.setBuffColour(30099, 0x123456))
    assert.is_true(s.setBuffColour(26466, 0x222222, true))
    -- A preview of no colour of its own, as a cancelled drag shows, puts the buff back to none.
    assert.is_true(s.setBuffColour(26466, nil, true))
    assert.is_nil(s.buffColour(26466))
    assert.is_true(s.setBuffColour("DEFENCE_RESONANCE", 0x333333))
    assert.is_true(s.setStyleColour("ranged", 0x00ff00))
    assert.is_false(s.setStyleColour("bogus", 0x00ff00))
    local reloaded = savedbuffs.load(store)
    assert.are.same(
      { 0x123456, 0x00ff00, style.STYLE_COLOURS.defensive },
      { reloaded.buffColour(30099), reloaded.styleColour("ranged"), reloaded.styleColour("defensive") }
    )
    assert.is_nil(reloaded.buffColour(26466))
    assert.are.equal(0x333333, reloaded.buffColour("DEFENCE_RESONANCE"))
  end)

  it("keeps the background and border of a row's icons and of one buff's, until each goes back", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local border = tileborder.new(0x112233, 3, true)
    assert.is_nil(s.buffIcon(30099))
    assert.is_true(s.setBuffTimer("combatBuffs", "border", border))
    assert.is_true(s.setBuffIcon(30099, "background", 0x445566))
    assert.is_true(s.setBuffIcon(30099, "border", border))
    local writes = store.writes
    assert.is_true(s.setBuffIcon(30099, "background", 0x777777, true))
    assert.are.equal(writes, store.writes)
    s = savedbuffs.load(store)
    local art, row = s.buffIcon(30099), s.buffTimers("combatBuffs")
    assert.are.same({ 0x445566, border, border }, { art.background, art.border, timerbars.tile(row, "border") })
    assert.are.equal(tileicon.BACKGROUND, timerbars.tile(row, "background"))
    s.setBuffIcon(30099, "background", nil)
    s.setBuffIcon(30099, "border", nil)
    s.setBuffTimer("combatBuffs", "border", "default")
    s = savedbuffs.load(store)
    assert.is_nil(s.buffIcon(30099))
    assert.are.equal(tileborder.HUD.square, timerbars.tile(s.buffTimers("combatBuffs"), "border"))
  end)

  it("moves an added buff row to another place in the list, across loads", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local first, second = s.addBuffRow(), s.addBuffRow()
    assert.is_true(s.moveBuffRow(second, 1))
    assert.are.same({ second, first }, savedbuffs.load(store).addedBuffRowNames())
  end)

  it("copies an added buff row with its buffs and settings, each free to change alone", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local first = s.addBuffRow()
    s.setBuffRow(first, "title", "Defensives and more")
    s.setInBuffRow(first, 14222, true)
    s.setBuffTimer(first, "show", "bars")
    local copy = s.duplicateBuffRow(first)
    s.setInBuffRow(first, 26466, true)
    s.setBuffRowLabel(first, "Time", "size", 16)
    local group = savedbuffs.load(store).addedBuffRow(copy)
    assert.are.same(
      { "buffs2", "Defensives and copy", { 14222 }, "bars", "hud" },
      { copy, group.title, group.sprites, group.timers.show, group.labels.Time.size }
    )
  end)

  it("makes, renames, fills and deletes added buff rows, keeping them across loads", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local first = s.addBuffRow()
    local version = s.addedBuffRowsVersion()
    assert.are.same({ "buffs1", "Buff bar 1" }, { first, s.addedBuffRow(first).title })
    assert.is_true(s.setBuffRow(first, "title", "  Defensives up  "))
    assert.is_false(s.setBuffRow(first, "title", "   "))
    assert.is_true(s.setInBuffRow(first, 14222, true))
    assert.is_true(s.setInBuffRow(first, 26466, true))
    assert.is_false(s.setInBuffRow(first, 14222, true))
    s.setBuffRowOrder(first, { 26466, 14222 })
    s.setBuffRow(first, "size", 99)
    assert.is_true(s.setBuffTimer(first, "show", "bars"))
    assert.is_true(s.setBuffRowLabel(first, "Time", "size", 16))
    assert.is_true(s.addedBuffRowsVersion() > version)
    local second = s.addBuffRow()
    assert.are.equal("buffs2", second)
    s.addBuffRow()
    assert.is_true(s.deleteBuffRow(second))
    assert.is_false(s.deleteBuffRow(second))

    local reloaded = savedbuffs.load(store)
    assert.are.same({ "buffs1", "buffs3" }, reloaded.addedBuffRowNames())
    local group = reloaded.addedBuffRow(first)
    assert.are.same(
      { "Defensives up", { 26466, 14222 }, 56, "bars", 16 },
      { group.title, group.sprites, group.size, reloaded.buffTimers(first).show, group.labels.Time.size }
    )
    assert.are.same({ "integer", "integer" }, { math.type(s.addedBuffRow(first).size), math.type(group.size) })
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
    assert.is_nil(savedbuffrows.rowNumber("custom1"))
  end)

  it("holds a debuff beside a buff of the same icon in an added row, sharing its bar colour", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local name = s.addBuffRow()
    local onYou, onTarget = savedbuffrows.debuffEntry("player", 14310), savedbuffrows.debuffEntry("target", 14310)
    s.setInBuffRow(name, 14310, true)
    s.setInBuffRow(name, onYou, true)
    assert.is_false(s.addedBuffRowsReadTarget())
    s.setInBuffRow(name, onTarget, true)
    assert.is_true(s.addedBuffRowsReadTarget())
    s.setBuffRow(name, "on", false)
    assert.is_false(s.addedBuffRowsReadTarget())
    s.setBuffColour(onYou, 0x123456)
    assert.are.equal(0x123456, s.buffColour(14310))
    store.data.buffGroups[1].sprites[4] = "enemy:14310"
    assert.are.same({ 14310, onYou, onTarget }, savedbuffs.load(store).addedBuffRow(name).sprites)
    assert.are.same({ "target", 14310 }, { savedbuffrows.debuffOf(onTarget) })
    assert.is_nil(savedbuffrows.debuffOf("DEFENCE_RESONANCE"))
  end)

  it("turns an added row off and on, saving it only while off", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local name = s.addBuffRow()
    assert.is_true(s.addedBuffRow(name).on)
    assert.is_nil(store.data.buffGroups[1].on)
    s.setBuffRow(name, "on", false)
    assert.are.same({ false, false }, { store.data.buffGroups[1].on, savedbuffs.load(store).addedBuffRow(name).on })
    s.setBuffRow(name, "on", true)
    assert.is_nil(store.data.buffGroups[1].on)
  end)

  it("keeps ability keys in an added row beside sprites, in its order", function()
    local store = fakeStore()
    local s = savedbuffs.load(store)
    local name = s.addBuffRow()
    assert.is_true(s.setInBuffRow(name, "DEFENCE_RESONANCE", true))
    assert.is_true(s.setInBuffRow(name, 26466, true))
    s.setBuffRowOrder(name, { 26466, "DEFENCE_RESONANCE", "lower case", {} })
    assert.are.same({ 26466, "DEFENCE_RESONANCE" }, savedbuffs.load(store).addedBuffRow(name).sprites)
  end)
end)
