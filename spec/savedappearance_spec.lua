local colour = require("src/lib/colour")
local fakeStore = require("spec/support/fake_store")
local savedappearance = require("src/settings/savedappearance")
local tileborder = require("src/settings/tileborder")

describe("savedappearance", function()
  it("clamps marker percents to 0 through 100", function()
    local s = savedappearance.load(fakeStore())
    s.setMarker("ultimate", 150)
    s.setMarker("threshold", -5)
    assert.are.same({ threshold = 0, ultimate = 100 }, s.markers())
  end)

  it("shades bars vertically until a known texture is chosen, and saves the choice", function()
    local store = fakeStore()
    assert.are.equal("vertical", savedappearance.load(store).appearance().texture)
    savedappearance.load(store).setAppearance("texture", "flat")
    assert.are.equal("flat", savedappearance.load(store).appearance().texture)
    assert.are.equal(
      "vertical",
      savedappearance.load(fakeStore({ appearance = { texture = "plaid" } })).appearance().texture
    )
  end)

  it("keeps the window recolour on for a look saved before it had a switch", function()
    local older = savedappearance.load(fakeStore({ appearance = { windowFrameColour = "gold" } }))
    assert.is_true(older.appearance().restyleWindows)
    local off = savedappearance.load(fakeStore({ appearance = { restyleWindows = false } }))
    assert.is_false(off.appearance().restyleWindows)
    assert.is_false(savedappearance.load(fakeStore()).appearance().restyleWindows)
  end)

  it("reads today's look until the new appearance fields are chosen, and saves each one", function()
    local store = fakeStore({
      appearance = {
        texture = "vertical",
        hideTargetPanel = true,
        hideCastBar = false,
        hideBuffBars = true,
      },
    })
    local s = savedappearance.load(store)
    assert.are.same({
      texture = "vertical",
      barTexture = "none",
      barTextureStrength = 10,
      playerBarTexture = "hud",
      playerBarTextureStrength = 10,
      targetBarTexture = "hud",
      targetBarTextureStrength = 10,
      bossBarTexture = "hud",
      bossBarTextureStrength = 10,
      hideTargetPanel = true,
      hideCastBar = false,
      hideBuffBars = true,
      hideDebuffBars = true,
      unitFrames = true,
      playerFrame = true,
      targetFrame = true,
      bossFrame = true,
      hideBossBar = true,
      hideBossTimer = true,
      cooldownBars = true,
      resourceBars = true,
      buffRows = true,
      combatBuffs = true,
      upkeepBuffs = true,
      playerDebuffs = true,
      targetDebuffs = true,
      plates = true,
      nameplates = true,
      enemyNames = true,
      targetPlate = true,
      targetPlateBorder = "hud",
      targetPlateBarTexture = "hud",
      targetPlateBarTextureStrength = 10,
      targetPlateHealth = "percent",
      targetPlateColour = "default",
      targetPlateHealthColour = false,
      targetPlateSide = "top",
      targetPlateAlign = "left",
      targetPlatePer = 6,
      targetPlateIcon = 30,
      targetPlateIconGap = 2,
      targetPlateIconBackground = "default",
      targetPlateIconBorder = "default",
      targetPlateIconBar = false,
      targetPlateIconAlertBorder = "default",
      targetPlateIconAlertFlash = "default",
      shortBossNames = true,
      meter = false,
      minimapButton = true,
      ribbon = "show",
      ribbonOpacity = 30,
      hideTooltips = true,
      minimapLock = true,
      minimapSpot = 875,
      minimapX = 0,
      minimapY = 0,
      meterOutOfCombat = "show",
      meterOpacity = 50,
      meterLocked = true,
      meterRate = "dpm",
      meterAbilities = true,
      meterMatchWindows = false,
      meterBackground = "default",
      meterBorder = tileborder.METER,
      meterWidth = 272,
      runColour = "default",
      runBorder = "light",
      nextColour = "default",
      nextBorder = "double",
      readyColour = "default",
      readyBorder = "solid",
      queuedColour = "default",
      revolutionColour = "default",
      alertBorder = "default",
      alertFlash = "default",
      meterRows = 5,
      targetPlateFont = "museo",
      targetPlateTextSize = 13,
      targetPlateEdge = "shadow",
      playerPlateFont = "noto",
      playerPlateTextSize = 12,
      playerPlateEdge = "shadow",
      enemyPlateFont = "noto",
      enemyPlateTextSize = 12,
      enemyPlateEdge = "shadow",
      plateNameColour = "default",
      plateBossColour = "default",
      plateEnemyColour = "default",
      font = "museo",
      textStep = 0,
      edge = "shadow",
      textColour = "auto",
      playerColour = "default",
      targetColour = "default",
      playerHealthColour = false,
      targetHealthColour = false,
      hudBorder = tileborder.HUD.rounded,
      titles = "none",
      theme = "default",
      plainBorder = tileborder.HUD.rounded,
      plainTitles = "none",
      plainFont = "museo",
      playerBorder = "hud",
      targetBorder = "hud",
      bossBorder = "hud",
      playerTitle = "hud",
      targetTitle = "hud",
      bossTitle = "hud",
      meterTitle = "hud",
      playerLifepoints = "short",
      targetLifepoints = "short",
      bossLifepoints = "short",
      playerWidth = 250,
      playerHeight = 38,
      targetWidth = 250,
      targetHeight = 38,
      bossWidth = 300,
      bossHeight = 40,
      bossIcon = 27,
      bossIconPlace = "bottom1",
      bossIconPer = 10,
      bossIconGap = 2,
      bossIconBackground = colour.with(0x000000, 0),
      bossIconBorder = tileborder.NONE,
      bossOrderBackground = 0x000000,
      bossOrderBorder = tileborder.new(0xffffff, 1, false, false),
      prayerHeight = 6,
      playerReversed = false,
      targetReversed = false,
      bossReversed = false,
      prayerColour = "default",
      prayerText = "points",
      combatMode = true,
      combatModeIcon = 24,
      combatModeGap = 1,
      combatModeBackground = colour.with(0x000000, 0),
      combatModeBorder = tileborder.NONE,
      combatModeLetterBackground = 0x000000,
      combatModeLetterBorder = tileborder.NONE,
      combatModeSymbol = true,
      retaliateSymbol = "always",
      barOpacity1 = 25,
      barOpacity2 = 25,
      barOpacity3 = 25,
      barOpacity4 = 25,
      barOpacity5 = 25,
      fadeBar1 = false,
      fadeBar2 = false,
      fadeBar3 = false,
      fadeBar4 = false,
      fadeBar5 = false,
      hoverBar1 = true,
      hoverBar2 = true,
      hoverBar3 = true,
      hoverBar4 = true,
      hoverBar5 = true,
      hoverAllBars = true,
      combatBuffsIcon = 40,
      upkeepBuffsIcon = 30,
      playerDebuffsIcon = 30,
      targetDebuffsIcon = 30,
      labels = savedappearance.defaults().labels,
      restyleWindows = true,
      windowFrameColour = "default",
      windowFrameBrightness = 30,
      windowBackgroundColour = "default",
      windowBackgroundBrightness = 15,
      windowOpacity = 100,
      outOfCombat = "show",
      outOfCombatOpacity = 30,
      showWithTarget = true,
      outOfCombatPick = "fade",
      fadeBars = true,
      filterBooks = true,
      filterMagicAbilities = false,
      filterMagicCombat = false,
      filterMagicTeleports = false,
      filterMagicSkilling = false,
      filterPrayers = false,
      filterCurses = false,
      filterMelee = false,
      filterRanged = false,
      filterNecromancyAbilities = false,
      filterIncantations = false,
      filterDefence = false,
      filterConstitution = false,
    }, s.appearance())
    local chosen = {
      barTexture = "silk",
      barTextureStrength = 35,
      bossBarTexture = "none",
      font = "cinzel",
      textStep = -3,
      edge = "outlineShadow",
      textColour = 0x00ff88,
      playerColour = 0x123456,
      targetColour = "style",
      playerBorder = "game",
      targetBorder = tileborder.new(0x3a8dde, 3, false, true),
      meterMatchWindows = true,
      meterBackground = colour.with(0x16324f, 60),
      meterBorder = tileborder.new(0xffffff, 0, false),
      playerLifepoints = "percent",
      targetLifepoints = "percentFirst",
      playerWidth = 4000,
      playerHeight = 4,
      targetWidth = 10,
      targetHeight = 2000,
      prayerHeight = 14,
      playerReversed = true,
      targetReversed = true,
      prayerColour = 0x3a8dde,
      prayerText = "percent",
      outOfCombat = "fade",
      outOfCombatOpacity = 55,
      showWithTarget = false,
      windowFrameColour = 0x654321,
      windowBackgroundColour = "game",
      windowOpacity = 35,
      enemyNames = false,
      playerPlateFont = "cinzel",
      enemyPlateTextSize = 16,
      targetPlateEdge = "outline",
      plateNameColour = 0xabcdef,
      plateBossColour = "gold",
      plateEnemyColour = "blue",
    }
    for field, value in pairs(chosen) do
      s.setAppearance(field, value)
    end
    local reloaded = savedappearance.load(store).appearance()
    for field, value in pairs(chosen) do
      assert.are.equal(value, reloaded[field])
    end
  end)

  it("reads unknown and malformed appearance values as their defaults", function()
    local s = savedappearance.load(fakeStore({
      appearance = {
        barTexture = "hud",
        barTextureStrength = 12,
        font = "comic",
        textStep = 7,
        edge = 2,
        textColour = "plaid",
        playerColour = "teal",
        targetColour = 101 << 24,
        playerBorder = "gold",
        targetLifepoints = "all",
        playerWidth = 9,
        targetHeight = 2001,
        windowFrameColour = "none",
        windowBackgroundColour = -1,
        windowOpacity = 42,
        playerPlateFont = "papyrus",
        enemyPlateTextSize = 30,
        plateNameColour = "style",
      },
    }))
    local a = s.appearance()
    assert.are.same({ "none", 10 }, { a.barTexture, a.barTextureStrength })
    assert.are.same({ "noto", 12, "default" }, { a.playerPlateFont, a.enemyPlateTextSize, a.plateNameColour })
    assert.are.same({ "default", "default", 100 }, { a.windowFrameColour, a.windowBackgroundColour, a.windowOpacity })
    assert.are.same({ "museo", 0, "shadow", "auto", "default", "default", "hud", "short", 250, 38 }, {
      a.font,
      a.textStep,
      a.edge,
      a.textColour,
      a.playerColour,
      a.targetColour,
      a.playerBorder,
      a.targetLifepoints,
      a.playerWidth,
      a.targetHeight,
    })
  end)

  it("reads a border saved as a word as the border it drew", function()
    local saved = { hudBorder = "square", playerBorder = "rounded", targetBorder = "none" }
    local a = savedappearance.load(fakeStore({ appearance = saved })).appearance()
    assert.are.same(
      { tileborder.HUD.square, tileborder.HUD.rounded, 0 },
      { a.hudBorder, a.playerBorder, a.targetBorder.width }
    )
  end)

  it("saves the action bar fade settings and reads a bad opacity or flag as its default", function()
    local store = fakeStore()
    local s = savedappearance.load(store)
    s.setAppearance("barOpacity2", 40.0)
    s.setAppearance("fadeBar3", true)
    s.setAppearance("hoverBar5", false)
    local reloaded = savedappearance.load(store).appearance()
    assert.are.same({ 40, true, false }, { reloaded.barOpacity2, reloaded.fadeBar3, reloaded.hoverBar5 })
    assert.are.equal(math.type(40), math.type(reloaded.barOpacity2))
    for _, opacity in ipairs({ 37, -5, 105, "x" }) do
      assert.are.equal(
        25,
        savedappearance.load(fakeStore({ appearance = { barOpacity1 = opacity } })).appearance().barOpacity1
      )
    end
    local bad = savedappearance.load(fakeStore({ appearance = { fadeBar1 = "yes", hoverBar2 = 0 } }))
    assert.are.same({ false, true }, { bad.appearance().fadeBar1, bad.appearance().hoverBar2 })
  end)

  it("reads an out of combat opacity off its 5 percent steps, below 10 or above 90 as 30", function()
    for _, opacity in ipairs({ 0, 5, 33, 95, 100, "x" }) do
      local a = savedappearance.load(fakeStore({ appearance = { outOfCombatOpacity = opacity } })).appearance()
      assert.are.equal(30, a.outOfCombatOpacity, tostring(opacity))
    end
    local store = fakeStore({ appearance = { outOfCombatOpacity = 10.0, outOfCombat = "vanish" } })
    local a = savedappearance.load(store).appearance()
    assert.are.same({ 10, "show" }, { a.outOfCombatOpacity, a.outOfCombat })
  end)

  it("turns out of combat fading off to Show and back on to the last Fade or Hide picked", function()
    local store = fakeStore()
    local s = savedappearance.load(store)
    s.setOutOfCombat(true)
    assert.are.equal("fade", s.appearance().outOfCombat)
    s.setAppearance("outOfCombat", "hide")
    s.setOutOfCombat(false)
    assert.are.equal("show", s.appearance().outOfCombat)
    s.setOutOfCombat(true)
    assert.are.equal("hide", savedappearance.load(store).appearance().outOfCombat)
  end)

  it("saves each buff row's icon size and reads a bad one as its default", function()
    local store = fakeStore()
    local s = savedappearance.load(store)
    s.setAppearance("upkeepBuffsIcon", 40.0)
    local reloaded = savedappearance.load(store).appearance()
    assert.are.equal(40, reloaded.upkeepBuffsIcon)
    assert.are.equal(math.type(40), math.type(reloaded.upkeepBuffsIcon))
    local bad =
      savedappearance.load(fakeStore({ appearance = { combatBuffsIcon = 17, playerDebuffsIcon = 30.5 } })).appearance()
    assert.are.same({ 40, 30 }, { bad.combatBuffsIcon, bad.playerDebuffsIcon })
  end)

  it("starts a buff row's time and stacks at the text size an earlier save gave the row", function()
    local old = savedappearance.load(fakeStore({ appearance = { upkeepBuffsText = 15, combatBuffsText = "big" } }))
    local saved = old.appearance().labels
    assert.are.same({ 15, 15, "hud", "hud" }, {
      saved.upkeepBuffsTime.size,
      saved.upkeepBuffsStacks.size,
      saved.combatBuffsTime.size,
      saved.combatBuffsStacks.size,
    })
    local own = { upkeepBuffsTime = { size = 11 } }
    local kept = savedappearance.load(fakeStore({ appearance = { upkeepBuffsText = 15, labels = own } }))
    assert.are.same(
      { 11, 15 },
      { kept.appearance().labels.upkeepBuffsTime.size, kept.appearance().labels.upkeepBuffsStacks.size }
    )
  end)

  it("saves a label's field, and shows a previewed one unsaved", function()
    local store = fakeStore()
    local s = savedappearance.load(store)
    local version = s.appearanceVersion()
    assert.is_true(s.setElementLabel("playerName", "colour", 0x123456, true))
    assert.are.same({ 0x123456, 0 }, { s.appearance().labels.playerName.colour, store.writes })
    assert.is_true(s.setElementLabel("playerName", "colour", 0x123456))
    assert.is_false(s.setElementLabel("playerName", "place", "middle"))
    assert.is_true(s.setElementLabel("playerName", "place", 9))
    assert.are_not.equal(version, s.appearanceVersion())
    local reloaded = savedappearance.load(store).appearance().labels.playerName
    assert.are.same({ 0x123456, 9 }, { reloaded.colour, reloaded.place })
  end)

  it("reads a saved hex colour and size back as whole numbers, and counts appearance changes", function()
    local s = savedappearance.load(fakeStore({ appearance = { playerColour = 1193046.0, playerWidth = 300.0 } }))
    assert.are.equal(math.type(1193046), math.type(s.appearance().playerColour))
    assert.are.equal(math.type(300), math.type(s.appearance().playerWidth))
    local start = s.appearanceVersion()
    s.setAppearance("edge", "outline")
    s.setAppearance("texture", "horizontal")
    assert.are.equal(start + 2, s.appearanceVersion())
  end)

  it("saves nothing for a value already saved, and says whether one changed", function()
    local store = fakeStore()
    local s = savedappearance.load(store)
    assert.is_true(s.setAppearance("playerWidth", 300))
    local writes, version = store.writes, s.appearanceVersion()
    assert.is_false(s.setAppearance("playerWidth", 300))
    assert.are.same({ writes, version }, { store.writes, s.appearanceVersion() })
    s.setAppearance("playerWidth", 310, true)
    assert.is_true(s.setAppearance("playerWidth", 310))
    assert.are.equal(writes + 1, store.writes)
  end)

  it("hides the default target panel until showing it is chosen, keeping the texture beside it", function()
    local store = fakeStore()
    assert.is_true(savedappearance.load(store).appearance().hideTargetPanel)
    local s = savedappearance.load(store)
    s.setAppearance("texture", "horizontal")
    s.setAppearance("hideTargetPanel", false)
    local reloaded = savedappearance.load(store)
    assert.is_false(reloaded.appearance().hideTargetPanel)
    assert.are.equal("horizontal", reloaded.appearance().texture)
  end)

  it("hides the game's cast bar until showing it is chosen", function()
    local store = fakeStore()
    assert.is_true(savedappearance.load(store).appearance().hideCastBar)
    savedappearance.load(store).setAppearance("hideCastBar", false)
    assert.is_false(savedappearance.load(store).appearance().hideCastBar)
  end)

  it("hides the game's buff and debuff bars until chosen otherwise", function()
    local store = fakeStore()
    local function shown()
      local a = savedappearance.load(store).appearance()
      return { a.hideBuffBars, a.hideDebuffBars }
    end
    assert.are.same({ true, true }, shown())
    local s = savedappearance.load(store)
    s.setAppearance("hideDebuffBars", false)
    assert.are.same({ true, false }, shown())
  end)

  it("keeps the last five custom colours newest first, each once, across a reload", function()
    local store = fakeStore({ recentColours = { 0x111111, "teal", 2.0 } })
    local s = savedappearance.load(store)
    assert.are.same({ 0x111111, 2 }, s.recentColours())
    for _, rgb in ipairs({ 3, 4, 5, 6, 2 }) do
      s.addRecentColour(rgb)
    end
    assert.are.same({ 2, 6, 5, 4, 3 }, savedappearance.load(store).recentColours())
  end)

  it("reads a colour saved under a preset id this version lacks as Default", function()
    local s = savedappearance.load(fakeStore({ appearance = { playerColour = "equipped", targetColour = "ability" } }))
    assert.are.same({ "default", "default" }, { s.appearance().playerColour, s.appearance().targetColour })
  end)

  it("reads an adrenaline marker outside 0 to 100 as its default", function()
    local s = savedappearance.load(fakeStore({ markers = { threshold = 250, ultimate = -40 } }))
    assert.are.same({ threshold = 25, ultimate = 60 }, s.markers())
  end)
end)
