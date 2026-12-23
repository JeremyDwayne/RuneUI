local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local cooldowns = require("src/track/cooldowns")
local draw = require("src/ui/draw")
local options = require("src/options/options")
local ribbon = require("src/options/ribbon")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local view = require("src/elements/view")
local unlocks = require("src/track/unlocks")

-- The options window over a player frame and a major group, with groups filled from src/data/presets, after
-- Sunshine, Soul Sap and then Wild Magic fired, so magic is the current style unless mainhand gives the worn
-- weapon's style. Opened from the ribbon, then on the Cooldown manager's Major group unless page names another
-- page tab to stay on. Returns the settings.
local function openWindow(mainhand, page)
  local root = fake.component()
  local tracker = cooldowns.tracker()
  if mainhand ~= nil then
    tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, mainhand)
  end
  tracker.onVar("COMBATV2_COOLDOWN_MAGIC_SUNSHINE_START", 0, 1000)
  tracker.onVar("COMBATV2_COOLDOWN_MAGIC_SUNSHINE_END", 0, 1100)
  tracker.onVar("COMBATV2_COOLDOWN_NECROMANCY_SOUL_SAP_START", 0, 1000)
  tracker.onVar("COMBATV2_COOLDOWN_NECROMANCY_SOUL_SAP_END", 0, 1005)
  tracker.onVar("COMBATV2_COOLDOWN_MAGIC_WILD_MAGIC_START", 0, 1001)
  tracker.onVar("COMBATV2_COOLDOWN_MAGIC_WILD_MAGIC_END", 0, 1010)
  local elements = {
    player = view.playerFrame(root),
    major = view.cooldownGroup(root, view.tooltip(root)),
  }
  for name, bar in pairs(view.resourceBars(root)) do
    elements[name] = bar
  end
  local saved = settings.load(fakeStore())
  options.create(root, {
    saved = saved,
    tracker = tracker,
    elements = elements,
    view = view,
    unlocks = unlocks.create({}),
    book = samples.book(),
    cooldown = function()
      return 60
    end,
    describe = function() end,
    room = function()
      return true
    end,
    windows = function()
      return { open = { { name = "CHAT_WINDOW", label = "Chat" } }, closed = {} }
    end,
    targetDocked = function() end,
    refresh = function() end,
    configured = function() end,
    profileChanged = function() end,
  })
  fake.fire("ContentLayerReady", { component = fake.component() })
  fake.press("Options")
  fake.press(page or "Cooldown manager")
  return saved
end

-- Options over a player frame on a new root, with the ribbon built and the window not yet opened. Returns the
-- root, the window, the number of HUD components on the root, the settings and the tracker of the worn weapon.
local function optionsOnRoot()
  local root = fake.component()
  local elements = view.resourceBars(root)
  elements.player = view.playerFrame(root)
  local hud = fake.live(root)
  local saved, tracker = settings.load(fakeStore()), cooldowns.tracker()
  local window = options.create(root, {
    saved = saved,
    tracker = tracker,
    elements = elements,
    view = view,
    unlocks = unlocks.create({}),
    book = samples.book(),
    windows = function()
      return { open = { { name = "CHAT_WINDOW", label = "Chat" } }, closed = {} }
    end,
    targetDocked = function() end,
    refresh = function() end,
    configured = function() end,
  })
  fake.fire("ContentLayerReady", { component = fake.component() })
  return root, window, hud, saved, tracker
end

-- Opens the ability picker from the "+" tile, the one "+" that is not a stepper's.
local function openPicker()
  fake.press("+")
end

-- A rendered frame, which moves a held drag with the cursor.
local function frame()
  fake.fire("Draw", {})
end

-- Whether c is an ability tile's hit area: the one other component a release ends a press on is the window's
-- title grab, which sits straight on the root.
-- A Cooldown manager tile's hit area, not a list entry's drag grip.
local function isTile(c)
  return fake.hasHook(c, "ONRELEASE") and c.parent.parent ~= nil and c.width ~= 20
end

local function editorTile()
  return fake.find(isTile)
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- Turns the wheel down over the shown Buffs tab, which scrolls it to its end, where Display shows.
local function scrollBuffs()
  fake.hook(
    fake.find(function(c, d)
      return fake.hasHook(c, "ONSCROLLWHEEL") and d.width ~= nil and d.width > 600
    end),
    "ONSCROLLWHEEL",
    8
  )
end

describe("options", function()
  before_each(fake.reset)

  it("reports the window and edit mode open as configuring, telling main.lua as each opens or closes", function()
    local root = fake.component()
    local seen = {}
    local window
    window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function()
        seen[#seen + 1] = window.configuring()
      end,
    })
    assert.is_false(window.configuring())
    fake.fire("ContentLayerReady", { component = fake.component() })
    fake.press("Options")
    fake.press("Edit mode")
    assert.is_true(window.configuring())
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.configuring())
    assert.are.same({ true, false, true, false }, seen)
  end)

  it("gives no right click menu entry while the window is closed", function()
    local root = fake.component()
    local window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
    })
    local added = 0
    window.menuEntries(nil, function()
      added = added + 1
    end)
    assert.are.equal(0, added)
  end)

  it("enters edit mode without the window, as the minimap button's menu does, and Done only leaves it", function()
    local root = fake.component()
    local window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function() end,
    })
    local function windowShown()
      return fake.find(function(_, d)
        return d.content == "Reset defaults" or d.label == "Reset defaults"
      end) ~= nil
    end
    assert.is_false(window.editing())
    fake.fire("ContentLayerReady", { component = fake.component() })
    fake.press("Options")
    assert.is_true(windowShown())
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    window.edit()
    assert.are.same({ true, false }, { window.editing(), windowShown() })
    -- A second pick while editing changes nothing.
    window.edit()
    fake.press("Done")
    assert.are.same({ false, false, false }, { window.editing(), window.configuring(), windowShown() })
    -- From the open window it closes the window first.
    fake.press("Options")
    window.edit()
    assert.are.same({ true, false }, { window.editing(), windowShown() })
  end)

  it("leaves Esc to a popup above the window, then closes the window on the next", function()
    local root = fake.component()
    local popup = true
    local window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function() end,
      escape = function()
        local open = popup
        popup = false
        return open
      end,
    })
    fake.fire("ContentLayerReady", { component = fake.component() })
    fake.press("Options")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_true(window.configuring())
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.configuring())
  end)

  it("closes the Windows page's popup on Esc, then the window on the next", function()
    local _, window = optionsOnRoot()
    window.open("windows")
    fake.press("Add window")
    assert.is_true(shows("Open now"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ false, true }, { shows("Open now"), window.configuring() })
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.configuring())
  end)

  it("says over the Windows page's list that no window matches a search", function()
    local _, window = optionsOnRoot()
    window.open("windows")
    fake.press("Add window")
    local field = fake.find(function(_, d)
      return d.emptyText == "Search windows"
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "zzz")
    local list = fake.find(function(c)
      return fake.hasHook(c, "ONSCROLLWHEEL") and fake.parentOf(fake.parentOf(c)) == fake.parentOf(field)
    end)
    local order = {}
    for i, c in ipairs(fake.created) do
      order[c] = i
    end
    assert.is_true(order[samples.label("No window matches")] > order[list])
  end)

  it("closes a page's colour popup on Esc, then the window on the next", function()
    local _, window = optionsOnRoot()
    window.open("frames")
    fake.hook(
      fake.find(function(c, d)
        return d.width == 150 and d.height == 28 and fake.hasHook(c, "ONCLICK")
      end),
      "ONCLICK"
    )
    assert.is_true(shows("Recent"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ false, true }, { shows("Recent"), window.configuring() })
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.configuring())
  end)

  it("switches profile from the ribbon, the window's dropdown and Manage profiles, staying on the page", function()
    local root = fake.component()
    local saved = settings.load(fakeStore())
    saved.newProfile()
    local changed = 0
    local window = options.create(root, {
      saved = saved,
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function() end,
      profileChanged = function()
        changed = changed + 1
      end,
    })
    fake.fire("ContentLayerReady", { component = fake.component() })
    fake.press("Default")
    assert.are.same({ 1, 1 }, { saved.profiles().active(), changed })
    window.open("party")
    -- The ribbon's dropdown lists Profile 2 first, then the window's, whose pick is put in use the next frame.
    fake.press("Profile 2", 2)
    assert.are.equal(1, saved.profiles().active())
    fake.fire("Draw")
    assert.are.same({ 2, 2 }, { saved.profiles().active(), changed })
    assert.is_true(window.configuring())
    assert.is_truthy(fake.find(function(_, d)
      return d.content == "Cells"
    end))
    -- Manage profiles stays open through a pick on its own list.
    fake.press("Manage profiles")
    fake.press("Default", 3)
    fake.fire("Draw")
    assert.are.equal(1, saved.profiles().active())
    assert.is_truthy(fake.find(function(_, d)
      return d.label == "Rename"
    end))
  end)

  it("lists the profiles in their new order in the ribbon and the window once one is dragged", function()
    local _, window, _, saved = optionsOnRoot()
    saved.newProfile()
    window.open("profiles")
    local grip = fake.find(function(c)
      return fake.hasHook(c, "ONRELEASE") and c.width == 20 and c.x == 4
    end)
    fake.hook(grip, "ONCLICK", 10, 10)
    fake.mouse.y = 100
    fake.fire("Draw")
    fake.hook(grip, "ONRELEASE")
    local listed = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and c.dropdownMaxVisibleEntries ~= nil then
        listed[#listed + 1] = c.entries[1].label .. ", " .. c.entries[2].label
      end
    end
    assert.are.same({ "Profile 2, Default", "Profile 2, Default" }, listed)
    assert.are.equal("Profile 2", saved.profiles().name(saved.profiles().active()))
  end)

  it(
    "switches out of combat fading, action bar fading and the minimap button from the ribbon, saving and redrawing",
    function()
      local root = fake.component()
      local saved = settings.load(fakeStore())
      local refreshed = 0
      options.create(root, {
        saved = saved,
        tracker = cooldowns.tracker(),
        elements = { player = view.playerFrame(root) },
        view = view,
        unlocks = unlocks.create({}),
        refresh = function()
          refreshed = refreshed + 1
        end,
        configured = function() end,
      })
      local layer = fake.component()
      fake.fire("ContentLayerReady", { component = layer })
      -- The check box on a switch's row, and whether it is ticked.
      local function ticked(label)
        local row = fake.find(function(_, d)
          return d.parent == layer and d.content == label
        end)
        return fake.find(function(_, d)
          return d.parent == layer and d.check and d.y == row.y
        end).value == true
      end
      assert.are.same({ false, true }, { ticked("Out of combat"), ticked("Action bar fading") })
      fake.press("Out of combat")
      assert.are.same({ "fade", true, 1 }, { saved.appearance().outOfCombat, ticked("Out of combat"), refreshed })
      fake.press("Action bar fading")
      assert.are.same({ false, false }, { saved.appearance().fadeBars, ticked("Action bar fading") })
      assert.is_true(ticked("Minimap button"))
      fake.press("Minimap button")
      assert.are.same({ false, false }, { saved.appearance().minimapButton, ticked("Minimap button") })
      -- A ribbon built again shows the saved switches.
      layer = fake.component()
      fake.fire("ContentLayerReady", { component = layer })
      assert.are.same({ true, false }, { ticked("Out of combat"), ticked("Action bar fading") })
      fake.press("Out of combat", 2)
      assert.are.equal("show", saved.appearance().outOfCombat)
      assert.is_not_nil(fake.find(function(_, d)
        return d.parent == layer and d.label == "Options" and d.y == 10
      end))
    end
  )

  it("flips a ribbon switch from the minimap button's menu, whose entry reads what a pick will do", function()
    local root = fake.component()
    local saved = settings.load(fakeStore())
    local refreshed = 0
    local window = options.create(root, {
      saved = saved,
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function()
        refreshed = refreshed + 1
      end,
      configured = function() end,
    })
    local function texts()
      local list = {}
      for i, switch in ipairs(ribbon.SWITCHES) do
        list[i] = ribbon.menuText(switch, saved.appearance())
      end
      return list
    end
    assert.are.same({ "Turn on out of combat fading", "Turn off action bar fading", "Hide minimap button" }, texts())
    for _, switch in ipairs(ribbon.SWITCHES) do
      window.flip(switch)
    end
    local a = saved.appearance()
    assert.are.same({ "fade", false, false, 3 }, { a.outOfCombat, a.fadeBars, a.minimapButton, refreshed })
    assert.are.same({ "Turn off out of combat fading", "Turn on action bar fading", "Show minimap button" }, texts())
    -- A ribbon panel the client has built shows a flip made from the menu.
    local layer = fake.component()
    fake.fire("ContentLayerReady", { component = layer })
    window.flip(ribbon.SWITCHES[2])
    local row = fake.find(function(_, d)
      return d.parent == layer and d.content == "Action bar fading"
    end)
    assert.is_true(fake.find(function(_, d)
      return d.parent == layer and d.check and d.y == row.y
    end).value)
  end)

  it("builds nothing on the root until the first press of Options, with the HUD placed before it", function()
    local root = fake.component()
    local saved = settings.load(fakeStore())
    local elements = { player = view.playerFrame(root) }
    local hud = fake.live(root)
    options.create(root, {
      saved = saved,
      tracker = cooldowns.tracker(),
      elements = elements,
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function() end,
    })
    assert.are.equal(hud, fake.live(root))
    assert.is_false(shows("RuneUI"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    fake.fire("Draw", {})
    fake.fire("ContentLayerReady", { component = fake.component() })
    fake.press("Options")
    assert.is_true(shows("RuneUI"))
  end)

  it("lists the pages down the side in their three groups and opens on Style", function()
    openWindow(nil, "Style")
    for _, label in ipairs({
      "Whole HUD",
      "Style",
      "Parts of the HUD",
      "Player and target",
      "Party",
      "Cooldown manager",
      "Resource bars",
      "Buffs",
      "Nameplates",
      "Damage meter",
      "Game interfaces",
      "Windows",
      "Action bars",
    }) do
      assert.is_true(shows(label))
    end
    assert.is_true(shows("Font"))
    assert.is_false(shows("New bar"))
  end)

  it("marks what is chosen with dark gold in a thin gold edge, under text that stands out on it", function()
    openWindow(nil, "Style")
    local pages = {
      { "Style" },
      { "Party", "3 to 5 players", "Settings" },
      { "Buffs", "Buffs on you", "0 buffs", "Icons" },
      { "Cooldown manager", "Major", "Abilities", "Per style" },
    }
    for _, chosen in ipairs(pages) do
      fake.press(chosen[1])
      for _, content in ipairs(chosen) do
        local c = samples.label(content)
        assert.is_true(samples.chosen(c), content)
        assert.is_true(samples.contrast(c.rgb, draw.WINDOW.pick) >= 4.5, content)
      end
      assert.is_false(samples.chosen(samples.label("Windows")))
    end
    openPicker()
    -- The search's source, whose name heads its rows too, and the button on each row, which is not a choice.
    assert.is_truthy(fake.find(function(c, d)
      return d.content == "Magic" and samples.chosen(c)
    end))
    assert.are.equal(draw.WINDOW.button, samples.behind(samples.label("Add"))[1].rgb)
  end)

  it("opens on the page asked for", function()
    local _, window = optionsOnRoot()
    window.open("party")
    assert.is_true(shows("Party frames"))
    assert.is_false(shows("Frame border"))
  end)

  it("draws every page, popup and spare tile again when the window opens a second time", function()
    openWindow()
    openPicker()
    fake.press("Done")
    fake.press("Options")
    for _, page in ipairs({ "Style", "Cooldown manager", "Buffs", "Resource bars", "Party" }) do
      fake.press(page)
    end
    fake.press("Cooldown manager")
    openPicker()
    fake.press("Buffs")
    assert.is_nil(fake.find(function(_, d)
      return d.undrawn
    end))
    assert.is_true(shows("Buffs on you"))
  end)

  it("shows the debuffs on you as bars from the Buffs page's Display", function()
    local saved = openWindow(nil, "Buffs")
    fake.press("Debuffs on you")
    scrollBuffs()
    fake.press("Bars")
    assert.are.equal("bars", saved.auraTimers("playerDebuffs").show)
  end)

  it("shows the saved icon style on the Buffs page's first visit", function()
    local saved = openWindow(nil, "Style")
    saved.setAppearance("auraBars", true)
    fake.press("Buffs")
    scrollBuffs()
    local styles = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Plain"
    end)
    assert.are.equal("With bars", fake.chosen(styles) or "none")
  end)

  it("saves a page change when the closed ribbon's checkboxes no longer take writes", function()
    local saved = openWindow(nil, "Buffs")
    -- The ribbon's check boxes sit straight on its layer, which has no parent.
    fake.find(function(_, d)
      d.dead = d.check and d.parent.parent == nil
      return false
    end)
    fake.press("Debuffs on you")
    scrollBuffs()
    fake.press("Bars")
    assert.are.equal("bars", saved.auraTimers("playerDebuffs").show)
  end)

  it("closes the reset confirm on Esc, then the window on a second Esc", function()
    local saved = openWindow()
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    fake.press("Reset positions")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("Cancel"))
    assert.is_true(shows("New bar"))
    assert.are.equal(10, saved.positions().player.x)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("New bar"))
  end)

  it("closes the reset confirm opened from edit mode as Done brings the window back", function()
    local root = fake.component()
    local window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
      unlocks = unlocks.create({}),
      refresh = function() end,
      configured = function() end,
    })
    window.open()
    fake.press("Edit mode")
    fake.press("Reset positions")
    assert.is_true(shows("Reset positions?"))
    fake.press("Done")
    assert.are.same({ false, true }, { shows("Reset positions?"), window.configuring() })
  end)

  it("resets positions only once the confirm is accepted", function()
    local saved = openWindow()
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    fake.press("Reset positions")
    fake.press("Cancel")
    assert.are.equal(10, saved.positions().player.x)
    fake.press("Reset positions")
    fake.press("Reset positions", 2)
    assert.are_not.equal(10, saved.positions().player.x)
  end)

  it("puts every setting back to the template Reset defaults picks, leaving the window open", function()
    local saved = openWindow()
    saved.setAppearance("playerWidth", 300)
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    saved.setGroup("major", "size", 50)
    saved.setTracked("target", 123, true)
    saved.setPartyTier("duo", "w", 200)
    saved.setWindowOpacity("CHAT_WINDOW", 50)
    fake.press("Reset defaults")
    assert.is_true(shows("Reset Default?"))
    fake.press("Cancel")
    assert.are.equal(300, saved.appearance().playerWidth)
    fake.press("Reset defaults")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ false, 300, true }, { shows("Reset Default?"), saved.appearance().playerWidth, shows("RuneUI") })
    fake.press("Reset defaults")
    fake.press("Skilling")
    assert.are.same({ 220, 35, nil, 120, nil, false, true }, {
      saved.appearance().playerWidth,
      saved.group("major").size,
      saved.tracked("target")["123"],
      saved.partyTiers().duo.w,
      saved.windowOpacities().CHAT_WINDOW,
      saved.appearance().targetFrame,
      saved.missingBuffs().families[1] == "familiar",
    })
    assert.are_not.equal(10, saved.positions().player.x)
    assert.are.same({ true, false }, { shows("RuneUI"), shows("Reset Default?") })
  end)

  it("resets the modules ticked in Reset defaults, and nothing while none is", function()
    local saved = openWindow()
    saved.setAppearance("playerWidth", 300)
    saved.setAppearance("textStep", 2)
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    fake.press("Reset defaults")
    fake.press("Deselect all")
    fake.press("Endgame")
    assert.are.same({ true, 300 }, { shows("Reset Default?"), saved.appearance().playerWidth })
    fake.press("Select all")
    fake.tick(fake.tickBeside("Text, shading, borders, fading, highlights"))
    fake.tick(fake.tickBeside("Places, anchors, the minimap button"))
    fake.press("Endgame")
    assert.are.same({ false, 220, 2, 10 }, {
      shows("Reset Default?"),
      saved.appearance().playerWidth,
      saved.appearance().textStep,
      saved.positions().player.x,
    })
  end)

  it("makes no writes on a steady tick with the window closed", function()
    openWindow()
    fake.press("Done")
    fake.writes = 0
    fake.fire("Draw", {})
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("makes no writes on a steady tick with a settings page or the profiles open", function()
    for _, page in ipairs({
      "Manage profiles",
      "Style",
      "Player and target",
      "Resource bars",
      "Windows",
      "Action bars",
    }) do
      fake.reset()
      openWindow(nil, page)
      fake.writes = 0
      fake.fire("Draw", {})
      frame()
      assert.are.equal(0, fake.writes)
    end
  end)

  it("redraws the page shown as the worn weapon changes style, once", function()
    local _, window, _, saved, tracker = optionsOnRoot()
    for _, field in ipairs({ "playerColour", "windowFrameColour" }) do
      saved.setAppearance(field, "style")
    end
    saved.setPartyTier("party", "colour", "style")
    saved.setBar("resource", "colour", "style")
    for _, page in ipairs({ "appearance", "frames", "party", "bars", "windows" }) do
      tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 3)
      window.open(page)
      window.redrawPage()
      fake.writes = 0
      window.redrawPage()
      assert.are.same({ page, 0 }, { page, fake.writes })
      tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 1)
      window.redrawPage()
      assert.is_true(fake.writes > 0, page)
      fake.writes = 0
      window.redrawPage()
      assert.are.same({ page, 0 }, { page, fake.writes })
    end
  end)

  it("cancels a tile drag on Esc, restoring the tile and leaving the frame idle", function()
    openWindow()
    local tile = editorTile()
    fake.mouse.x = 500
    fake.mouse.y = 300
    fake.hook(tile, "ONCLICK", 5, 5)
    fake.mouse.x = 540
    frame()
    assert.are.equal(0, tile.alpha)

    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.equal(1, tile.alpha)
    fake.writes = 0
    fake.mouse.x = 600
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("closes the picker when the reset dialog opens", function()
    openWindow()
    openPicker()
    fake.press("Reset positions")
    assert.is_nil(fake.find(function(_, d)
      return d.content == "Wild Magic"
    end))
  end)

  it("ignores a search event that arrives after the picker closed", function()
    openWindow()
    openPicker()
    local search = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    fake.hook(search, "ONCONTENTCHANGED", 0, "soul")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.has_no.errors(function()
      fake.hook(search, "ONCONTENTCHANGED", 4, "soul")
    end)
  end)

  it("closes the picker by its X, leaving the window open", function()
    openWindow()
    openPicker()
    -- The picker's X is built after the window's.
    local x
    fake.find(function(c, d)
      if fake.hasHook(c, "ONCLICK") and d.sprite == "RS3_BTN_MODAL_WINDOW_1_CLOSE_NML" then
        x = c
      end
      return false
    end)
    fake.hook(x, "ONCLICK")
    assert.is_false(shows("Wild Magic"))
    assert.is_true(shows("New bar"))
  end)

  it("closes the picker on Esc, then the window on a second Esc", function()
    openWindow()
    openPicker()
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("Wild Magic"))
    assert.is_true(shows("New bar"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("New bar"))
  end)

  it("closes the picker on a click on the page's background, leaving the window open", function()
    openWindow()
    openPicker()
    local background = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 884 and d.height == 594
    end)
    fake.hook(background, "ONCLICK")
    assert.is_false(shows("Wild Magic"))
    assert.is_true(shows("New bar"))
  end)

  it("makes no client writes while a tile drag is held still", function()
    openWindow()
    fake.mouse.x = 500
    fake.mouse.y = 300
    fake.hook(editorTile(), "ONCLICK", 5, 5)
    fake.mouse.x = 540
    frame()
    fake.writes = 0
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("destroys the window and its pages on closing, and an idle tick after reopening writes nothing", function()
    local root, _, hud = optionsOnRoot()
    fake.press("Options")
    for _, page in ipairs({ "Cooldown manager", "Buffs", "Resource bars", "Party" }) do
      fake.press(page)
    end
    fake.press("Done")
    assert.are.equal(hud, fake.live(root))
    fake.press("Options")
    -- The window opens on the page it closed on.
    assert.is_true(samples.chosen(samples.label("Party")))
    fake.writes = 0
    frame()
    fake.fire("Draw", {})
    assert.are.equal(0, fake.writes)
  end)

  it("opens where it was dragged to, scrolled where its page was left", function()
    local root, _, _, saved = optionsOnRoot()
    root:SetSize(2000, 1200)
    -- Enough windows with an opacity of their own for the page to scroll.
    for _, name in ipairs({ "CHAT", "MINIMAP", "WORN", "INVENTORY", "LORE" }) do
      saved.setWindowOpacity(name .. "_WINDOW", 50)
    end
    fake.press("Options")
    fake.press("Windows")
    -- The window's title grab sits straight on the root, and a page's scrolled content takes the wheel's y.
    local function grab()
      return fake.find(function(c, d)
        return d.parent == root and fake.hasHook(c, "ONRELEASE")
      end)
    end
    -- The newest All windows label's row sits on its page's scrolled content.
    local function scrolled()
      local all
      for _, c in ipairs(fake.created) do
        all = c.content == "All windows" and c or all
      end
      return all.parent.parent.y
    end
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONSCROLLWHEEL")
      end),
      "ONSCROLLWHEEL",
      2
    )
    local at = { grab().x, grab().y, scrolled() }
    fake.mouse.x, fake.mouse.y = at[1] + 20, at[2] + 10
    fake.hook(grab(), "ONCLICK", 20, 10)
    fake.mouse.x = at[1] + 120
    frame()
    fake.hook(grab(), "ONRELEASE")
    fake.press("Done")
    fake.press("Options")
    assert.are.same({ at[1] + 100, at[2], -96 }, { grab().x, grab().y, scrolled() })
    assert.are.equal(-96, at[3])
  end)

  it("builds each page once, on its first visit", function()
    local root = optionsOnRoot()
    fake.press("Options")
    local opened = fake.live(root)
    fake.press("Cooldown manager")
    local visited = fake.live(root)
    assert.is_true(visited > opened)
    fake.press("Style")
    fake.press("Cooldown manager")
    assert.are.equal(visited, fake.live(root))
  end)

  it("keeps three pages built, and builds one again with the bar and tab last chosen on it", function()
    local root = optionsOnRoot()
    fake.press("Options")
    local function visit()
      for _, page in ipairs({ "Party", "Resource bars", "Nameplates" }) do
        fake.press(page)
      end
      return fake.live(root)
    end
    local three = visit()
    fake.press("Cooldown manager")
    fake.press("Utility")
    fake.press("Look")
    assert.are.equal(three, visit())
    fake.press("Cooldown manager")
    assert.is_true(shows("Icon size"))
    assert.is_not_nil(fake.find(function(c, d)
      return d.content == "Utility" and fake.hasHook(c, "ONCONTENTCHANGED")
    end))
  end)

  it("leaves nothing on the root and the window closed while the plugin layer is full", function()
    local root, window, hud = optionsOnRoot()
    fake.limit = hud + 40
    fake.press("Options")
    assert.are.equal(hud, fake.live(root))
    assert.is_false(window.configuring())
    fake.limit = nil
    fake.press("Options")
    assert.is_true(window.configuring())
    assert.is_true(shows("Font"))
  end)
end)
