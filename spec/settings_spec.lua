local fakeStore = require("spec/support/fake_store")
local modules = require("src/data/modules")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local resetmodules = require("src/settings/resetmodules")
local savedappearance = require("src/settings/savedappearance")
local savedlayout = require("src/settings/savedlayout")
local settings = require("src/settings/settings")
local templates = require("src/settings/templates")

-- A store whose saved cooldown groups are groups, { [name] = saved group }.
local function groupsStore(groups)
  return fakeStore({ cooldownGroups = { groups = groups or {} } })
end

describe("settings", function()
  it("centres the Major bar's row at its own width until the bar is placed", function()
    local s = settings.load(fakeStore())
    assert.are.same(savedlayout.DEFAULT_POSITIONS.major, s.positions().major)
    s.setCooldownBar("major", "perRow", 7)
    assert.are.same({ -128, savedlayout.DEFAULT_POSITIONS.major.y }, { s.positions().major.x, s.positions().major.y })
    s.setPosition("major", { x = -50, y = -400, anchorX = 0.5, anchorY = 1 })
    assert.are.equal(-50, s.positions().major.x)
  end)

  it("saves one size of the options window for every profile, within what it can be", function()
    local store = fakeStore({ upgraded = { version = 25 } })
    local s = settings.load(store, 1041, 1710)
    assert.are.same({ 3, 13 }, { s.windowSize() })
    s.setWindowSize(2, 20)
    s.newProfile()
    assert.are.same({ 2, 20 }, { s.windowSize() })
    assert.are.same({ 2, 20 }, { settings.load(store).windowSize() })
    s.setWindowSize(5, 10)
    assert.are.same({ 2, 20 }, { s.windowSize() })
  end)

  it("saves one scale for every profile, and one set while trying settings only as those are kept", function()
    local store = fakeStore({ upgraded = { version = 25 } })
    local s = settings.load(store, 1041, 1710)
    assert.are.same({ 100, 100 }, { s.hudScale(), s.windowScale() })
    s.setHudScale(150)
    s.setWindowScale(125)
    s.setHudScale(151)
    s.newProfile()
    assert.are.same({ 150, 125 }, { s.hudScale(), s.windowScale() })
    s.resetDefaults(templates.START)
    s.tryTemplate(templates.START)
    s.setHudScale(75)
    assert.are.same({ 75, 150 }, { s.hudScale(), settings.load(store).hudScale() })
    s.endTrial()
    assert.are.equal(150, s.hudScale())
    s.tryTemplate(templates.START)
    s.setHudScale(75)
    s.keepTrial("Bossing")
    assert.are.same({ 75, 75 }, { s.hudScale(), settings.load(store).hudScale() })
  end)

  it("keeps what is at an edge of the game window there as the window is resized, and what is moved after", function()
    local store = fakeStore()
    local s = settings.load(store, 1000, 1800)
    s.newProfile()
    s.setHudScale(200)
    local function put(name, x)
      s.setPosition(name, { x = x, y = -300, anchorX = 0.5, anchorY = 1 })
    end
    put("sidebar", -450)
    assert.is_true(s.setWindow(1200, 2400))
    assert.is_false(s.setWindow(1200, 2400))
    assert.is_false(s.setWindow(0, nil))
    assert.are.equal(-600, s.positions().sidebar.x)
    put("party", -600)
    local loaded = settings.load(store, 1200, 2400).positions()
    assert.are.same({ -600, -600 }, { loaded.sidebar.x, loaded.party.x })
  end)

  it("hangs the upkeep buffs under the middle bars while there is no player frame or cooldown bar", function()
    local s = settings.load(fakeStore())
    local default = savedlayout.DEFAULT_ANCHORS.upkeepBuffs
    s.resetDefaults(templates.named("Skilling"))
    local alone = s.anchors().upkeepBuffs
    assert.are.same({ "familiarPoints", "bottom", "center" }, { alone.target, alone.side, alone.align })
    for _, module in ipairs({ "unitFrames", "cooldownBars" }) do
      s.setAppearance(module, true)
      assert.are.same(default, s.anchors().upkeepBuffs)
      s.setAppearance(module, false)
    end
    -- Their module can be on for the ammo alone, with every cooldown bar off.
    for _, name in ipairs(s.cooldownBarNames()) do
      s.setCooldownBar(name, "on", false)
    end
    s.setAppearance("cooldownBars", true)
    assert.are.same(alone, s.anchors().upkeepBuffs)
    -- With the familiar's bars over the cast bar, as a profile from before they hung lowest has them, that one is last.
    s.setAnchor("familiarLife", { target = "stacks", side = "bottom", align = "center", gap = 2, offset = 0 })
    assert.are.equal("castbar", s.anchors().upkeepBuffs.target)
    s.resetPositions()
    assert.are.same(alone, s.anchors().upkeepBuffs)
    local placed = { target = "party", side = "top", align = "left", gap = 2, offset = 0 }
    s.setAnchor("upkeepBuffs", placed)
    assert.are.same(placed, s.anchors().upkeepBuffs)
    s.setAnchor("upkeepBuffs", nil)
    assert.is_nil(s.anchors().upkeepBuffs)
  end)

  it("hangs the player debuffs' icons under the upkeep buffs then too, clear of them, until placed", function()
    local s = settings.load(fakeStore())
    local default = savedlayout.DEFAULT_ANCHORS.playerDebuffs
    s.resetDefaults(templates.named("Skilling"))
    local alone = s.anchors().playerDebuffs
    assert.are.same({ "upkeepBuffs", "bottom", "center" }, { alone.target, alone.side, alone.align })
    s.setAppearance("unitFrames", true)
    assert.are.same(default, s.anchors().playerDebuffs)
    s.setAppearance("unitFrames", false)
    -- Timer bars match the width of the frame they hang from.
    s.setBuffTimer("playerDebuffs", "show", "bars")
    assert.are.same(default, s.anchors().playerDebuffs)
    s.setBuffTimer("playerDebuffs", "show", "icons")
    -- The upkeep buffs hung from them would close a loop, so they keep their default.
    local under = { target = "playerDebuffs", side = "bottom", align = "left", gap = 0, offset = 0 }
    s.setAnchor("upkeepBuffs", under)
    assert.are.same({ under, default }, { s.anchors().upkeepBuffs, s.anchors().playerDebuffs })
    s.resetPositions()
    local placed = { target = "party", side = "top", align = "left", gap = 2, offset = 0 }
    s.setAnchor("playerDebuffs", placed)
    assert.are.same(placed, s.anchors().playerDebuffs)
  end)

  it("never hangs the upkeep buffs in a loop as the player frame and cooldown bars go off or on", function()
    local default = savedlayout.DEFAULT_ANCHORS.upkeepBuffs
    local function under(target)
      return { target = target, side = "bottom", align = "left", gap = 0, offset = 0 }
    end
    local function show(s, on)
      s.setAppearance("playerFrame", on)
      s.setAppearance("cooldownBars", on)
    end
    -- The cast bar hangs from them, so they cannot hang from it.
    local s = settings.load(fakeStore())
    s.setAnchor("castbar", under("upkeepBuffs"))
    show(s, false)
    assert.are.same(default, s.anchors().upkeepBuffs)
    -- The target frame is hung from them while they are off the player frame, which hangs from the target frame.
    s = settings.load(fakeStore())
    s.setAnchor("player", under("target"))
    show(s, false)
    local alone = s.anchors().upkeepBuffs
    s.setAnchor("target", under("upkeepBuffs"))
    show(s, true)
    assert.are.same(alone, s.anchors().upkeepBuffs)
  end)

  it("round-trips positions, groups, markers and known abilities through the store", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.setPosition("player", { x = 10, y = -20, anchorX = 0.5, anchorY = 1 })
    s.addAbility("rotation", "magic", "MAGIC_DRAGON_BREATH")
    s.setMarker("threshold", 60)
    s.learn("MAGIC_DRAGON_BREATH", "Dragon Breath", 14730)

    local reloaded = settings.load(store)
    assert.are.same({ x = 10, y = -20, anchorX = 0.5, anchorY = 1 }, reloaded.positions().player)
    assert.are.same({ "MAGIC_DRAGON_BREATH" }, reloaded.barAbilities("rotation", "magic"))
    assert.are.same({}, reloaded.barAbilities("rotation", "ranged"))
    assert.are.equal(60, reloaded.markers().threshold)
    assert.are.same({ name = "Dragon Breath", icon = 14730 }, reloaded.known().MAGIC_DRAGON_BREATH)
  end)

  it("drops a stored special saved under the Essence of Finality's name, keeping the amulet's own entry", function()
    local essence = { name = "Essence of Finality", icon = 10231 }
    local s = settings.load(fakeStore({
      known = { WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70 = essence, CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET = essence },
    }))
    assert.are.same({ CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET = essence }, s.known())
  end)

  it("restores whole numbers that PersistentDB returns as floats as integers", function()
    local s = settings.load(fakeStore({
      layout = { player = { x = -427.0, y = -429.0, anchorX = 0.5, anchorY = 1.0 } },
      known = { A = { name = "Alpha", icon = 34171.0 } },
      markers = { threshold = 55.0, ultimate = 100.0 },
    }))
    assert.are.equal("integer", math.type(s.positions().player.x))
    assert.are.equal("integer", math.type(s.known().A.icon))
    assert.are.equal("integer", math.type(s.markers().threshold))
    assert.are.equal(0.5, s.positions().player.anchorX)
  end)

  it("ignores unknown keys and malformed values in saved data", function()
    local s = settings.load(fakeStore({
      layout = { player = { x = "far", y = 0 }, target = { x = 5, y = 6, anchorX = 0.5, anchorY = 1 }, bogus = {} },
      cooldownGroups = {
        groups = {
          rotation = { styles = { magic = { "A", 7 }, ranged = "nope" }, size = "big", grow = "sideways" },
          major = "broken",
          custom2 = 5,
          extra = { keys = { "Z" } },
        },
      },
      markers = { threshold = "high", ultimate = 90 },
      known = { A = { name = "Alpha", icon = 1 }, B = "broken" },
      editMode = 5,
    }))
    assert.are.same(savedlayout.DEFAULT_POSITIONS.player, s.positions().player)
    assert.are.equal(5, s.positions().target.x)
    assert.is_nil(s.positions().bogus)
    assert.are.same({ "A" }, s.barAbilities("rotation", "magic"))
    assert.are.same({}, s.barAbilities("rotation", "ranged"))
    assert.are.same({ 45, "centerdown" }, { s.cooldownBar("rotation").size, s.cooldownBar("rotation").grow })
    assert.are.same({ "major", "rotation", "utility" }, s.cooldownBarNames())
    assert.are.same({ threshold = 25, ultimate = 90 }, s.markers())
    assert.are.same({ A = { name = "Alpha", icon = 1 } }, s.known())
    assert.is_true(s.snap())
  end)

  it("starts a new profile from the one in use and reloads each into the same table on a switch", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.setMarker("threshold", 60)
    s.newProfile()
    assert.are.equal(60, s.markers().threshold)
    s.setMarker("threshold", 70)
    assert.are.equal(70, s.markers().threshold)
    s.useProfile(profiles.DEFAULT)
    assert.are.equal(60, s.markers().threshold)
    assert.are.equal(60, settings.load(store).markers().threshold)
  end)

  it("writes a profile other than Default only to its own keys and the shared ones", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.newProfile()
    store.data = {}
    s.resetDefaults(templates.named("Endgame"))
    s.learn("A", "Alpha", 1)
    s.addRecentColour(0x123456)
    for key in pairs(store.data) do
      assert.is_truthy(key:find("^p2/") or key == "known" or key == "recentColours", key)
    end
  end)

  it("puts in use the profile a character last used, and Default for a new character", function()
    local store = groupsStore()
    local s = settings.load(store)
    assert.is_false(s.setCharacter("Main"))
    s.newProfile()
    s.setMarker("threshold", 70)
    local reloaded = settings.load(store)
    assert.is_true(reloaded.setCharacter("Alt"))
    assert.are.equal(25, reloaded.markers().threshold)
    assert.is_true(reloaded.setCharacter("Main"))
    assert.are.equal(70, reloaded.markers().threshold)
  end)

  it("gives each profile its own bars, and deletes them with it", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.newProfile()
    local id = s.profiles().active()
    local name = s.addCooldownBar()
    s.setCooldownBar(name, "title", "Mine")
    assert.are.equal("Mine", store.data["p" .. id .. "/bar/" .. name].title)
    s.useProfile(profiles.DEFAULT)
    assert.is_nil(s.cooldownBar(name))
    s.deleteProfile(id)
    for key in pairs(store.data) do
      assert.is_nil(key:find("^p" .. id .. "/"), key)
    end
  end)

  it("puts a Blank profile in the place of the only one when that is deleted, for every character on it", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.setCharacter("Alt")
    s.setCharacter("Main")
    for _ = 1, 2 do
      local id = s.profiles().active()
      s.setMarker("threshold", 60)
      assert.is_true(s.deleteProfile(id))
      assert.is_false(s.deleteProfile(id))
      local list = s.profiles().list()
      assert.are.same({ 1, "Blank", 25 }, { #list, list[1].name, s.markers().threshold })
      assert.is_false(modules.shows(s, "playerFrame"))
      assert.is_false(s.setCharacter("Alt"))
      assert.is_false(s.profiles().isNew())
    end
  end)

  it("imports bars exported now, and those an earlier version exported", function()
    local s = settings.load(groupsStore())
    local name = s.addCooldownBar()
    s.setCooldownBar(name, "title", "Shared")
    s.addAbility(name, nil, "MAGIC_SURGE")
    s.importProfile(s.profiles().export(profiles.DEFAULT))
    assert.are.same({ "Shared", { "MAGIC_SURGE" } }, { s.cooldownBar(name).title, s.barAbilities(name, nil) })
    local old = { cooldownGroups = { groups = { custom2 = { title = "Old", keys = { "MAGIC_SURGE" } } } } }
    s.importProfile(profilestring.write("Old", old))
    assert.are.same({ "Old", { "MAGIC_SURGE" } }, { s.cooldownBar("custom2").title, s.barAbilities("custom2", nil) })
  end)

  it("resets the profile in use to each template, keeping learned abilities, recent colours and buffs seen", function()
    local store = groupsStore()
    local s = settings.load(store)
    s.newProfile()
    s.learn("A", "Alpha", 1)
    s.addRecentColour(0x123456)
    s.seeBuff(id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE)
    s.addCooldownBar()
    s.setAppearance("playerHeight", 60)
    s.setNpcHidden("Goblin", true)
    for _, template in ipairs(templates.LIST) do
      s.resetDefaults(template)
      local made = fakeStore()
      templates.write(made, template)
      local expected = settings.load(made)
      assert.are.same(expected.appearance(), s.appearance(), template.name)
      assert.are.same(expected.keptFamilies(), s.keptFamilies(), template.name)
      assert.are.same(expected.cooldownBarNames(), s.cooldownBarNames(), template.name)
      assert.is_false(s.npcHidden("Goblin"))
      assert.are.same({ 2, "Alpha" }, { s.profiles().active(), s.known().A.name })
      assert.are.same({ 0x123456 }, s.recentColours())
      assert.is_not_nil(s.seenFamilies().antifire)
    end
  end)

  it("puts each appearance field, label and profile key under one reset module", function()
    local owned = {}
    local function own(kind, name)
      name = kind .. " " .. name
      assert.is_nil(owned[name], name)
      owned[name] = true
    end
    for _, module in ipairs(resetmodules.LIST) do
      for field in pairs(savedappearance.FIELDS[module.id] or {}) do
        own("look", field)
      end
      for _, def in ipairs(savedappearance.LABELS[module.id] or {}) do
        own("label", def.id)
      end
      for _, key in ipairs(module.keys or {}) do
        own("key", key)
      end
    end
    local all, defaults = {}, savedappearance.defaults()
    for field in pairs(defaults) do
      all["look " .. field] = field ~= "labels" or nil
    end
    for id in pairs(defaults.labels) do
      all["label " .. id] = true
    end
    for _, key in ipairs(profiles.KEYS) do
      -- The appearance goes back field by field, and how far the profile was upgraded stays.
      all["key " .. key] = key ~= "appearance" and key ~= "upgraded" or nil
    end
    assert.are.same(all, owned)
  end)

  it("resets only the modules chosen, and the rest stay as they were", function()
    -- A change to each module, and what reads it.
    local CHANGES = {
      style = {
        { "setAppearance", "textStep", 2 },
        function(s)
          return s.appearance().textStep
        end,
      },
      frames = {
        { "setElementLabel", "playerName", "on", false },
        function(s)
          return s.appearance().labels.playerName.on
        end,
      },
      party = {
        { "setPartyTier", "duo", "w", 200 },
        function(s)
          return s.partyTiers().duo.w
        end,
      },
      cooldowns = {
        { "addCooldownBar" },
        function(s)
          return #s.cooldownBarNames()
        end,
      },
      bars = {
        { "setResourceBar", "castbar", "on", false },
        function(s)
          return s.resourceBars().castbar.on
        end,
      },
      buffs = {
        { "setTracked", "target", 123, true },
        function(s)
          return s.tracked("target")["123"] == true
        end,
      },
      nameplates = {
        { "setNpcHidden", "Goblin", true },
        function(s)
          return s.npcHidden("Goblin")
        end,
      },
      meter = {
        { "setElementLabel", "meterTime", "on", false },
        function(s)
          return s.appearance().labels.meterTime.on
        end,
      },
      windows = {
        { "addWindow", "CHAT_WINDOW" },
        function(s)
          return s.windowStyles().CHAT_WINDOW ~= nil
        end,
      },
      actionbars = {
        { "setAppearance", "fadeBar3", true },
        function(s)
          return s.appearance().fadeBar3
        end,
      },
      books = {
        { "setAbilitiesHidden", { { hash = 7 } }, true },
        function(s)
          return s.hiddenAbilities()[7] == true
        end,
      },
      positions = {
        { "setPosition", "player", { x = 10, y = 20, anchorX = 0, anchorY = 0 } },
        function(s)
          return s.positions().player.x
        end,
      },
    }
    local function read(s)
      local out = {}
      for id, change in pairs(CHANGES) do
        out[id] = change[2](s)
      end
      return out
    end
    local s = settings.load(groupsStore())
    s.resetDefaults(templates.named("Endgame"))
    local before = read(s)
    for _, module in ipairs(resetmodules.LIST) do
      for _, change in pairs(CHANGES) do
        s[change[1][1]](table.unpack(change[1], 2))
      end
      local expected = read(s)
      assert.are_not.equal(before[module.id], expected[module.id], module.id)
      expected[module.id] = before[module.id]
      s.resetDefaults(templates.named("Endgame"), { [module.id] = true })
      assert.are.same(expected, read(s), module.id)
      s.resetDefaults(templates.named("Endgame"))
      assert.are.same(before, read(s), module.id)
    end
  end)

  it(
    "leaves nothing hung from a bar a reset takes away, and puts a bar it returns where the presets have it",
    function()
      local store = fakeStore()
      templates.install(store)
      local s = settings.load(store)
      local start = settings.load(store).anchors()
      local added = s.addCooldownBar()
      s.setStacksPerStyle(true)
      s.useStackStyle("melee")
      s.setAnchor("stacks", { target = added, side = "bottom", align = "center", gap = 2, offset = 0 })
      s.useStackStyle("magic")
      s.setAnchor("stacks", { target = "resource", side = "bottom", align = "center", gap = 2, offset = 0 })
      s.deleteCooldownBar("custom1")
      s.resetDefaults(templates.named("Endgame"), { cooldowns = true })
      assert.is_nil(s.cooldownBar(added))
      assert.are.same(start.custom1, s.anchors().custom1)
      s.useStackStyle("melee")
      assert.are.equal("resource", s.anchors().stacks.target)
    end
  )

  it("tries a template without saving it, and puts every setting back when it ends", function()
    local store = fakeStore()
    templates.install(store)
    local s = settings.load(store)
    s.setAppearance("playerWidth", 180)
    local function read()
      return { s.appearance(), s.resourceBars(), s.positions(), s.anchors(), s.keptFamilies(), s.cooldownBar("major") }
    end
    local before, writes = read(), store.writes
    s.tryTemplate(templates.named("Endgame"))
    s.setAppearance("playerWidth", 300)
    s.setCooldownBar("major", "size", 50)
    assert.are.same({ 300, true, writes }, { s.appearance().playerWidth, s.appearance().meter, store.writes })
    assert.are.same({ true, false }, { s.endTrial(), s.endTrial() })
    assert.are.same(before, read())
  end)

  it("changes nothing of a saved profile that is only being tried", function()
    local store = fakeStore()
    local s = settings.load(store)
    s.newProfile(templates.named("Skilling"))
    local id = s.profiles().active()
    s.useProfile(profiles.DEFAULT)
    local writes = store.writes
    s.tryProfile(id)
    s.setAppearance("fadeBars", not s.appearance().fadeBars)
    s.setCooldownBar("major", "size", 50)
    assert.are.equal(writes, store.writes)
    s.useProfile(id)
    assert.are.same({ true, false }, { s.cooldownBar("major").size ~= 50, s.appearance().unitFrames })
  end)

  it("saves what was tried over a new install's profile, and as another once a character has one", function()
    local store = fakeStore()
    templates.install(store)
    local s = settings.load(store)
    -- Saves width as a profile named name, and gives the names of every profile and the widths of those named.
    local function keep(name, width)
      s.tryTemplate(templates.named("Leveling"))
      s.setAppearance("playerWidth", width)
      s.keepTrial(name)
      local names, widths = {}, {}
      for i, entry in ipairs(s.profiles().list()) do
        names[i], widths[i] = entry.name, s.profiles().store(entry.id).get("appearance").playerWidth
      end
      return { names, widths, s.appearance().playerWidth }
    end
    s.setCharacter("Main")
    assert.are.same({ { "First" }, { 300 }, 300 }, keep("First", 300))
    assert.are.same({ { "First", "Second" }, { 300, 180 }, 180 }, keep("Second", 180))
    assert.is_false(s.profiles().isNew())
    -- A new character starts on the first profile, and stays new.
    assert.is_true(s.setCharacter("Alt"))
    assert.are.same({ 300, true }, { s.appearance().playerWidth, s.profiles().isNew() })
  end)

  it("places the damage meter by its own width as only the positions are reset", function()
    local s = settings.load(fakeStore(), 1041, 2100)
    s.setAppearance("meterWidth", 480)
    s.resetDefaults(templates.named("Endgame"), { positions = true })
    assert.are.equal(570, s.positions().meter.x)
    s.setAppearance("meterWidth", 272)
    s.resetDefaults(templates.named("Endgame"), { positions = true })
    assert.are.equal(729, s.positions().meter.x)
  end)

  it("gives every part a change count unlike any before after a reset or a switch, so holders redraw", function()
    local s = settings.load(fakeStore())
    local names = { "appearanceVersion", "buffsVersion", "resourceBarsVersion", "cooldownBarsVersion", "partyVersion" }
    local seen = {}
    for _, name in ipairs(names) do
      seen[name] = { [s[name]()] = true }
    end
    s.resetDefaults(templates.named("Endgame"))
    s.newProfile()
    for _, name in ipairs(names) do
      assert.is_nil(seen[name][s[name]()], name)
    end
  end)

  it("exports a profile reset to Leveling with a bar added within a text field's length", function()
    local s = settings.load(fakeStore({}))
    s.resetDefaults(templates.named("Leveling"))
    s.addCooldownBar()
    s.setCooldownBarLabel("major", "keybind", "on", false)
    local text = s.profiles().export(profiles.DEFAULT)
    assert.is_not_nil(text)
    s.importProfile(text, "Copy")
    local imported = s.cooldownBar("major").labels
    assert.is_false(imported.keybind.on)
    assert.are.same({
      on = true,
      place = 5,
      outside = false,
      align = "center",
      full = false,
      x = 0,
      y = 0,
      size = "hud",
      colour = "hud",
    }, imported.seconds)
  end)

  it("lets go of a bar's anchors as it is deleted, and of ones to bars that are not there", function()
    local s = settings.load(fakeStore({
      bars = { names = { "custom9" } },
      anchors = {
        utility = { target = "custom9", side = "bottom", align = "center", gap = 3, offset = 0 },
        castbar = { target = "custom7", side = "bottom", align = "center", gap = 3, offset = 0 },
      },
    }))
    assert.is_nil(s.anchors().castbar)
    assert.are.equal("custom9", s.anchors().utility.target)
    s.deleteCooldownBar("custom9")
    assert.is_nil(s.anchors().utility)
  end)

  it("starts a new bar and buff group unanchored in the middle of the game window, across a reload", function()
    local store = fakeStore()
    local s = settings.load(store, 1000, 1600)
    local bar, group = s.addCooldownBar(), s.addBuffRow()
    assert.are.same({ "custom3", "buffs1" }, { bar, group })
    local reloaded = settings.load(store, 1000, 1600)
    for _, name in ipairs({ bar, group }) do
      local at = reloaded.positions()[name]
      assert.is_nil(reloaded.anchors()[name], name)
      assert.is_true(at.x > -200 and at.x < 0 and at.y > -560 and at.y < -440, name)
    end
  end)

  it("keeps a bar added under a deleted one's name where it first showed, across a reload", function()
    local store = fakeStore({ bars = { names = { "custom1" } } })
    local s = settings.load(store)
    s.deleteCooldownBar("custom1")
    local name = s.addCooldownBar()
    assert.are.equal("custom1", name)
    local at = s.positions()[name]
    s.setAnchor("utility", { target = name, side = "bottom", align = "center", gap = 3, offset = 0 })
    local reloaded = settings.load(store)
    assert.is_nil(reloaded.anchors()[name])
    assert.are.same(at, reloaded.positions()[name])
    assert.are.equal(name, reloaded.anchors().utility.target)
  end)
end)
