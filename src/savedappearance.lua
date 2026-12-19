-- Saved appearance: HUD text, unit frame colours, border and size, bar texture, aura bars and their sizes,
-- action bar fading, game window colours and opacity, the nameplates' look, whether the game's target panel, buff
-- bars and cast bar are hidden, how the HUD shows out of combat, the adrenaline bar's marker percents and the
-- recent custom colours.
-- Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local autohide = require("src/autohide")
local frames = require("src/frames")
local styling = require("src/style")
local util = require("src/util")

local savedappearance = {}

local whole = util.whole

-- Bar fills: one flat colour, or a gradient from top to bottom or across the bar.
savedappearance.TEXTURES = { "flat", "vertical", "horizontal" }
-- Points every HUD text role moves from its size, and unit frame, adrenaline bar and cast bar sizes.
savedappearance.TEXT_STEP_MIN = -3
savedappearance.TEXT_STEP_MAX = 6
savedappearance.FRAME_WIDTH = { min = 180, max = 400 }
-- The damage meter's width, and how many ability rows it is tall.
savedappearance.METER_WIDTH = { min = 240, max = 480 }
savedappearance.METER_ROWS = { min = 1, max = 12 }
savedappearance.FRAME_HEIGHT = { min = 30, max = 80 }
savedappearance.BAR_WIDTH = { min = 120, max = 500 }
savedappearance.BAR_HEIGHT = { min = 12, max = 40 }
savedappearance.CAST_WIDTH = { min = 150, max = 500 }
savedappearance.CAST_HEIGHT = { min = 14, max = 40 }
-- An own text size in points, for the cast bar and the aura rows.
savedappearance.TEXT_SIZE = {
  min = styling.ROLES.body + savedappearance.TEXT_STEP_MIN,
  max = styling.ROLES.body + savedappearance.TEXT_STEP_MAX,
}
-- Each aura row's default icon size, and the range of one.
savedappearance.AURA_ICONS = { combatBuffs = 36, upkeepBuffs = 26, playerDebuffs = 26, targetDebuffs = 26 }
savedappearance.AURA_ICON = { min = 18, max = 56 }
-- The game's action bars, numbered 1 for the main bar to 5, and the percent their faded opacity moves by.
savedappearance.ACTION_BARS = 5
savedappearance.OPACITY_STEP = 5
-- The HUD's faded opacity out of combat, in percent. Above 0, since a transparent component still takes clicks.
savedappearance.HUD_OPACITY = { min = 10, max = 90 }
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

-- Checks a saved text size: "hud" to follow the HUD text, or a size in points.
local function textSize(value)
  return value == "hud" or wholeIn(value, savedappearance.TEXT_SIZE.min, savedappearance.TEXT_SIZE.max)
end

local function isOpacity(value)
  return wholeIn(value, 0, 100) and whole(value) % savedappearance.OPACITY_STEP == 0
end

local function isHudOpacity(value)
  local limits = savedappearance.HUD_OPACITY
  return isOpacity(value) and value >= limits.min and value <= limits.max
end

-- Each appearance field's default and the check a saved value must pass.
local FIELDS = {
  texture = { "vertical", oneOf(savedappearance.TEXTURES) },
  -- The game's target panel, buff bars and cast bar are hidden until chosen otherwise, since RuneUI draws each.
  hideTargetPanel = { true, isBoolean },
  hideBuffBars = { true, isBoolean },
  hideCastBar = { true, isBoolean },
  -- Draws a draining bar under each aura icon.
  auraBars = { false, isBoolean },
  -- The button on the minimap: whether it shows, whether it rides the minimap's border and how far round it in
  -- thousandths, clockwise from the top left corner, and where on the screen it sits when it does not.
  minimapButton = { true, isBoolean },
  minimapLock = { true, isBoolean },
  minimapSpot = { 875, range(0, 999) },
  minimapX = { 0, range(-20000, 20000) },
  minimapY = { 0, range(-20000, 20000) },
  -- Draws each player's name over their head, and each attackable NPC's near the player.
  nameplates = { true, isBoolean },
  enemyNames = { true, isBoolean },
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
  frameWidth = { 250, range(savedappearance.FRAME_WIDTH.min, savedappearance.FRAME_WIDTH.max) },
  frameHeight = { 45, range(savedappearance.FRAME_HEIGHT.min, savedappearance.FRAME_HEIGHT.max) },
  barWidth = { 278, range(savedappearance.BAR_WIDTH.min, savedappearance.BAR_WIDTH.max) },
  barHeight = { 20, range(savedappearance.BAR_HEIGHT.min, savedappearance.BAR_HEIGHT.max) },
  castWidth = { 278, range(savedappearance.CAST_WIDTH.min, savedappearance.CAST_WIDTH.max) },
  castHeight = { 22, range(savedappearance.CAST_HEIGHT.min, savedappearance.CAST_HEIGHT.max) },
  castMatchWidth = { true, isBoolean },
  castColour = { "default", colour(styling.BAR_COLOURS) },
  castFont = {
    "hud",
    function(value)
      return value == "hud" or styling.find(styling.FAMILIES, value) ~= nil
    end,
  },
  spenders = { "below", option(styling.SPENDER_PLACES) },
  -- Whether a familiar's lifepoints and special move points each get a bar by the adrenaline bar.
  familiarLife = { true, isBoolean },
  familiarPoints = { true, isBoolean },
  castTextSize = { "hud", textSize },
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
}
-- An action bar with fadeBar<n> set draws at barOpacity<n> percent while fadeBars is on, and hoverBar<n> shows it
-- at full while the mouse is over it, or over any faded bar while hoverAllBars is on.
for bar = 1, savedappearance.ACTION_BARS do
  FIELDS["barOpacity" .. bar] = { 25, isOpacity }
  FIELDS["fadeBar" .. bar] = { false, isBoolean }
  FIELDS["hoverBar" .. bar] = { true, isBoolean }
end
-- Each aura row's icon size and text size, "hud" or points, such as combatBuffsIcon and combatBuffsText.
for row, size in pairs(savedappearance.AURA_ICONS) do
  FIELDS[row .. "Icon"] = { size, range(savedappearance.AURA_ICON.min, savedappearance.AURA_ICON.max) }
  FIELDS[row .. "Text"] = { "hud", textSize }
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
  local appearance = {}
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

  local s = {}

  -- Every field in FIELDS by name with its value. Read-only.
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
    store.set("appearance", appearance)
  end

  -- Shows value for field until the next save without saving it, as a colour drag does before its release.
  function s.previewAppearance(field, value)
    appearance[field] = readField(field, value)
    appearanceVersion = appearanceVersion + 1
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

  -- Puts every appearance field and marker back to its default.
  function s.resetAppearance()
    for field, spec in pairs(FIELDS) do
      appearance[field] = spec[1]
    end
    markers = readMarkers(nil)
    appearanceVersion = appearanceVersion + 1
    store.set("appearance", appearance)
    store.set("markers", markers)
  end

  return s
end

return savedappearance
