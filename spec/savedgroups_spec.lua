local fakeStore = require("spec/support/fake_store")
local buffmatch = require("src/track/buffmatch")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local savedgroups = require("src/settings/savedgroups")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")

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
    assert.are.equal(44, #reloaded.groupNames())
  end)

  it("saves only the bar a change is made to", function()
    local store = barsStore({ major = {} })
    local s = savedgroups.load(store)
    local writes = store.writes
    s.setGroup("major", "gap", 5)
    assert.are.equal(writes + 1, store.writes)
    assert.are.equal(5, store.data["bar/major"].gap)
  end)

  it("drops the characters the game reads as markup from a bar's title", function()
    local s = edited()
    s.setGroup("rotation", "title", " <br>Main bar\n")
    assert.are.equal("brMain bar", s.group("rotation").title)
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

  it("shows a bar as timer bars across loads and in its copy, saving only what differs", function()
    local store = barsStore({ major = { timers = { show = "bars", height = 1 } } })
    local s = savedgroups.load(store)
    assert.are.same({ "bars", 12 }, { s.group("major").timers.show, s.group("major").timers.height })
    assert.is_true(s.setGroupTimer("major", "longest", false))
    assert.is_false(s.setGroupTimer("major", "longest", false))
    assert.is_false(s.setGroupTimer("major", "style", "round"))
    assert.are.same({ show = "bars", height = 12, longest = false }, store.data["bar/major"].timers)
    local copy = s.duplicateGroup("major")
    s.setGroupTimer(copy, "show", "icons")
    assert.are.equal("bars", savedgroups.load(store).group("major").timers.show)
    assert.are.equal("icons", savedgroups.load(store).group(copy).timers.show)
    assert.are.same({ height = 12, longest = false }, store.data["bar/" .. copy].timers)
  end)

  it("keeps a style's own list for two-handed or dual wield, shown with those hands until emptied", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    local dual = savedgroups.listId("magic", "dual")
    assert.is_true(s.add("major", dual, "D"))
    assert.are.same(
      { { "D" }, s.keys("major", "magic") },
      { s.shownKeys("major", "magic", "dual"), s.shownKeys("major", "magic", "two") }
    )
    local reloaded = savedgroups.load(store)
    assert.are.same({ "D" }, reloaded.keys("major", dual))
    -- An emptied list shows the style's own again, and is saved as nothing.
    reloaded.remove("major", dual, "D")
    assert.are.same(reloaded.keys("major", "magic"), reloaded.shownKeys("major", "magic", "dual"))
    assert.is_nil(store.data["bar/major"].styles[dual])
  end)

  it("moves a bar to another place in the list, built-in or added, across loads", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    local added = s.addGroup()
    assert.is_true(s.moveGroup(added, 1))
    assert.is_false(s.moveGroup(added, 1))
    assert.are.same(added, s.groupNames()[1])
    local reloaded = savedgroups.load(store)
    assert.are.same(s.groupNames(), reloaded.groupNames())
    assert.is_true(reloaded.deleteGroup(added))
    assert.is_nil(require("src/lib/util").indexOf(savedgroups.load(store).groupNames(), added))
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

  it("starts with Defensives and Conjures added, and deletes only added bars with their saved values", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    assert.are.same({ "Defensives", presets.DEFENSIVES }, { s.group("custom1").title, s.group("custom1").keys })
    assert.are.same({ "Conjures", presets.CONJURES }, { s.group("custom2").title, s.group("custom2").keys })
    assert.are.same({ necromancy = true }, s.group("custom2").rule.styles)
    assert.are.equal("custom3", s.addGroup())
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

  it("reads a bar saved before labels had settings with its keybinds and seconds as those labels' Show", function()
    local s = savedgroups.load(barsStore({ major = { keybinds = false, seconds = false }, rotation = {} }))
    local major, rotation = s.group("major").labels, s.group("rotation").labels
    assert.are.same(
      { false, false, true, false },
      { major.keybind.on, major.seconds.on, major.count.on, major.name.on }
    )
    local keybind, seconds = rotation.keybind, rotation.seconds
    assert.are.same({ true, true, 7, 5 }, { keybind.on, seconds.on, keybind.place, seconds.place })
    assert.are.same(
      { on = true, place = 3, outside = false, align = "center", x = 0, y = 0, size = "hud", colour = "hud" },
      rotation.count
    )
  end)

  it("saves a label's setting, shows a previewed one unsaved, and copies and resets a bar's labels", function()
    local store = barsStore({ major = {}, rotation = {}, utility = {} })
    local s = savedgroups.load(store)
    s.setLabel("major", "name", "on", true)
    local writes, version = store.writes, s.groupsVersion()
    assert.is_true(s.setLabel("major", "keybind", "colour", 0x9fd3ee, true))
    assert.are.same({ writes, true }, { store.writes, s.groupsVersion() ~= version })
    assert.is_false(s.setLabel("major", "keybind", "colour", "pink"))
    assert.is_true(s.setLabel("major", "keybind", "colour", 0x9fd3ee))
    assert.are.equal(writes + 1, store.writes)
    assert.are.equal(0x9fd3ee, savedgroups.load(store).group("major").labels.keybind.colour)
    assert.is_false(s.setLabel("major", "keybind", "colour", 0x9fd3ee))
    assert.is_true(s.setLabel("major", "keybind", "x", -3))
    s.setLabel("rotation", "name", "on", true)
    s.setLabel("rotation", "keybind", "colour", 0x9fd3ee)
    s.setLabel("rotation", "keybind", "x", -3)
    writes = store.writes
    s.copyLabels("major")
    assert.are.equal(writes + 1, store.writes)
    assert.are.same(s.group("major").labels, s.group("utility").labels)
    s.setLabel("utility", "keybind", "x", 4)
    assert.are.equal(-3, s.group("major").labels.keybind.x)
    s.setGroup("major", "buffStyle", "bar")
    s.setGroup("major", "buffRow", true)
    s.copyLabels("major")
    -- Whether the buff rows also show a buff is When to show's, which the labels leave alone.
    assert.are.same({ "bar", false }, { s.group("utility").buffStyle, s.group("utility").buffRow })
    s.setGroup("major", "indicators", "left")
    s.copyLabels("major")
    local added = s.group(s.addGroup())
    assert.are.same({ "left", "left", -3 }, { s.group("utility").indicators, added.indicators, added.labels.keybind.x })
    s.resetLabels("major")
    assert.are.same({ false, 0, "hud", "large", true, "top" }, {
      s.group("major").labels.name.on,
      s.group("major").labels.keybind.x,
      s.group("major").labels.keybind.colour,
      s.group("major").buffStyle,
      s.group("major").buffRow,
      s.group("major").indicators,
    })
  end)

  it("reads the target while a bar shows the time of a debuff one of its abilities leaves", function()
    local s = savedgroups.load(fakeStore({}))
    for _, name in ipairs(s.groupNames()) do
      for _, style in ipairs(savedgroups.STYLES) do
        for key in pairs(buffmatch.DEBUFFS) do
          s.remove(name, style, key)
        end
      end
    end
    assert.is_false(s.groupsReadTarget())
    s.add("major", "necromancy", "NECROMANCY_BLOAT")
    assert.is_true(s.groupsReadTarget())
    s.setGroup("major", "targetTime", false)
    assert.is_false(s.groupsReadTarget())
  end)

  it("colours a bar's tiles as every bar until it has its own, the light icon background on an earlier save", function()
    local store = barsStore({ major = {}, rotation = {} })
    local s = savedgroups.load(store)
    local function tile(name, field)
      return savedgroups.tile(s.group(name), s.tileColours(), field, "square")
    end
    assert.are.same(
      { tileicon.BACKGROUND, tileborder.HUD.square },
      { tile("major", "background"), tile("major", "border") }
    )
    assert.is_true(s.setTileColour("background", 0x445566))
    local border = tileborder.new(0x112233, 3, true)
    assert.is_true(s.setGroup("major", "border", border))
    assert.is_false(s.setGroup("major", "border", "pink"))
    s = savedgroups.load(store)
    assert.are.same({ 0x445566, border, 0x445566, tileborder.HUD.square }, {
      tile("major", "background"),
      tile("major", "border"),
      tile("rotation", "background"),
      tile("rotation", "border"),
    })
    local writes = store.writes
    assert.is_true(s.setTileColour("background", 0x777777, true))
    assert.are.equal(writes, store.writes)
    assert.is_true(s.setTileColour("background", 0x777777))
    assert.are.equal(0x777777, savedgroups.load(store).tileColours().background)
    s.setGroup("major", "border", "all")
    assert.are.equal(tileborder.HUD.square, tile("major", "border"))
  end)

  it("keeps the preset bars when every bar's tile colour is the first thing saved", function()
    local store = fakeStore()
    savedgroups.load(store).setTileColour("background", 0x222222)
    local s = savedgroups.load(store)
    assert.are.same({ 0x222222, presets.STYLES.magic.major }, { s.tileColours().background, s.keys("major", "magic") })
  end)

  it("keeps which weapon specials are used from an Essence of Finality", function()
    local store = fakeStore()
    savedgroups.load(store).setFromEssence("WEAPON_INSTABILITY", true)
    local s = savedgroups.load(store)
    assert.are.same({ true, false }, { s.fromEssence("WEAPON_INSTABILITY"), s.fromEssence("WEAPON_BALANCE_BY_FORCE") })
    s.setFromEssence("WEAPON_INSTABILITY", false)
    assert.is_false(savedgroups.load(store).fromEssence("WEAPON_INSTABILITY"))
  end)

  it("keeps how an ability's icon was changed, and drops it once nothing is left of it", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    s.setTileIcon("WEAPON_INSTABILITY", "icon", -5)
    s.setTileIcon("WEAPON_INSTABILITY", "zoom", 140)
    s.setTileIcon("MAGIC_IMPACT", "x", 10)
    s.setTileIcon("MAGIC_IMPACT", "x", 0)
    s = savedgroups.load(store)
    assert.are.same({ icon = -5, zoom = 140, x = 0, y = 0 }, s.tileIcon("WEAPON_INSTABILITY"))
    assert.is_nil(s.tileIcon("MAGIC_IMPACT"))
    s.setTileIcon("WEAPON_INSTABILITY", "icon", nil)
    assert.are.same({ zoom = 140, x = 0, y = 0 }, s.tileIcon("WEAPON_INSTABILITY"))
    s.resetTileIcon("WEAPON_INSTABILITY")
    assert.is_nil(savedgroups.load(store).tileIcon("WEAPON_INSTABILITY"))
  end)

  it("shows an icon's previewed colour unsaved, saves it once, and gives the bar's back", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    s.setTileIcon("MAGIC_IMPACT", "zoom", 140)
    for field, value in pairs({ background = 0x112233, border = tileborder.new(0x112233, 2, false) }) do
      local writes = store.writes
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, value, true))
      assert.are.equal(writes, store.writes)
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, value))
      assert.is_false(s.setTileIcon("MAGIC_IMPACT", field, value))
      assert.is_false(s.setTileIcon("MAGIC_IMPACT", field, "pink"))
      assert.are.equal(value, savedgroups.load(store).tileIcon("MAGIC_IMPACT")[field])
      assert.is_true(s.setTileIcon("MAGIC_IMPACT", field, nil))
      assert.is_nil(savedgroups.load(store).tileIcon("MAGIC_IMPACT")[field])
    end
  end)

  it("keeps a label's settings and a name of an icon's own across loads, until each goes back to its bar's", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    local own = { on = true, place = 7, outside = true, align = "left", x = 1, y = -2, size = 12, colour = 0xffffff }
    assert.is_true(s.setTileLabel("MAGIC_IMPACT", "keybind", own))
    assert.is_false(s.setTileLabel("MAGIC_IMPACT", "keybind", own))
    s.setTileIcon("MAGIC_IMPACT", "text", "Zap")
    s = savedgroups.load(store)
    assert.are.same(
      { { keybind = own }, "Zap" },
      { s.tileIcon("MAGIC_IMPACT").labels, s.tileIcon("MAGIC_IMPACT").text }
    )
    s.setTileLabel("MAGIC_IMPACT", "keybind", nil)
    s.setTileIcon("MAGIC_IMPACT", "text", nil)
    assert.is_nil(savedgroups.load(store).tileIcon("MAGIC_IMPACT"))
  end)

  it("saves a learned ability only when its name or icon changed", function()
    local store = fakeStore()
    local s = savedgroups.load(store)
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    local writes = store.writes
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)
    assert.are.equal(writes, store.writes)
  end)

  it(
    "starts the keybind at the bottom left, with the ability and item names along the top and the count at its right",
    function()
      local places = {}
      for _, def in ipairs(tileicon.LABELS) do
        places[def.id] = def.default.place
      end
      assert.are.same({ 2, 2, 7, 3 }, { places.name, places.itemName, places.keybind, places.count })
      assert.are.equal("top", savedgroups.bar().indicators)
    end
  )

  it("reads a learned ability's name saved with the game's markup without it", function()
    local s =
      savedgroups.load(fakeStore({ known = { MELEE_BASIC_ATTACK = { name = "Basic<nbsp>Attack", icon = 21235 } } }))
    assert.are.same({ name = "Basic Attack", icon = 21235 }, s.known().MELEE_BASIC_ATTACK)
  end)

  it("drops a basic attack's name saved for another ability", function()
    local basic = { name = "Basic Attack", icon = 21235 }
    local s = savedgroups.load(fakeStore({ known = { MELEE_DISMEMBER = basic, MELEE_BASIC_ATTACK = basic } }))
    assert.are.same({ MELEE_BASIC_ATTACK = basic }, s.known())
  end)

  it(
    "starts the ammo icon's name along the top, clear of its count, until the player changes it or puts it back",
    function()
      local store = fakeStore()
      local function name()
        local art = savedgroups.load(store).tileIcon(ids.AMMO_KEY)
        return art and art.labels and art.labels.itemName and art.labels.itemName.place
      end
      assert.are.equal(2, name())
      -- A profile whose bars were saved without it starts with it too.
      local s = savedgroups.load(store)
      s.setGroup("major", "size", 40)
      assert.are.equal(2, name())
      s.setTileLabel(ids.AMMO_KEY, "itemName", nil)
      assert.is_nil(name())
      s.resetTileIcon(ids.AMMO_KEY)
      assert.are.equal(2, name())
      s.setTileIcon(ids.AMMO_KEY, "zoom", 150)
      assert.are.same({ 2, 150 }, { name(), savedgroups.load(store).tileIcon(ids.AMMO_KEY).zoom })
    end
  )
end)
