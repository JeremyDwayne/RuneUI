-- Saved appearance: HUD text, unit frame colours, border and size, bar texture, aura bars and their sizes, highlights,
-- the labels of the unit frames, aura rows and damage meter,
-- action bar fading, game window colours and opacity, the nameplates' look, whether the game's target panel, buff
-- bars and cast bar are hidden, the src/modules switches kept here, how the HUD shows out of combat, the adrenaline
-- bar's marker percents and the recent custom colours.
-- Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local autohide = require("src/autohide")
local frames = require("src/frames")
local labels = require("src/labels")
local styling = require("src/style")
local util = require("src/util")

local savedappearance = {}

local whole = util.whole

-- Bar fills: one flat colour, or a gradient from top to bottom or across the bar.
savedappearance.TEXTURES = { "flat", "vertical", "horizontal" }
-- Points every HUD text role moves from its size, and unit frame sizes.
savedappearance.TEXT_STEP_MIN = -3
savedappearance.TEXT_STEP_MAX = 6
savedappearance.FRAME_WIDTH = { min = 180, max = 400 }
-- The damage meter's width, and how many ability rows it is tall.
savedappearance.METER_WIDTH = { min = 240, max = 480 }
savedappearance.METER_ROWS = { min = 1, max = 12 }
savedappearance.FRAME_HEIGHT = { min = 30, max = 80 }
savedappearance.PRAYER_HEIGHT = { min = 3, max = 30 }
-- An own text size in points, as the nameplates and earlier aura rows take one.
savedappearance.TEXT_SIZE = {
  min = styling.ROLES.body + savedappearance.TEXT_STEP_MIN,
  max = styling.ROLES.body + savedappearance.TEXT_STEP_MAX,
}
-- Each aura row's default icon size, and the range of one.
savedappearance.AURA_ICONS = { combatBuffs = 40, upkeepBuffs = 30, playerDebuffs = 30, targetDebuffs = 30 }
savedappearance.AURA_ICON = { min = 18, max = 56 }
-- The game's action bars, numbered 1 for the main bar to 5, and the percent their faded opacity moves by.
savedappearance.ACTION_BARS = 5
savedappearance.OPACITY_STEP = 5
-- The HUD's faded opacity out of combat, in percent. Above 0, since a transparent component still takes clicks.
savedappearance.HUD_OPACITY = { min = 10, max = 90 }
-- The global cooldown swipe's opacity, in percent.
savedappearance.SWIPE_OPACITY = { min = 10, max = 100 }
local DEFAULT_MARKERS = { threshold = 25, ultimate = 60 }
-- How many custom colours the colour popup's Recent row keeps.
savedappearance.RECENT_COLOURS = 5

-- Whether value is a whole number from low to high.
local function wholeIn(value, low, high)
  value = type(value) == "number" and whole(value)
  return math.type(value) == "integer" and value >= low and value <= high
end

-- Checks a saved colour: an id from list or a 0xRRGGBB number.
local function colour(list)
  return function(value)
    if type(value) == "string" then
      return styling.find(list, value) ~= nil
    end
    return wholeIn(value, 0, 0xFFFFFF)
  end
end

local function option(list)
  return function(value)
    return styling.find(list, value) ~= nil
  end
end

local function oneOf(list)
  return function(value)
    return util.indexOf(list, value) ~= nil
  end
end

local function range(low, high)
  return function(value)
    return wholeIn(value, low, high)
  end
end

local function isBoolean(value)
  return type(value) == "boolean"
end

local function isOpacity(value)
  return wholeIn(value, 0, 100) and whole(value) % savedappearance.OPACITY_STEP == 0
end

local function isHudOpacity(value)
  local limits = savedappearance.HUD_OPACITY
  return isOpacity(value) and value >= limits.min and value <= limits.max
end

local function isSwipeOpacity(value)
  return isOpacity(value) and value >= savedappearance.SWIPE_OPACITY.min
end

-- Each appearance field's default and the check a saved value must pass.
local FIELDS = {
  texture = { "vertical", oneOf(savedappearance.TEXTURES) },
  -- The game's target panel, buff bars and cast bar are hidden until chosen otherwise, since RuneUI draws each.
  hideTargetPanel = { true, isBoolean },
  hideBuffBars = { true, isBoolean },
  hideCastBar = { true, isBoolean },
  -- Runs the global cooldown as a clock wipe over each ready icon of the cooldown bars, and its opacity in percent.
  globalSwipe = { true, isBoolean },
  swipeOpacity = { 45, isSwipeOpacity },
  -- Draws a draining bar under each aura icon.
  auraBars = { false, isBoolean },
  -- The button on the minimap: whether it shows, whether it rides the minimap's border and how far round it in
  -- thousandths, clockwise from the top left corner, and where on the screen it sits when it does not.
  minimapButton = { true, isBoolean },
  minimapLock = { true, isBoolean },
  minimapSpot = { 875, range(0, 999) },
  minimapX = { 0, range(-20000, 20000) },
  minimapY = { 0, range(-20000, 20000) },
  -- Draws the player frame, and the target frame while the player has a target.
  playerFrame = { true, isBoolean },
  targetFrame = { true, isBoolean },
  -- The src/modules switches with no setting of their own elsewhere: the cooldown bars, the resource bars but the cast
  -- bar, the combat and upkeep buff rows, each debuff row, and the missing buff tiles.
  cooldownBars = { true, isBoolean },
  resourceBars = { true, isBoolean },
  buffRows = { true, isBoolean },
  playerDebuffs = { true, isBoolean },
  targetDebuffs = { true, isBoolean },
  missingBuffs = { true, isBoolean },
  -- Draws each player's name over their head, and each attackable NPC's near the player.
  nameplates = { true, isBoolean },
  enemyNames = { true, isBoolean },
  -- Names a boss by the short name players use, such as Kerapac for Kerapac, the bound.
  shortBossNames = { true, isBoolean },
  -- Shows the damage meter, which reads the game's Metrics window during a fight.
  meter = { false, isBoolean },
  -- How it shows while the HUD is in its out of combat state, and the opacity it fades to, in percent.
  meterOutOfCombat = { "show", option(autohide.MODES) },
  meterOpacity = { 50, isHudOpacity },
  -- Its rate, per second or per minute, whether it lists the abilities cast, and its size.
  meterRate = { "dps", option(styling.METER_RATES) },
  meterAbilities = { true, isBoolean },
  meterWidth = { 272, range(savedappearance.METER_WIDTH.min, savedappearance.METER_WIDTH.max) },
  meterRows = { 5, range(savedappearance.METER_ROWS.min, savedappearance.METER_ROWS.max) },
  plateFont = { "noto", option(styling.FAMILIES) },
  plateTextSize = { 12, range(savedappearance.TEXT_SIZE.min, savedappearance.TEXT_SIZE.max) },
  plateEdge = { "shadow", option(styling.EDGES) },
  plateNameColour = { "default", colour(styling.PLATE_COLOURS) },
  plateBossColour = { "default", colour(styling.PLATE_COLOURS) },
  plateEnemyColour = { "default", colour(styling.PLATE_COLOURS) },
  plateIdleColour = { "default", colour(styling.PLATE_COLOURS) },
  font = { "museo", option(styling.FAMILIES) },
  textStep = { 0, range(savedappearance.TEXT_STEP_MIN, savedappearance.TEXT_STEP_MAX) },
  edge = { "shadow", option(styling.EDGES) },
  textColour = { "auto", option(styling.TEXT_COLOURS) },
  playerColour = { "default", colour(styling.BAR_COLOURS) },
  targetColour = { "default", colour(styling.BAR_COLOURS) },
  border = { "runeui", option(styling.BORDERS) },
  lifepoints = { "short", option(frames.LIFEPOINTS) },
  -- Each unit frame's width and height.
  playerWidth = { 250, range(savedappearance.FRAME_WIDTH.min, savedappearance.FRAME_WIDTH.max) },
  playerHeight = { 38, range(savedappearance.FRAME_HEIGHT.min, savedappearance.FRAME_HEIGHT.max) },
  targetWidth = { 250, range(savedappearance.FRAME_WIDTH.min, savedappearance.FRAME_WIDTH.max) },
  targetHeight = { 38, range(savedappearance.FRAME_HEIGHT.min, savedappearance.FRAME_HEIGHT.max) },
  -- The prayer bar in the player frame, whose height comes out of the health bar's, and what its label shows.
  prayerHeight = { 6, range(savedappearance.PRAYER_HEIGHT.min, savedappearance.PRAYER_HEIGHT.max) },
  prayerColour = { "default", colour(styling.BAR_COLOURS) },
  prayerText = { "points", option(frames.PRAYER) },
  debuffEdge = { "orange", option(styling.DEBUFF_EDGES) },
  -- Whether RuneUI restyles the game's windows at all, then the tints of every window's frame and background.
  restyleWindows = { false, isBoolean },
  windowFrameColour = { "default", colour(styling.WINDOW_COLOURS) },
  windowBackgroundColour = { "default", colour(styling.WINDOW_COLOURS) },
  -- Every game window's background opacity in percent, unless src/savedwindows gives the window its own.
  windowOpacity = { 100, isOpacity },
  hoverAllBars = { false, isBoolean },
  fadeBars = { true, isBoolean },
  outOfCombat = { "show", option(autohide.MODES) },
  outOfCombatOpacity = { 30, isHudOpacity },
  -- Keeps the HUD at full while the player has a target.
  showWithTarget = { true, isBoolean },
  -- The last Fade or Hide picked for outOfCombat.
  outOfCombatPick = { "fade", oneOf({ "fade", "hide" }) },
  -- The colour and border of each highlight: a running buff, a buffed next hit or cast, a ready ability, and a queued
  -- ability or pressed key, which keeps its own shapes.
  runColour = { "default", colour(styling.HIGHLIGHT_COLOURS) },
  runBorder = { "light", option(styling.RUN_BORDERS) },
  nextColour = { "default", colour(styling.HIGHLIGHT_COLOURS) },
  nextBorder = { "double", option(styling.HIGHLIGHT_BORDERS) },
  readyColour = { "default", colour(styling.HIGHLIGHT_COLOURS) },
  readyBorder = { "solid", option(styling.HIGHLIGHT_BORDERS) },
  queuedColour = { "default", colour(styling.HIGHLIGHT_COLOURS) },
  -- Draws a border round the icon of a buff or debuff that is missing or near its end, on the cooldown bars and in the
  -- buff rows.
  upkeepBorder = { true, isBoolean },
  -- Flashes the icon of a buff or debuff kept up as it nears its end and as it then goes.
  endFlash = { true, isBoolean },
}
-- The highlight fields, which the Style page's Reset highlights puts back.
savedappearance.HIGHLIGHTS = {
  "runColour",
  "runBorder",
  "nextColour",
  "nextBorder",
  "readyColour",
  "readyBorder",
  "queuedColour",
  "upkeepBorder",
  "endFlash",
}
-- An action bar with fadeBar<n> set draws at barOpacity<n> percent while fadeBars is on, and hoverBar<n> shows it
-- at full while the mouse is over it, or over any faded bar while hoverAllBars is on.
for bar = 1, savedappearance.ACTION_BARS do
  FIELDS["barOpacity" .. bar] = { 25, isOpacity }
  FIELDS["fadeBar" .. bar] = { false, isBoolean }
  FIELDS["hoverBar" .. bar] = { true, isBoolean }
end
-- Each aura row's icon size, such as combatBuffsIcon.
for row, size in pairs(savedappearance.AURA_ICONS) do
  FIELDS[row .. "Icon"] = { size, range(savedappearance.AURA_ICON.min, savedappearance.AURA_ICON.max) }
end

-- A label's id, its name on its Labels table and its default src/labels setting, which shows it unless off. A look
-- saved before labels had settings kept the text size of some under legacy, which they start at.
local function label(id, title, place, legacy, off)
  return {
    id = id,
    label = title,
    legacy = legacy,
    default = { on = not off, place = place, x = 0, y = 0, size = "hud", colour = "hud" },
  }
end
-- The labels saved with the appearance by the element whose Labels table lists them, in order: frames for the unit
-- frames, meter for the damage meter's header, and each aura row's by its name.
savedappearance.LABEL_GROUPS = {
  frames = {
    label("playerName", "Player name", 4),
    label("playerValue", "Player value", 6),
    label("playerPrayer", "Player prayer", 5, nil, true),
    label("targetName", "Target name", 4),
    label("targetValue", "Target value", 6),
  },
  meter = {
    label("meterName", "Fight", 1),
    label("meterTime", "Time", 3),
    label("meterRate", "Rate", 7),
    label("meterTotal", "Total", 9),
  },
}
for row in pairs(savedappearance.AURA_ICONS) do
  savedappearance.LABEL_GROUPS[row] = {
    label(row .. "Time", "Time left", 5, row .. "Text"),
    label(row .. "Stacks", "Stacks", 3, row .. "Text"),
  }
end
local LABELS = {}
local LABEL_DEFAULTS = {}
for _, group in pairs(savedappearance.LABEL_GROUPS) do
  for _, def in ipairs(group) do
    LABELS[def.id] = def
    LABEL_DEFAULTS[def.id] = def.default
  end
end

-- Each label's src/labels setting by id, from saved, a stored appearance or nil.
local function readLabels(saved)
  local own = type(saved.labels) == "table" and saved.labels or {}
  local out = {}
  for id, def in pairs(LABELS) do
    local default = def.default
    local size = def.legacy and saved[def.legacy]
    if wholeIn(size, savedappearance.TEXT_SIZE.min, savedappearance.TEXT_SIZE.max) then
      default = labels.read({ size = whole(size) }, default)
    end
    out[id] = labels.read(own[id], default)
  end
  return out
end

-- A saved appearance field's value, or its default when unknown or malformed.
local function readField(field, value)
  local default = FIELDS[field][1]
  local valid = FIELDS[field][2]
  if not valid(value) then
    return default
  end
  return type(value) == "number" and whole(value) or value
end

local function readAppearance(saved)
  saved = type(saved) == "table" and saved or {}
  local appearance = { labels = readLabels(saved) }
  for field in pairs(FIELDS) do
    appearance[field] = readField(field, saved[field])
  end
  return appearance
end

local function readMarkers(saved)
  local markers = {}
  for name, default in pairs(DEFAULT_MARKERS) do
    local value = type(saved) == "table" and saved[name] or nil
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
  local storedRecent = store.get("recentColours")
  for _, rgb in ipairs(type(storedRecent) == "table" and storedRecent or {}) do
    if wholeIn(rgb, 0, 0xFFFFFF) and #recent < savedappearance.RECENT_COLOURS then
      recent[#recent + 1] = whole(rgb)
    end
  end
  local appearanceVersion = 0

  -- Saves the appearance, its labels as only what differs from their defaults.
  local function save()
    store.set("appearance", labels.saving(appearance, LABEL_DEFAULTS))
  end

  local s = {}

  -- Every field in FIELDS by name with its value, and labels, each label's setting by id. Read-only.
  function s.appearance()
    return appearance
  end

  -- Saves one appearance field, reading a value it does not accept as the field's default. Picking Fade or Hide
  -- for outOfCombat also keeps it as outOfCombatPick, which s.setOutOfCombat turns back on.
  function s.setAppearance(field, value)
    appearance[field] = readField(field, value)
    if field == "outOfCombat" and appearance.outOfCombat ~= "show" then
      appearance.outOfCombatPick = appearance.outOfCombat
    end
    appearanceVersion = appearanceVersion + 1
    save()
  end

  -- Shows value for field until the next save without saving it, as a colour drag does before its release.
  function s.previewAppearance(field, value)
    appearance[field] = readField(field, value)
    appearanceVersion = appearanceVersion + 1
  end

  -- Saves field of label id as src/labels checks it, or with preview shows it until the next save without saving it,
  -- as a colour drag does before its release. Returns whether it changed, or saved a previewed value.
  local previewed = false
  function s.setElementLabel(id, field, value, preview)
    local setting = appearance.labels[id]
    value = labels.check(field, value)
    if setting == nil or value == nil or value == setting[field] and (preview or not previewed) then
      return false
    end
    setting[field] = value
    previewed = preview == true
    appearanceVersion = appearanceVersion + 1
    if not preview then
      save()
    end
    return true
  end

  -- Puts the labels of group, a LABEL_GROUPS entry, back to their defaults.
  function s.resetElementLabels(group)
    for _, def in ipairs(group) do
      appearance.labels[def.id] = labels.read(nil, def.default)
    end
    appearanceVersion = appearanceVersion + 1
    save()
  end

  -- Turns out of combat fading on, to the last Fade or Hide picked, or off, to Show, as the ribbon's switch does.
  function s.setOutOfCombat(on)
    s.setAppearance("outOfCombat", on and appearance.outOfCombatPick or "show")
  end

  -- A number that changes with every appearance change.
  function s.appearanceVersion()
    return appearanceVersion
  end

  -- { threshold, ultimate }: the adrenaline bar's marker percents.
  function s.markers()
    return { threshold = markers.threshold, ultimate = markers.ultimate }
  end

  function s.setMarker(name, percent)
    markers[name] = util.whole(clamp(percent, 0, 100))
    store.set("markers", markers)
  end

  -- Puts both markers back to their defaults.
  function s.resetMarkers()
    markers = readMarkers(nil)
    store.set("markers", markers)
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
