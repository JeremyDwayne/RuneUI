-- Saved appearance: the HUD's look and what of it shows, each field in FIELDS, with the labels in LABELS, the
-- adrenaline bar's marker percents and the recent custom colours. Pure: reads and writes go through a store with
-- get(key) and set(key, table), so specs use a fake.
local abilitybooks = require("src/data/abilitybooks")
local alerts = require("src/settings/alerts")
local autohide = require("src/settings/autohide")
local buffrows = require("src/data/buffrows")
local colour = require("src/lib/colour")
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local frames = require("src/track/frames")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local outerborder = require("src/settings/outerborder")
local styling = require("src/settings/style")
local tagplaces = require("src/lib/tagplaces")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedappearance = {}

local whole = util.whole

-- Points every HUD text role moves from its size.
local TEXT_STEP = { min = -3, max = 6 }
-- The range of a unit frame's width and height and of the prayer bar's height: as wide as a frame still
-- draws, since how big one looks right is the player's choice.
savedappearance.FRAME_WIDTH = { min = 10, max = 4000 }
savedappearance.FRAME_HEIGHT = { min = 4, max = 2000 }
savedappearance.PRAYER_HEIGHT = { min = 1, max = 2000 }
-- The damage meter's width, and how many ability rows it is tall.
savedappearance.METER_WIDTH = { min = 240, max = 480 }
savedappearance.METER_ROWS = { min = 1, max = 12 }
-- An own text size in points, which the nameplates take, and a save from before labels had settings for each buff row.
savedappearance.TEXT_SIZE = { min = styling.ROLES.body + TEXT_STEP.min, max = styling.ROLES.body + TEXT_STEP.max }
-- The sides of the target's nameplate its debuffs go on, and how many to a row.
savedappearance.PLATE_SIDES = {
  { id = "top", label = "Top" },
  { id = "bottom", label = "Bottom" },
  { id = "left", label = "Left" },
  { id = "right", label = "Right" },
}
savedappearance.PLATE_PER = { min = 1, max = 10 }
-- The range of a buff row's icon size, of the icons on the target's nameplate and under the boss frame, and of the
-- combat mode's symbols.
savedappearance.BUFF_ICON = { min = 18, max = 56 }
-- When auto retaliate's symbol shows.
savedappearance.RETALIATE = {
  { id = "always", label = "Always" },
  { id = "on", label = "Only while on" },
  { id = "never", label = "Never" },
}
-- The game's action bars, numbered 1 for the main bar to 5.
savedappearance.ACTION_BARS = 5

-- What the options call action bar n, 1 being the main bar.
function savedappearance.barName(n)
  return n == 1 and "Main bar" or "Action bar " .. n
end
-- The percent an opacity moves by, the range of an action bar's, a game window's or a window colour's brightness,
-- and of the HUD's out of combat, which stays above 0 since a transparent component still takes clicks.
savedappearance.OPACITY_STEP = 5
savedappearance.OPACITY = { min = 0, max = 100, step = savedappearance.OPACITY_STEP }
savedappearance.HUD_OPACITY = { min = 10, max = 90, step = savedappearance.OPACITY_STEP }
local DEFAULT_MARKERS = { threshold = 25, ultimate = 60 }
savedappearance.MARKER = { min = 0, max = 100 }
-- How many custom colours the colour popup's Recent row keeps.
savedappearance.RECENT_COLOURS = 5

-- Each appearance field with its default, under the id of the src/settings/resetmodules module that puts it back.
savedappearance.FIELDS = {
  style = {
    -- The theme last picked, and what it set in place of what Global settings had, by PLAIN.
    theme = fields.option(outerborder.THEMES, "default"),
    plainBorder = tileborder.field(tileborder.HUD.rounded),
    plainTitles = fields.option(outerborder.TITLES, "none"),
    plainFont = fields.option(styling.FAMILIES, "museo"),
    -- Every bar's shading, then the picture over that and its strength in percent.
    texture = fields.option(styling.SHADINGS, "vertical"),
    barTexture = fields.option(styling.TEXTURES, "none"),
    barTextureStrength = fields.strict(textures.STRENGTH, textures.START),
    hudBorder = tileborder.field(tileborder.HUD.rounded),
    -- Which parts have their name on a title bar, in a src/settings/outerborder.
    titles = fields.option(outerborder.TITLES, "none"),
    font = fields.option(styling.FAMILIES, "museo"),
    textStep = fields.strict(TEXT_STEP, 0),
    edge = fields.option(styling.EDGES, "shadow"),
    textColour = fields.colour(styling.TEXT_COLOURS, "auto"),
    outOfCombat = fields.option(autohide.MODES, "show"),
    outOfCombatOpacity = fields.strict(savedappearance.HUD_OPACITY, 30),
    -- The last Fade or Hide picked for outOfCombat.
    outOfCombatPick = fields.option({ "fade", "hide" }, "fade"),
    -- Keeps the HUD at full while the player has a target.
    showWithTarget = fields.bool(true),
    minimapButton = fields.bool(true),
    -- The game's ribbon while the mouse is off it, and its opacity while that is Fade.
    ribbon = fields.option(autohide.MODES, "show"),
    ribbonOpacity = fields.strict(savedappearance.HUD_OPACITY, 30),
    -- Hides the game's hover tooltips over its action bars at 0% and over the buff bars and target panel RuneUI hides.
    hideTooltips = fields.bool(true),
    -- The colour and border of each highlight: a running buff, a buffed next hit or cast, a ready ability, and a queued
    -- ability or pressed key, which keeps its own shapes. Then the src/settings/alerts border and flash of a buff or
    -- debuff kept up.
    runColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    runBorder = fields.option(styling.RUN_BORDERS, "light"),
    nextColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    nextBorder = fields.option(styling.HIGHLIGHT_BORDERS, "double"),
    readyColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    readyBorder = fields.option(styling.HIGHLIGHT_BORDERS, "solid"),
    queuedColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    -- The mark on an icon revolution presses, and Auto Revolution's letter.
    revolutionColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    alertBorder = alerts.FIELDS.alertBorder,
    alertFlash = alerts.FIELDS.alertFlash,
  },
  frames = {
    -- Draws the unit frames: the player's, the target's while the player has a target, and the boss's in a boss fight.
    unitFrames = fields.bool(true),
    playerFrame = fields.bool(true),
    targetFrame = fields.bool(true),
    bossFrame = fields.bool(true),
    -- The game's boss bar is hidden until chosen otherwise, since the boss frame shows all it does, in its colours.
    hideBossBar = fields.bool(true),
    -- The same for its boss kill timer, whose time and colours the boss frame shows.
    hideBossTimer = fields.bool(true),
    playerColour = fields.colour(styling.BAR_COLOURS, "default"),
    targetColour = fields.colour(styling.BAR_COLOURS, "default"),
    -- What each unit frame takes in place of its colour while that changes with health.
    playerHealthColour = fields.healthColour(styling.BAR_COLOURS),
    targetHealthColour = fields.healthColour(styling.BAR_COLOURS),
    playerBorder = tileborder.field("hud", true),
    targetBorder = tileborder.field("hud", true),
    bossBorder = tileborder.field("hud", true),
    playerLifepoints = fields.option(frames.LIFEPOINTS, "short"),
    targetLifepoints = fields.option(frames.LIFEPOINTS, "short"),
    bossLifepoints = fields.option(frames.LIFEPOINTS, "short"),
    playerWidth = fields.strict(savedappearance.FRAME_WIDTH, 250),
    playerHeight = fields.strict(savedappearance.FRAME_HEIGHT, 38),
    targetWidth = fields.strict(savedappearance.FRAME_WIDTH, 250),
    targetHeight = fields.strict(savedappearance.FRAME_HEIGHT, 38),
    bossWidth = fields.strict(savedappearance.FRAME_WIDTH, 300),
    bossHeight = fields.strict(savedappearance.FRAME_HEIGHT, 40),
    -- The icons with the boss frame that say what the boss is doing: their size, where they go, how many to a line, the
    -- space between them, and their background and border, which start as none, as the game draws those icons.
    bossIcon = fields.strict(savedappearance.BUFF_ICON, 27),
    bossIconPlace = fields.option(tagplaces.PLACES, "bottom1"),
    bossIconPer = fields.strict(savedappearance.PLATE_PER, 10),
    bossIconGap = fields.strict(timerbars.GAP, 2),
    bossIconBackground = fields.colour({}, colour.with(0x000000, 0)),
    bossIconBorder = tileborder.field(tileborder.NONE),
    -- The box of the number that says in what order an icon came, white round black so it reads over any art.
    bossOrderBackground = fields.colour({}, 0x000000),
    bossOrderBorder = tileborder.field(tileborder.new(0xffffff, 1, false, false)),
    -- Whether each unit frame's bars empty from the left.
    playerReversed = fields.bool(false),
    targetReversed = fields.bool(false),
    bossReversed = fields.bool(false),
    -- The prayer bar in the player frame, whose height comes out of the health bar's, and what its label shows.
    prayerHeight = fields.strict(savedappearance.PRAYER_HEIGHT, 6),
    prayerColour = fields.colour(styling.BAR_COLOURS, "default"),
    prayerText = fields.option(frames.PRAYER, "points"),
    -- Draws the combat mode and auto retaliate as symbols this big and this far apart, on a background in a border,
    -- which start as none, and when each does. Then the box of Auto Revolution's letter.
    combatMode = fields.bool(true),
    combatModeIcon = fields.strict(savedappearance.BUFF_ICON, 24),
    combatModeGap = fields.strict(timerbars.GAP, 1),
    combatModeBackground = fields.colour({}, colour.with(0x000000, 0)),
    combatModeBorder = tileborder.field(tileborder.NONE),
    combatModeLetterBackground = fields.colour({}, 0x000000),
    combatModeLetterBorder = tileborder.field(tileborder.NONE),
    combatModeSymbol = fields.bool(true),
    retaliateSymbol = fields.option(savedappearance.RETALIATE, "always"),
  },
  -- Draws the cooldown bars, and the ammo icon and text.
  cooldowns = { cooldownBars = fields.bool(true) },
  bars = {
    -- Draws the resource bars, the cast bar among them.
    resourceBars = fields.bool(true),
    -- The game's cast bar, target panel, buff bar and debuff bar are hidden until chosen otherwise, since RuneUI draws
    -- each.
    hideCastBar = fields.bool(true),
  },
  buffs = {
    hideBuffBars = fields.bool(true),
    hideDebuffBars = fields.bool(true),
    -- Draws the bars of buffs and debuffs, the player's own among them.
    buffRows = fields.bool(true),
  },
  nameplates = {
    -- Draws the nameplates: each player's name over their head, each attackable NPC's near the player, and the
    -- target's.
    plates = fields.bool(true),
    nameplates = fields.bool(true),
    enemyNames = fields.bool(true),
    targetPlate = fields.bool(true),
    hideTargetPanel = fields.bool(true),
    targetPlateHealth = fields.option(frames.PLATE_LIFEPOINTS, "percent"),
    -- The colour of the target's, and what it takes in place of that while its colour changes with health.
    targetPlateColour = fields.colour(styling.BAR_COLOURS, "default"),
    targetPlateHealthColour = fields.healthColour(styling.BAR_COLOURS),
    targetPlateBorder = tileborder.field("hud"),
    -- Where the debuffs go on the target's: the side, for the top and bottom the end they start from, how many to a
    -- row, how big and how far apart. Six of the size they start at are as wide as the nameplate. The rest is what the
    -- src/settings/timerbars record of a bar of debuffs holds for its icons.
    targetPlateSide = fields.option(savedappearance.PLATE_SIDES, "top"),
    targetPlateAlign = fields.option(labels.ALIGNS, "left"),
    targetPlatePer = fields.strict(savedappearance.PLATE_PER, 6),
    targetPlateIcon = fields.strict(savedappearance.BUFF_ICON, 30),
    targetPlateIconGap = fields.strict(timerbars.GAP, 2),
    targetPlateIconBackground = fields.colour({ "default" }, "default"),
    targetPlateIconBorder = tileborder.field("default"),
    targetPlateIconBar = fields.bool(false),
    targetPlateIconAlertBorder = alerts.FIELDS.alertBorder,
    targetPlateIconAlertFlash = alerts.FIELDS.alertFlash,
    -- Names a boss by the short name players use, such as Kerapac for Kerapac, the bound.
    shortBossNames = fields.bool(true),
    plateNameColour = fields.colour(styling.PLATE_COLOURS, "default"),
    plateBossColour = fields.colour(styling.PLATE_COLOURS, "default"),
    plateEnemyColour = fields.colour(styling.PLATE_COLOURS, "default"),
  },
  meter = {
    -- Shows the damage meter, which reads the game's Metrics window during a fight.
    meter = fields.bool(false),
    -- How it shows while the HUD is in its out of combat state, and the opacity it fades to, in percent.
    meterOutOfCombat = fields.option(autohide.MODES, "show"),
    meterOpacity = fields.strict(savedappearance.HUD_OPACITY, 50),
    -- Whether a drag moves it only in edit mode, its rate, per second or per minute, whether it lists the abilities
    -- cast, whether its panel matches the game's windows, the background and border it has while it does not, and its
    -- size.
    meterLocked = fields.bool(true),
    meterRate = fields.option(styling.METER_RATES, "dpm"),
    meterAbilities = fields.bool(true),
    meterMatchWindows = fields.bool(false),
    meterBackground = fields.colour(styling.PLATE_COLOURS, "default"),
    meterBorder = tileborder.field(tileborder.METER),
    meterWidth = fields.strict(savedappearance.METER_WIDTH, 272),
    meterRows = fields.strict(savedappearance.METER_ROWS, 5),
  },
  windows = {
    -- Whether RuneUI restyles the game's windows at all, then the colour of every window's frame and background, and
    -- how bright each draws in percent.
    restyleWindows = fields.bool(false),
    windowFrameColour = fields.colour(styling.WINDOW_COLOURS, "default"),
    windowFrameBrightness = fields.strict(savedappearance.OPACITY, 30),
    windowBackgroundColour = fields.colour(styling.WINDOW_COLOURS, "default"),
    windowBackgroundBrightness = fields.strict(savedappearance.OPACITY, 15),
    -- Every game window's background opacity in percent, unless src/settings/savedwindows gives the window its own.
    windowOpacity = fields.strict(savedappearance.OPACITY, 100),
  },
  -- An action bar with fadeBar<n> set draws at barOpacity<n> percent while fadeBars is on, and hoverBar<n> shows it at
  -- full while the mouse is over it, or over any faded bar while hoverAllBars is on.
  actionbars = { hoverAllBars = fields.bool(true), fadeBars = fields.bool(true) },
  -- While filterBooks is on, a page of src/data/abilitybooks whose field is on shows without what
  -- src/settings/savedbooks hides.
  books = { filterBooks = fields.bool(true) },
  positions = {
    -- Whether the minimap button rides the minimap's border and how far round it in thousandths, clockwise from the
    -- top left corner, and where on the screen it sits when it does not.
    minimapLock = fields.bool(true),
    minimapSpot = fields.strict({ min = 0, max = 999 }, 875),
    minimapX = fields.strict({ min = -20000, max = 20000 }, 0),
    minimapY = fields.strict({ min = -20000, max = 20000 }, 0),
  },
}
for bar = 1, savedappearance.ACTION_BARS do
  savedappearance.FIELDS.actionbars["barOpacity" .. bar] = fields.strict(savedappearance.OPACITY, 25)
  savedappearance.FIELDS.actionbars["fadeBar" .. bar] = fields.bool(false)
  savedappearance.FIELDS.actionbars["hoverBar" .. bar] = fields.bool(true)
end
for _, page in ipairs(abilitybooks.PAGES) do
  savedappearance.FIELDS.books[page.field] = fields.bool(false)
end
-- The texture over the bars of each unit frame and of the target's nameplate, such as playerBarTexture, and its
-- strength.
for frame, part in pairs({ player = "frames", target = "frames", boss = "frames", targetPlate = "nameplates" }) do
  savedappearance.FIELDS[part][frame .. "BarTexture"] = fields.option(styling.OWN_TEXTURES, "hud")
  savedappearance.FIELDS[part][frame .. "BarTextureStrength"] = fields.strict(textures.STRENGTH, textures.START)
end
-- Whether each of these has its name on a title bar, such as bossTitle, over what titles says.
for name, part in pairs({ player = "frames", target = "frames", boss = "frames", meter = "meter" }) do
  savedappearance.FIELDS[part][name .. "Title"] = fields.option({ "hud", "on", "off" }, "hud")
end
-- Whether each buff row shows, such as combatBuffs, and its icon size, such as combatBuffsIcon.
for _, row in ipairs(buffrows) do
  savedappearance.FIELDS.buffs[row.name] = fields.bool(true)
  savedappearance.FIELDS.buffs[row.name .. "Icon"] = fields.strict(savedappearance.BUFF_ICON, row.icon)
end
-- The font, text size and outline of each kind of nameplate, such as enemyPlateFont. The target's starts at the HUD's.
for kind, default in pairs({
  target = { font = "museo", size = styling.ROLES.body },
  player = { font = "noto", size = 12 },
  enemy = { font = "noto", size = 12 },
}) do
  local plates = savedappearance.FIELDS.nameplates
  plates[kind .. "PlateFont"] = fields.option(styling.FAMILIES, default.font)
  plates[kind .. "PlateTextSize"] = fields.strict(savedappearance.TEXT_SIZE, default.size)
  plates[kind .. "PlateEdge"] = fields.option(styling.EDGES, "shadow")
end
-- The field that keeps what each one a theme sets was before it.
local PLAIN = { hudBorder = "plainBorder", titles = "plainTitles", font = "plainFont" }
-- Every field by name.
local FIELDS = {}
for _, group in pairs(savedappearance.FIELDS) do
  for name, field in pairs(group) do
    FIELDS[name] = field
  end
end

-- The labels saved with the appearance, by module as FIELDS is: the time on the game's extra action button, the unit
-- frames' and the combat mode's letter, the damage meter's header, and those of the icons of each row of buffs or
-- debuffs, whose ids start with its name, and of the debuffs on the target's nameplate, whose start with targetPlate.
savedappearance.LABELS = {
  cooldowns = { labeldefs.sized("extraAction", 5, 24) },
  frames = {
    labeldefs.new("playerName", 4),
    labeldefs.new("playerValue", 6),
    labeldefs.new("playerPrayer", 5, false),
    labeldefs.new("targetName", 4),
    labeldefs.new("targetValue", 6),
    labeldefs.new("bossName", 4),
    labeldefs.new("bossValue", 6),
    labeldefs.outside("bossPhase", 8, "right"),
    labeldefs.outside("bossEnrage", 8, "right"),
    labeldefs.outside("bossTimer", 6, "center"),
    labeldefs.new("bossStacks", 9),
    labeldefs.sized("bossOrder", 1, 9),
    labeldefs.sized("combatModeLetter", 9, 10),
  },
  meter = {
    labeldefs.new("meterName", 1),
    labeldefs.new("meterTime", 3),
    labeldefs.new("meterRate", 7),
    labeldefs.new("meterTotal", 9),
  },
  buffs = {},
  nameplates = {},
}
for _, def in ipairs(tileicon.BUFF_LABELS) do
  for _, row in ipairs(buffrows) do
    table.insert(savedappearance.LABELS.buffs, { id = row.name .. def.id, default = def.default })
  end
  table.insert(savedappearance.LABELS.nameplates, { id = "targetPlate" .. def.id, default = def.default })
end
local LABEL_DEFAULTS = {}
for _, group in pairs(savedappearance.LABELS) do
  for _, def in ipairs(group) do
    LABEL_DEFAULTS[def.id] = def.default
  end
end

-- Each label's src/settings/labels setting by id, from saved, a stored appearance. One saved before labels had
-- settings kept the text size of each buff row's two under the row's name and Text.
local function readLabels(saved)
  local older = {}
  for _, row in ipairs(buffrows) do
    local text = { size = FIELDS.enemyPlateTextSize.check(saved[row.name .. "Text"]) }
    older[row.name .. "Time"], older[row.name .. "Stacks"] = text, text
  end
  return labels.read(saved.labels, labels.read(older, LABEL_DEFAULTS))
end

local function readAppearance(saved)
  saved = util.tableOr(saved)
  local appearance = fields.read(FIELDS, saved)
  appearance.labels = readLabels(saved)
  return appearance
end

local function readMarkers(saved)
  saved = util.tableOr(saved)
  local markers = {}
  for name, default in pairs(DEFAULT_MARKERS) do
    local value = saved[name]
    markers[name] = type(value) == "number" and value >= 0 and value <= 100 and whole(value) or default
  end
  return markers
end

-- Every appearance field at its default, the look of a HUD element before main.lua gives it one.
function savedappearance.defaults()
  return readAppearance(nil)
end

-- Loads the appearance, markers and recent colours from store, reading an unknown or malformed value as its
-- default and dropping a malformed recent colour.
function savedappearance.load(store)
  local stored = store.get("appearance")
  local appearance = readAppearance(stored)
  -- A look saved before the window recolour had a switch keeps it on.
  if type(stored) == "table" and stored.restyleWindows == nil then
    appearance.restyleWindows = true
  end
  local markers = readMarkers(store.get("markers"))
  local recent = {}
  for _, rgb in ipairs(util.tableOr(store.get("recentColours"))) do
    if #recent < savedappearance.RECENT_COLOURS then
      recent[#recent + 1] = fields.rgb(rgb)
    end
  end

  -- Saves the appearance, its labels as only what differs from their defaults.
  local function save()
    store.set("appearance", labels.saving(appearance, LABEL_DEFAULTS))
  end
  local edit = edits.new(save)

  local s = {}

  -- Every field in FIELDS by name with its value, and labels, each label's setting by id. Read-only.
  function s.appearance()
    return appearance
  end

  -- Saves one appearance field, or with preview shows it until the next save, and returns whether it changed, as
  -- edits.put. A value it does not accept, such as nil, reads as the field's default. Picking Fade or Hide for
  -- outOfCombat also keeps it as outOfCombatPick, which s.setOutOfCombat turns back on.
  function s.setAppearance(field, value, preview)
    value = FIELDS[field].check(value)
    if value == nil then
      value = FIELDS[field].default
    end
    if field == "outOfCombat" and value ~= "show" then
      appearance.outOfCombatPick = value
    end
    return edit.put("appearance", appearance, field, value, preview)
  end

  -- Puts theme id of src/settings/outerborder's in use. What the last one set goes back to what it was before that,
  -- unless the player has changed it since, where another colour or size for the theme's border is no change of border.
  function s.setTheme(id)
    for field, value in pairs(styling.find(outerborder.THEMES, appearance.theme).sets) do
      local now = appearance[field]
      if now == value or field == "hudBorder" and now.outer == value.outer then
        s.setAppearance(field, appearance[PLAIN[field]])
      end
    end
    for field, value in pairs(styling.find(outerborder.THEMES, id).sets) do
      s.setAppearance(PLAIN[field], appearance[field])
      s.setAppearance(field, value)
    end
    s.setAppearance("theme", id)
  end

  -- Saves one field of label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setElementLabel(id, field, value, preview)
    return edit.put("labels", appearance.labels[id], field, labels.check(field, value), preview)
  end

  -- Saves the fields and labels of the module with that id as from has them, another profile's s.appearance().
  function s.takeAppearance(from, module)
    for field in pairs(savedappearance.FIELDS[module] or {}) do
      appearance[field] = from[field]
    end
    for _, def in ipairs(savedappearance.LABELS[module] or {}) do
      appearance.labels[def.id] = from.labels[def.id]
    end
    edit.changed()
  end

  -- Turns out of combat fading on, to the last Fade or Hide picked, or off, to Show, as the ribbon's switch does.
  function s.setOutOfCombat(on)
    s.setAppearance("outOfCombat", on and appearance.outOfCombatPick or "show")
  end

  s.appearanceVersion = edit.version

  -- { threshold, ultimate }: the adrenaline bar's marker percents.
  function s.markers()
    return { threshold = markers.threshold, ultimate = markers.ultimate }
  end

  -- Moves the marker called name to percent, and returns whether that moved it.
  function s.setMarker(name, percent)
    percent = whole(clamp(percent, 0, 100))
    if markers[name] == percent then
      return false
    end
    markers[name] = percent
    store.set("markers", markers)
    return true
  end

  -- The custom colours set last, newest first. Read-only.
  function s.recentColours()
    return recent
  end

  -- Puts rgb first among the recent colours, once, keeping RECENT_COLOURS.
  function s.addRecentColour(rgb)
    if recent[1] == rgb then
      return
    end
    local at = util.indexOf(recent, rgb)
    if at ~= nil then
      table.remove(recent, at)
    end
    table.insert(recent, 1, rgb)
    recent[savedappearance.RECENT_COLOURS + 1] = nil
    store.set("recentColours", recent)
  end

  return s
end

return savedappearance
