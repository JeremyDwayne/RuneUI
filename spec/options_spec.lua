local fake = require("spec/support/fake_ui")
local cooldowns = require("src/cooldowns")
local options = require("src/options")
local ribbon = require("src/ribbon")
local presets = require("src/presets")
local savedgroups = require("src/savedgroups")
local settings = require("src/settings")
local view = require("src/view")

local function fakeStore()
  local data = {}
  return {
    get = function(key)
      return data[key]
    end,
    set = function(key, value)
      data[key] = value
    end,
  }
end

-- The options window over a player frame and a major group, with groups filled from src/presets, after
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
  local saved = settings.load(fakeStore())
  options.create(root, {
    saved = saved,
    tracker = tracker,
    elements = elements,
    view = view,
    windows = function()
      return { open = { { name = "CHAT_WINDOW", label = "Chat" } }, closed = {} }
    end,
    refresh = function() end,
    configured = function() end,
  })
  fake.fire("ContentLayerReady", { component = fake.component() })
  fake.press("Options")
  fake.press(page or "Cooldown manager")
  return saved
end

-- Options over a player frame on a new root, with the ribbon built and the window not yet opened. Returns the
-- root, the window and the number of HUD components on the root.
local function optionsOnRoot()
  local root = fake.component()
  local elements = { player = view.playerFrame(root) }
  local hud = fake.live(root)
  local window = options.create(root, {
    saved = settings.load(fakeStore()),
    tracker = cooldowns.tracker(),
    elements = elements,
    view = view,
    windows = function()
      return { open = { { name = "CHAT_WINDOW", label = "Chat" } }, closed = {} }
    end,
    refresh = function() end,
    configured = function() end,
  })
  fake.fire("ContentLayerReady", { component = fake.component() })
  return root, window, hud
end

-- Opens the ability picker from the "+" tile, the third "+" after the two steppers'.
local function openPicker()
  fake.press("+", 3)
end

-- A rendered frame, which moves a held drag with the cursor.
local function frame()
  fake.fire("Draw", {})
end

-- Whether c is an ability tile's hit area: the one other component a release ends a press on is the window's
-- title grab, which sits straight on the root.
local function isTile(c)
  return fake.hasHook(c, "ONRELEASE") and c.parent.parent ~= nil
end

local function editorTile()
  return fake.find(isTile)
end

-- The number of ability tiles the chosen group shows.
local function tileCount()
  local count = 0
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and isTile(c) then
      count = count + 1
    end
  end
  return count
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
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

  it("enters edit mode without the window, as the minimap button's menu does, and Done only leaves it", function()
    local root = fake.component()
    local window = options.create(root, {
      saved = settings.load(fakeStore()),
      tracker = cooldowns.tracker(),
      elements = { player = view.playerFrame(root) },
      view = view,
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

  it("closes the Style page's colour popup on Esc, then the window on the next", function()
    local _, window = optionsOnRoot()
    window.open("appearance")
    fake.pressText("Default")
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
      return d.content == "Frame sizes"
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

  it("lists the pages down the side in their two groups and opens on Style", function()
    openWindow(nil, "Style")
    for _, label in ipairs({
      "RuneUI HUD",
      "Style",
      "Bars",
      "Nameplates",
      "Cooldown manager",
      "Buffs",
      "Party",
      "Damage meter",
      "Game interfaces",
      "Windows",
      "Action bars",
      "Hidden interfaces",
    }) do
      assert.is_true(shows(label))
    end
    assert.is_true(shows("Font"))
    assert.is_false(shows("New group"))
    -- The chosen page's dark label drops its shadow, which would thicken it.
    local function shadowed(label)
      return fake.find(function(_, d)
        return d.content == label
      end).isShadowed
    end
    assert.are.same({ false, true }, { shadowed("Style"), shadowed("Bars") })
  end)

  it("opens on the page asked for", function()
    local _, window = optionsOnRoot()
    window.open("party")
    assert.is_true(shows("Party frames"))
    assert.is_false(shows("Font"))
  end)

  it("draws every page, popup and spare tile again when the window opens a second time", function()
    openWindow()
    openPicker()
    fake.press("Done")
    fake.press("Options")
    for _, page in ipairs({ "Style", "Cooldown manager", "Buffs", "Bars", "Party" }) do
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

  it("saves the debuff border colour from the Buffs page's Display tab", function()
    local saved = openWindow(nil, "Buffs")
    fake.press("Display")
    fake.press("White")
    assert.are.equal("white", saved.appearance().debuffEdge)
  end)

  it("shows the saved Display settings on the Buffs page's first visit", function()
    local saved = openWindow(nil, "Style")
    saved.setAppearance("debuffEdge", "white")
    fake.press("Buffs")
    fake.press("Display")
    local edges = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Orange"
    end)
    assert.are.equal("White", fake.chosen(edges) or "none")
  end)

  it("saves a page change when the closed ribbon's checkboxes no longer take writes", function()
    local saved = openWindow(nil, "Buffs")
    -- The ribbon's check boxes sit straight on its layer, which has no parent.
    fake.find(function(_, d)
      d.dead = d.check and d.parent.parent == nil
      return false
    end)
    fake.press("Display")
    fake.press("White")
    assert.are.equal("white", saved.appearance().debuffEdge)
  end)

  it("closes the reset confirm on Esc, then the window on a second Esc", function()
    local saved = openWindow()
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    fake.press("Reset positions")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("Cancel"))
    assert.is_true(shows("New group"))
    assert.are.equal(10, saved.positions().player.x)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("New group"))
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

  it("puts every setting back to its default once Reset defaults is confirmed, leaving the window open", function()
    local saved = openWindow()
    saved.setAppearance("frameWidth", 300)
    saved.setPosition("player", { x = 10, y = 20, anchorX = 0, anchorY = 0 })
    saved.setGroup("major", "size", 50)
    saved.setTracked("target", 123, true)
    saved.setPartyTier("duo", "w", 200)
    saved.setWindowOpacity("CHAT_WINDOW", 50)
    fake.press("Reset defaults")
    fake.press("Cancel")
    assert.are.equal(300, saved.appearance().frameWidth)
    fake.press("Reset defaults")
    fake.press("Reset defaults", 2)
    assert.are.same({ 250, 35, nil, 112, nil }, {
      saved.appearance().frameWidth,
      saved.group("major").size,
      saved.tracked("target")["123"],
      saved.partyTiers().duo.w,
      saved.windowOpacities().CHAT_WINDOW,
    })
    assert.are_not.equal(10, saved.positions().player.x)
    assert.is_true(shows("RuneUI"))
  end)

  it("makes no writes on a steady tick with the window closed", function()
    openWindow()
    fake.press("Done")
    fake.writes = 0
    fake.fire("Draw", {})
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("steps the adrenaline bar width by 1 px on the Bars page and takes a typed one", function()
    local saved = openWindow(nil, "Bars")
    fake.press("+", 3)
    assert.are.equal(279, saved.appearance().barWidth)
    local field = fake.find(function(_, d)
      return d.content == "279"
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "300")
    assert.are.equal(300, saved.appearance().barWidth)
  end)

  it("turns each familiar bar off on the Bars page", function()
    local saved = openWindow(nil, "Bars")
    fake.press("Lifepoints bar")
    fake.press("Special move points bar")
    assert.are.same({ false, false }, { saved.appearance().familiarLife, saved.appearance().familiarPoints })
  end)

  it("makes no writes on a steady tick with a settings page open", function()
    for _, page in ipairs({ "Style", "Bars", "Windows", "Action bars", "Hidden interfaces" }) do
      fake.reset()
      openWindow(nil, page)
      fake.writes = 0
      fake.fire("Draw", {})
      frame()
      assert.are.equal(0, fake.writes)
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

  it("keeps the pressed tile under the cursor during a drag so the client does not release it", function()
    openWindow()
    local tile = editorTile()
    local x = tile.x
    local y = tile.y
    fake.mouse.x = 500
    fake.mouse.y = 300
    fake.hook(tile, "ONCLICK", 5, 5)
    fake.mouse.x = 540
    fake.mouse.y = 310
    frame()
    local cx = x + 45
    local cy = y + 15
    assert.is_true(tile.x <= cx - 60 and tile.x + tile.width >= cx + 60)
    assert.is_true(tile.y <= cy - 60 and tile.y + tile.height >= cy + 60)

    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ x, y }, { tile.x, tile.y })
  end)

  it("swaps a tile with the one it is dropped on", function()
    local saved = openWindow()
    local first, second = table.unpack(saved.keys("major", "magic"))
    local tile = editorTile()
    fake.mouse.x = 500
    fake.mouse.y = 300
    fake.hook(tile, "ONCLICK", 5, 5)
    fake.mouse.x = 500 + 38 + 13
    fake.mouse.y = 300 + 13
    frame()
    fake.hook(tile, "ONRELEASE")
    local keys = saved.keys("major", "magic")
    assert.are.same({ second, first }, { keys[1], keys[2] })
  end)

  it("opens the picker on the current combat style's tab and switches style by tab", function()
    openWindow()
    openPicker()
    local function listed(name)
      return fake.find(function(_, d)
        return d.content == name
      end) ~= nil
    end
    assert.are.same({ true, false }, { listed("Wild Magic"), listed("Soul Sap") })
    fake.press("Necromancy", 2)
    assert.are.same({ false, true }, { listed("Wild Magic"), listed("Soul Sap") })
  end)

  it("counts the abilities past the picker's last row and points to the search box", function()
    openWindow()
    openPicker()
    fake.press("All")
    local note = fake.find(function(_, d)
      return type(d.content) == "string" and d.content:find(" more. Search")
    end)
    local hidden = tonumber(note.content:match("^(%d+) more"))
    assert.is_true(hidden > 0)
  end)

  it("lists abilities matching the picker search from every style, leaving the All tab chosen", function()
    openWindow()
    openPicker()
    local search = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    local function listed(name)
      return fake.find(function(_, d)
        return d.content == name
      end) ~= nil
    end
    fake.hook(search, "ONCONTENTCHANGED", 0, "soul")
    assert.are.same({ false, true }, { listed("Wild Magic"), listed("Soul Sap") })
    fake.hook(search, "ONCONTENTCHANGED", 0, "wild")
    assert.are.same({ true, false }, { listed("Wild Magic"), listed("Soul Sap") })
  end)

  it("says when no ability matches the picker search", function()
    openWindow()
    openPicker()
    local search = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    fake.hook(search, "ONCONTENTCHANGED", 0, "zzz")
    assert.is_not_nil(fake.find(function(_, d)
      return d.content == "No ability matches"
    end))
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
    assert.is_true(shows("New group"))
  end)

  it("closes the picker on Esc, then the window on a second Esc", function()
    openWindow()
    openPicker()
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("Wild Magic"))
    assert.is_true(shows("New group"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("New group"))
  end)

  it("closes the picker on a click on the page's background, leaving the window open", function()
    openWindow()
    openPicker()
    local background = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 884 and d.height == 594
    end)
    fake.hook(background, "ONCLICK")
    assert.is_false(shows("Wild Magic"))
    assert.is_true(shows("New group"))
  end)

  it("opens on the worn weapon's style tab, marked Equipped, and switches style by tab", function()
    openWindow(37)
    local equipped = fake.find(function(_, d)
      return d.content == "Equipped"
    end)
    local necromancy = fake.find(function(_, d)
      return d.content == "Necromancy"
    end)
    assert.are.equal(necromancy.x, equipped.x)
    assert.are.equal(#presets.STYLES.necromancy.major, tileCount())
    fake.press("Magic")
    assert.are.equal(#presets.STYLES.magic.major, tileCount())
  end)

  it("saves the chosen group's icon size, grow and abilities setting, and names the limit by grow", function()
    local saved = openWindow()
    fake.press("+")
    fake.press("Right")
    fake.press("Every style", 3)
    local major = saved.group("major")
    assert.are.same({ 36, "right", true }, { major.size, major.grow, major.shared })
    assert.is_true(shows("Icons per column"))
    assert.is_false(shows("Icons per row"))
  end)

  it("switches a group to every style and back, keeping its abilities for the style", function()
    local saved = openWindow()
    fake.press("Every style", 3)
    assert.are.same({}, saved.keys("major", "magic"))
    fake.press("Per style")
    assert.are.same(presets.STYLES.magic.major, saved.keys("major", "magic"))
  end)

  it("moves an ability picked from another group's section into the chosen group", function()
    local saved = openWindow()
    openPicker()
    assert.is_true(shows("In Rotation"))
    fake.press("Wild Magic")
    local major = { table.unpack(presets.STYLES.magic.major) }
    major[#major + 1] = "MAGIC_WILD_MAGIC"
    assert.are.same(major, saved.keys("major", "magic"))
    assert.is_false(saved.keys("rotation", "magic")[2] == "MAGIC_WILD_MAGIC")
    assert.are.equal(#presets.STYLES.magic.rotation - 1, #saved.keys("rotation", "magic"))
  end)

  it("adds new groups after Defensives and hides New group once all four are in use", function()
    local saved = openWindow()
    for _ = 1, 3 do
      fake.press("New group")
    end
    assert.are.equal(#savedgroups.GROUPS + 4, #saved.groupNames())
    assert.is_false(shows("New group"))
  end)

  it("renames a new group from its name field", function()
    local saved = openWindow()
    fake.press("New group")
    local field = fake.find(function(c)
      return fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", 0, "Bombs")
    assert.are.equal("Bombs", saved.group("custom2").title)
    assert.is_true(shows("Bombs"))
  end)

  it("deletes a new group only on a second click", function()
    local saved = openWindow()
    fake.press("New group")
    fake.press("Delete")
    assert.is_not_nil(saved.group("custom2"))
    fake.press("Click to delete")
    assert.is_nil(saved.group("custom2"))
    assert.is_false(shows("Delete"))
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
    for _, page in ipairs({ "Cooldown manager", "Buffs", "Bars", "Party" }) do
      fake.press(page)
    end
    fake.press("Done")
    assert.are.equal(hud, fake.live(root))
    fake.press("Options")
    -- The window opens on the page it closed on, whose label in the list is the dark, unshadowed one.
    assert.is_false(fake.find(function(_, d)
      return d.content == "Party"
    end).isShadowed)
    fake.writes = 0
    frame()
    fake.fire("Draw", {})
    assert.are.equal(0, fake.writes)
  end)

  it("opens where it was dragged to, scrolled where its page was left", function()
    local root = optionsOnRoot()
    root:SetSize(2000, 1200)
    fake.press("Options")
    -- The window's title grab sits straight on the root, and a page's scrolled content takes the wheel's y.
    local function grab()
      return fake.find(function(c, d)
        return d.parent == root and fake.hasHook(c, "ONRELEASE")
      end)
    end
    -- The newest Font label's row sits on its page's scrolled content, and hides once scrolled out of view.
    local function scrolled()
      local font
      for _, c in ipairs(fake.created) do
        font = c.content == "Font" and c or font
      end
      return font.parent.parent.y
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

  it("builds Style as the window opens and each other page once, on its first visit", function()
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
