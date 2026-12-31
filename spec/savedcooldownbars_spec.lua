local fakeStore = require("spec/support/fake_store")
local buffmatch = require("src/track/buffmatch")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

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
  return savedcooldownbars.load(barsStore({
    major = { styles = { magic = { "X", "Y" } } },
    rotation = { styles = { magic = { "A", "B", "C" } } },
    utility = { keys = { "U" } },
  }))
end

describe("savedcooldownbars", function()
  it("fills every style and Utility from the presets on the first load", function()
    local s = savedcooldownbars.load(fakeStore())
    for style, lists in pairs(presets.STYLES) do
      assert.are.same(lists.major, s.barAbilities("major", style), style)
      assert.are.same(lists.rotation, s.barAbilities("rotation", style), style)
    end
    assert.are.same(presets.UTILITY, s.barAbilities("utility", "melee"))
  end)

  it("fills from the presets only while nothing is saved, so a list emptied on purpose stays empty", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    for _, key in ipairs(presets.STYLES.ranged.rotation) do
      s.removeAbility("rotation", "ranged", key)
    end
    assert.are.same({}, savedcooldownbars.load(store).barAbilities("rotation", "ranged"))
  end)

  it("shows a per-style bar as empty until a style is known", function()
    assert.are.same({}, savedcooldownbars.load(fakeStore()).barAbilities("major", nil))
  end)

  it("holds an ability on as many bars as it is added to, once on each", function()
    local s = edited()
    assert.is_true(s.addAbility("rotation", "magic", "X"))
    assert.is_true(s.addAbility("utility", "magic", "X"))
    assert.is_false(s.addAbility("rotation", "magic", "X"))
    assert.are.same({ "A", "B", "C", "X" }, s.barAbilities("rotation", "magic"))
    assert.are.same({ "X", "Y" }, s.barAbilities("major", "magic"))
    assert.are.same({ "U", "X" }, s.barAbilities("utility", "ranged"))
    assert.are.same({}, s.barAbilities("rotation", "ranged"))
    s.removeAbility("major", "magic", "X")
    assert.are.same({ "Y" }, s.barAbilities("major", "magic"))
    assert.are.same({ "A", "B", "C", "X" }, s.barAbilities("rotation", "magic"))
  end)

  it("takes a list in place of the one it has, each ability once, and leaves the other lists as they were", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    local major = util.copy(s.barAbilities("major", "magic"))
    s.setAbilities("rotation", "magic", { "PRAYER_PIETY", "ITEM_SUPER_RESTORE", "PRAYER_PIETY", "MAGIC_CHAIN" })
    local reloaded = savedcooldownbars.load(store)
    assert.are.same({ "PRAYER_PIETY", "ITEM_SUPER_RESTORE", "MAGIC_CHAIN" }, reloaded.barAbilities("rotation", "magic"))
    assert.are.same(major, reloaded.barAbilities("major", "magic"))
    s.setAbilities("rotation", "magic", {})
    assert.are.same({}, savedcooldownbars.load(store).barAbilities("rotation", "magic"))
  end)

  it("holds 60 abilities on a bar and 40 added bars", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    for i = 1, 60 do
      s.addAbility("utility", nil, "K" .. i)
    end
    for _ = 1, 39 do
      s.addCooldownBar()
    end
    local reloaded = savedcooldownbars.load(store)
    assert.are.equal(60 + #presets.UTILITY, #reloaded.barAbilities("utility", nil))
    assert.are.equal(44, #reloaded.cooldownBarNames())
  end)

  it("saves only the bar a change is made to", function()
    local store = barsStore({ major = {} })
    local s = savedcooldownbars.load(store)
    local writes = store.writes
    s.setCooldownBar("major", "gap", 5)
    assert.are.equal(writes + 1, store.writes)
    assert.are.equal(5, store.data["bar/major"].gap)
  end)

  it("drops the characters the game reads as markup from a bar's title", function()
    local s = edited()
    s.setCooldownBar("rotation", "title", " <br>Main bar\n")
    assert.are.equal("brMain bar", s.cooldownBar("rotation").title)
  end)

  it("duplicates a bar with its settings and lists, apart from the first", function()
    local s = edited()
    s.setCooldownBar("rotation", "size", 50)
    local copy = s.duplicateCooldownBar("rotation")
    assert.are.same({ "custom1", "Rotation copy", 50 }, { copy, s.cooldownBar(copy).title, s.cooldownBar(copy).size })
    s.removeAbility(copy, "magic", "A")
    assert.are.same({ "A", "B", "C" }, s.barAbilities("rotation", "magic"))
    assert.are.same({ "B", "C" }, s.barAbilities(copy, "magic"))
  end)

  it("shows a bar as timer bars across loads and in its copy, saving only what differs", function()
    local store = barsStore({ major = { timers = { show = "bars", height = 1 } } })
    local s = savedcooldownbars.load(store)
    assert.are.same({ "bars", 12 }, { s.cooldownBar("major").timers.show, s.cooldownBar("major").timers.height })
    assert.is_true(s.setCooldownBarTimer("major", "longest", false))
    assert.is_false(s.setCooldownBarTimer("major", "longest", false))
    assert.is_false(s.setCooldownBarTimer("major", "style", "round"))
    assert.are.same({ show = "bars", height = 12, longest = false }, store.data["bar/major"].timers)
    local copy = s.duplicateCooldownBar("major")
    s.setCooldownBarTimer(copy, "show", "icons")
    assert.are.equal("bars", savedcooldownbars.load(store).cooldownBar("major").timers.show)
    assert.are.equal("icons", savedcooldownbars.load(store).cooldownBar(copy).timers.show)
    assert.are.same({ height = 12, longest = false }, store.data["bar/" .. copy].timers)
  end)

  it("keeps a style's own list for two-handed or dual wield, shown with those hands until emptied", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    local dual = savedcooldownbars.listId("magic", "dual")
    assert.is_true(s.addAbility("major", dual, "D"))
    assert.are.same(
      { { "D" }, s.barAbilities("major", "magic") },
      { s.shownAbilities("major", "magic", "dual"), s.shownAbilities("major", "magic", "two") }
    )
    local reloaded = savedcooldownbars.load(store)
    assert.are.same({ "D" }, reloaded.barAbilities("major", dual))
    -- An emptied list shows the style's own again, and is saved as nothing.
    reloaded.removeAbility("major", dual, "D")
    assert.are.same(reloaded.barAbilities("major", "magic"), reloaded.shownAbilities("major", "magic", "dual"))
    assert.is_nil(store.data["bar/major"].styles[dual])
  end)

  it("moves a bar to another place in the list, built-in or added, across loads", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    local added = s.addCooldownBar()
    assert.is_true(s.moveCooldownBar(added, 1))
    assert.is_false(s.moveCooldownBar(added, 1))
    assert.are.same(added, s.cooldownBarNames()[1])
    local reloaded = savedcooldownbars.load(store)
    assert.are.same(s.cooldownBarNames(), reloaded.cooldownBarNames())
    assert.is_true(reloaded.deleteCooldownBar(added))
    assert.is_nil(require("src/lib/util").indexOf(savedcooldownbars.load(store).cooldownBarNames(), added))
  end)

  it("moves and swaps abilities within a bar's list", function()
    local s = edited()
    s.moveAbility("rotation", "magic", "C", 1)
    assert.are.same({ "C", "A", "B" }, s.barAbilities("rotation", "magic"))
    s.swapAbilities("rotation", "magic", "C", "B")
    assert.are.same({ "B", "A", "C" }, s.barAbilities("rotation", "magic"))
  end)

  it("keeps both lists when a bar switches between shared and per style", function()
    local s = edited()
    s.setCooldownBar("rotation", "shared", true)
    assert.are.same({}, s.barAbilities("rotation", "magic"))
    s.addAbility("rotation", "magic", "S")
    s.setCooldownBar("rotation", "shared", false)
    assert.are.same({ "A", "B", "C" }, s.barAbilities("rotation", "magic"))
    s.setCooldownBar("rotation", "shared", true)
    assert.are.same({ "S" }, s.barAbilities("rotation", "ranged"))
  end)

  it("clamps display settings, says whether one changed, and restores them from the store as integers", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    s.setCooldownBar("major", "size", 80)
    s.setCooldownBar("major", "perRow", 0)
    assert.is_false(s.setCooldownBar("major", "grow", "sideways"))
    assert.is_true(s.setCooldownBar("major", "grow", "left"))
    assert.is_false(s.setCooldownBar("major", "grow", "left"))
    store.data["bar/major"].size = 56.0
    local major = savedcooldownbars.load(store).cooldownBar("major")
    assert.are.same({ 56, 1, "left" }, { major.size, major.perRow, major.grow })
    assert.are.equal("integer", math.type(major.size))
  end)

  it("saves a whole size and row length as integers, as loading reads them", function()
    local s = savedcooldownbars.load(fakeStore())
    s.setCooldownBar("major", "size", 40.0)
    s.setCooldownBar("major", "perRow", 3.0)
    local major = s.cooldownBar("major")
    assert.are.same({ "integer", "integer" }, { math.type(major.size), math.type(major.perRow) })
  end)

  it("starts with Defensives and Conjures added, and deletes only added bars with their saved values", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    assert.are.same(
      { "Defensives", presets.DEFENSIVES },
      { s.cooldownBar("custom1").title, s.cooldownBar("custom1").keys }
    )
    assert.are.same({ "Conjures", presets.CONJURES }, { s.cooldownBar("custom2").title, s.cooldownBar("custom2").keys })
    assert.are.same({ necromancy = true }, s.cooldownBar("custom2").rule.styles)
    assert.are.equal("custom3", s.addCooldownBar())
    s.setCooldownBar("custom2", "title", "Defensives and more than twenty")
    s.deleteCooldownBar("custom1")
    s.deleteCooldownBar("major")
    assert.is_nil(store.data["bar/custom1"])
    local reloaded = savedcooldownbars.load(store)
    assert.are.same({ "major", "rotation", "utility", "custom2", "custom3" }, reloaded.cooldownBarNames())
    assert.are.equal("Defensives and more", reloaded.cooldownBar("custom2").title)
    assert.is_true(reloaded.cooldownBar("custom2").shared)
    assert.are.equal("custom4", reloaded.addCooldownBar())
  end)

  it("reads a bar saved before labels had settings with its keybinds and seconds as those labels' Show", function()
    local s = savedcooldownbars.load(barsStore({ major = { keybinds = false, seconds = false }, rotation = {} }))
    local major, rotation = s.cooldownBar("major").labels, s.cooldownBar("rotation").labels
    assert.are.same(
      { false, false, true, false },
      { major.keybind.on, major.seconds.on, major.count.on, major.name.on }
    )
    local keybind, seconds = rotation.keybind, rotation.seconds
    assert.are.same({ true, true, 7, 5 }, { keybind.on, seconds.on, keybind.place, seconds.place })
    assert.are.same({
      on = true,
      place = 3,
      outside = false,
      align = "center",
      full = false,
      x = 0,
      y = 0,
      size = "hud",
      colour = "hud",
    }, rotation.count)
  end)

  it("saves a label's setting, shows a previewed one unsaved, and gives a new bar Major's", function()
    local store = barsStore({ major = {}, rotation = {}, utility = {} })
    local s = savedcooldownbars.load(store)
    s.setCooldownBarLabel("major", "name", "on", true)
    local writes, version = store.writes, s.cooldownBarsVersion()
    assert.is_true(s.setCooldownBarLabel("major", "keybind", "colour", 0x9fd3ee, true))
    assert.are.same({ writes, true }, { store.writes, s.cooldownBarsVersion() ~= version })
    assert.is_false(s.setCooldownBarLabel("major", "keybind", "colour", "pink"))
    assert.is_true(s.setCooldownBarLabel("major", "keybind", "colour", 0x9fd3ee))
    assert.are.equal(writes + 1, store.writes)
    assert.are.equal(0x9fd3ee, savedcooldownbars.load(store).cooldownBar("major").labels.keybind.colour)
    assert.is_false(s.setCooldownBarLabel("major", "keybind", "colour", 0x9fd3ee))
    s.setCooldownBar("major", "buffStyle", "bar")
    s.setCooldownBar("major", "indicators", "left")
    local name = s.addCooldownBar()
    assert.are.same(s.cooldownBar("major").labels, s.cooldownBar(name).labels)
    assert.are.same({ "bar", "left" }, { s.cooldownBar(name).buffStyle, s.cooldownBar(name).indicators })
    s.setCooldownBarLabel(name, "keybind", "x", 4)
    assert.are.equal(0, s.cooldownBar("major").labels.keybind.x)
  end)

  it("reads the target while a bar shows the time of a debuff one of its abilities leaves", function()
    local s = savedcooldownbars.load(fakeStore({}))
    for _, name in ipairs(s.cooldownBarNames()) do
      for _, style in ipairs(savedcooldownbars.STYLES) do
        for key in pairs(buffmatch.DEBUFFS) do
          s.removeAbility(name, style, key)
        end
      end
    end
    assert.is_false(s.cooldownBarsReadTarget())
    s.addAbility("major", "necromancy", "NECROMANCY_BLOAT")
    assert.is_true(s.cooldownBarsReadTarget())
    s.setCooldownBar("major", "targetTime", false)
    assert.is_false(s.cooldownBarsReadTarget())
    s.setCooldownBar("major", "targetTime", true)
    s.setCooldownBar("major", "on", false)
    assert.is_false(s.cooldownBarsReadTarget())
  end)

  it("draws a bar's icons on the HUD's background and border until it has its own", function()
    local store = barsStore({ major = {}, rotation = {} })
    local s = savedcooldownbars.load(store)
    local function tile(name)
      local bar = s.cooldownBar(name)
      local square = tileborder.HUD.square
      return { tileicon.forRecord(bar, "background", square), tileicon.forRecord(bar, "border", square) }
    end
    assert.are.same({ tileicon.BACKGROUND, tileborder.HUD.square }, tile("major"))
    local border = tileborder.new(0x112233, 3, true)
    assert.is_true(s.setCooldownBar("major", "background", 0x445566))
    assert.is_true(s.setCooldownBar("major", "border", border))
    assert.is_false(s.setCooldownBar("major", "border", "pink"))
    s = savedcooldownbars.load(store)
    assert.are.same({ 0x445566, border }, tile("major"))
    assert.are.same({ tileicon.BACKGROUND, tileborder.HUD.square }, tile("rotation"))
    s.setCooldownBar("major", "border", "default")
    assert.are.same({ 0x445566, tileborder.HUD.square }, tile("major"))
  end)

  it("keeps which weapon specials are used from an Essence of Finality", function()
    local store = fakeStore()
    savedcooldownbars.load(store).setFromEssence("WEAPON_INSTABILITY", true)
    local s = savedcooldownbars.load(store)
    assert.are.same({ true, false }, { s.fromEssence("WEAPON_INSTABILITY"), s.fromEssence("WEAPON_BALANCE_BY_FORCE") })
    s.setFromEssence("WEAPON_INSTABILITY", false)
    assert.is_false(savedcooldownbars.load(store).fromEssence("WEAPON_INSTABILITY"))
  end)

  it("keeps how an ability's icon was changed, and drops it once nothing is left of it", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    s.setTileIcon("WEAPON_INSTABILITY", "icon", -5)
    s.setTileIcon("WEAPON_INSTABILITY", "zoom", 140)
    s.setTileIcon("MAGIC_IMPACT", "x", 10)
    s.setTileIcon("MAGIC_IMPACT", "x", 0)
    s = savedcooldownbars.load(store)
    assert.are.same({ icon = -5, zoom = 140, x = 0, y = 0 }, s.tileIcon("WEAPON_INSTABILITY"))
    assert.is_nil(s.tileIcon("MAGIC_IMPACT"))
    s.setTileIcon("WEAPON_INSTABILITY", "icon", nil)
    assert.are.same({ zoom = 140, x = 0, y = 0 }, s.tileIcon("WEAPON_INSTABILITY"))
    s.setTileIcon("WEAPON_INSTABILITY", "zoom", 100)
    assert.is_nil(savedcooldownbars.load(store).tileIcon("WEAPON_INSTABILITY"))
  end)

  it("shows an icon's previewed colour unsaved, saves it once, and gives the bar's back", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    s.setTileIcon("MAGIC_IMPACT", "zoom", 140)
    for field, value in pairs({ background = 0x112233, border = tileborder.new(0x112233, 2, false) }) do
      local writes = store.writes
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, value, true))
      assert.are.equal(writes, store.writes)
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, value))
      assert.is_false(s.setTileIcon("MAGIC_IMPACT", field, value))
      assert.is_false(s.setTileIcon("MAGIC_IMPACT", field, "pink"))
      assert.are.equal(value, savedcooldownbars.load(store).tileIcon("MAGIC_IMPACT")[field])
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, nil))
      assert.is_nil(savedcooldownbars.load(store).tileIcon("MAGIC_IMPACT")[field])
    end
  end)

  it("keeps a label's settings and a name of an icon's own across loads, until each goes back to its bar's", function()
    local store = fakeStore()
    local s = savedcooldownbars.load(store)
    local own = {
      on = true,
      place = 7,
      outside = true,
      align = "left",
      full = false,
      x = 1,
      y = -2,
      size = 12,
      colour = 0xffffff,
    }
    assert.is_true(s.setTileLabel("MAGIC_IMPACT", "keybind", own))
    assert.is_false(s.setTileLabel("MAGIC_IMPACT", "keybind", own))
    s.setTileIcon("MAGIC_IMPACT", "text", "Zap")
    s = savedcooldownbars.load(store)
    assert.are.same(
      { { keybind = own }, "Zap" },
      { s.tileIcon("MAGIC_IMPACT").labels, s.tileIcon("MAGIC_IMPACT").text }
    )
    s.setTileLabel("MAGIC_IMPACT", "keybind", nil)
    s.setTileIcon("MAGIC_IMPACT", "text", nil)
    assert.is_nil(savedcooldownbars.load(store).tileIcon("MAGIC_IMPACT"))
  end)

  it(
    "starts the keybind at the bottom left, with the ability and item names along the top and the count at its right",
    function()
      local places = {}
      for _, def in ipairs(tileicon.LABELS) do
        places[def.id] = def.default.place
      end
      assert.are.same({ 2, 2, 7, 3 }, { places.name, places.itemName, places.keybind, places.count })
      assert.are.equal("top", savedcooldownbars.bar().indicators)
    end
  )

  it("starts the ammo icon's name along the top, clear of its count, until the player changes it", function()
    local store = fakeStore()
    local function name()
      local art = savedcooldownbars.load(store).tileIcon(ids.AMMO_KEY)
      return art and art.labels and art.labels.itemName and art.labels.itemName.place
    end
    assert.are.equal(2, name())
    -- A profile whose bars were saved without it starts with it too.
    local s = savedcooldownbars.load(store)
    s.setCooldownBar("major", "size", 40)
    assert.are.equal(2, name())
    s.setTileLabel(ids.AMMO_KEY, "itemName", nil)
    assert.is_nil(name())
  end)
end)
