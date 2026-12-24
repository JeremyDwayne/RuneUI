-- Saved appearance: the HUD's look and what of it shows, each field in FIELDS, with the unit frames', aura rows' and
-- damage meter's labels, the adrenaline bar's marker percents and the recent custom colours. Pure: reads and writes
-- go through a store with get(key) and set(key, table), so specs use a fake.
local alerts = require("src/settings/alerts")
local aurarows = require("src/data/aurarows")
local autohide = require("src/settings/autohide")
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local frames = require("src/track/frames")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local styling = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local savedappearance = {}

local whole = util.whole

-- Points every HUD text role moves from its size.
local TEXT_STEP = { min = -3, max = 6 }
-- The range of a player or target frame's width and height and of the prayer bar's height: as wide as a frame still
-- draws, since how big one looks right is the player's choice.
savedappearance.FRAME_WIDTH = { min = 10, max = 4000 }
savedappearance.FRAME_HEIGHT = { min = 4, max = 2000 }
savedappearance.PRAYER_HEIGHT = { min = 1, max = 2000 }
-- The damage meter's width, and how many ability rows it is tall.
savedappearance.METER_WIDTH = { min = 240, max = 480 }
savedappearance.METER_ROWS = { min = 1, max = 12 }
-- An own text size in points, as the nameplates and earlier aura rows take one.
savedappearance.TEXT_SIZE = { min = styling.ROLES.body + TEXT_STEP.min, max = styling.ROLES.body + TEXT_STEP.max }
-- The sides of the target's nameplate its debuffs go on, and how many to a row.
savedappearance.PLATE_SIDES = {
  { id = "top", label = "Top" },
  { id = "bottom", label = "Bottom" },
  { id = "left", label = "Left" },
  { id = "right", label = "Right" },
}
savedappearance.PLATE_PER = { min = 1, max = 10 }
-- The range of an aura row's icon size, and of the icons on the target's nameplate.
savedappearance.AURA_ICON = { min = 18, max = 56 }
-- The game's action bars, numbered 1 for the main bar to 5.
savedappearance.ACTION_BARS = 5
-- The percent an opacity moves by, and the range of an action bar's, a game window's or a window colour's brightness,
-- of the HUD's out of combat, which stays above 0 since a transparent component still takes clicks, and of the global
-- cooldown swipe's.
savedappearance.OPACITY_STEP = 5
savedappearance.OPACITY = { min = 0, max = 100, step = savedappearance.OPACITY_STEP }
savedappearance.HUD_OPACITY = { min = 10, max = 90, step = savedappearance.OPACITY_STEP }
savedappearance.SWIPE_OPACITY = { min = 10, max = 100, step = savedappearance.OPACITY_STEP }
local DEFAULT_MARKERS = { threshold = 25, ultimate = 60 }
-- How many custom colours the colour popup's Recent row keeps.
savedappearance.RECENT_COLOURS = 5

-- Each appearance field with its default, under the src/settings/resetmodules module that puts it back.
savedappearance.FIELDS = {
  style = {
    texture = fields.option(styling.TEXTURES, "vertical"),
    hudBorder = fields.option(styling.HUD_BORDERS, "rounded"),
    font = fields.option(styling.FAMILIES, "museo"),
    textStep = fields.strict(TEXT_STEP, 0),
    edge = fields.option(styling.EDGES, "shadow"),
    textColour = fields.option(styling.TEXT_COLOURS, "auto"),
    outOfCombat = fields.option(autohide.MODES, "show"),
    outOfCombatOpacity = fields.strict(savedappearance.HUD_OPACITY, 30),
    -- The last Fade or Hide picked for outOfCombat.
    outOfCombatPick = fields.option({ "fade", "hide" }, "fade"),
    -- Keeps the HUD at full while the player has a target.
    showWithTarget = fields.bool(true),
  },
  -- The colour and border of each highlight, which the Style page puts back on their own: a running buff, a buffed next
  -- hit or cast, a ready ability, and a queued ability or pressed key, which keeps its own shapes. Then the
  -- src/settings/alerts border and flash of a buff or debuff kept up.
  highlights = {
    runColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    runBorder = fields.option(styling.RUN_BORDERS, "light"),
    nextColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    nextBorder = fields.option(styling.HIGHLIGHT_BORDERS, "double"),
    readyColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    readyBorder = fields.option(styling.HIGHLIGHT_BORDERS, "solid"),
    queuedColour = fields.colour(styling.HIGHLIGHT_COLOURS, "default"),
    alertBorder = alerts.FIELDS.alertBorder,
    alertFlash = alerts.FIELDS.alertFlash,
  },
  frames = {
    -- Draws the player frame, and the target frame while the player has a target.
    playerFrame = fields.bool(true),
    targetFrame = fields.bool(true),
    playerColour = fields.colour(styling.BAR_COLOURS, "default"),
    targetColour = fields.colour(styling.BAR_COLOURS, "default"),
    -- What each unit frame takes in place of its colour while that changes with health.
    playerHealthColour = fields.healthColour(styling.BAR_COLOURS),
    targetHealthColour = fields.healthColour(styling.BAR_COLOURS),
    border = fields.option(styling.FRAME_BORDERS, "hud"),
    lifepoints = fields.option(frames.LIFEPOINTS, "short"),
    playerWidth = fields.strict(savedappearance.FRAME_WIDTH, 250),
    playerHeight = fields.strict(savedappearance.FRAME_HEIGHT, 38),
    targetWidth = fields.strict(savedappearance.FRAME_WIDTH, 250),
    targetHeight = fields.strict(savedappearance.FRAME_HEIGHT, 38),
    -- Whether each unit frame writes the percent before the lifepoints beside it, and empties its bars from the left.
    playerPercentFirst = fields.bool(false),
    targetPercentFirst = fields.bool(false),
    playerReversed = fields.bool(false),
    targetReversed = fields.bool(false),
    -- The prayer bar in the player frame, whose height comes out of the health bar's, and what its label shows.
    prayerHeight = fields.strict(savedappearance.PRAYER_HEIGHT, 6),
    prayerColour = fields.colour(styling.BAR_COLOURS, "default"),
    prayerText = fields.option(frames.PRAYER, "points"),
  },
  cooldowns = {
    cooldownBars = fields.bool(true),
    -- Runs the global cooldown as a clock wipe over each ready icon of the cooldown bars, and its opacity in percent.
    globalSwipe = fields.bool(true),
    swipeOpacity = fields.strict(savedappearance.SWIPE_OPACITY, 45),
  },
  bars = {
    -- Draws the resource bars but the cast bar.
    resourceBars = fields.bool(true),
    -- The game's cast bar, target panel, buff bar and debuff bar are hidden until chosen otherwise, since RuneUI draws
    -- each.
    hideCastBar = fields.bool(true),
  },
  buffs = {
    -- Draws a draining bar under each aura icon.
    auraBars = fields.bool(false),
    hideBuffBars = fields.bool(true),
    hideDebuffBars = fields.bool(true),
    -- Draws the combat and upkeep buff rows, each debuff row, and the missing buff tiles.
    buffRows = fields.bool(true),
    playerDebuffs = fields.bool(true),
    targetDebuffs = fields.bool(true),
    missingBuffs = fields.bool(true),
  },
  nameplates = {
    -- Draws each player's name over their head, and each attackable NPC's near the player.
    nameplates = fields.bool(true),
    enemyNames = fields.bool(true),
    -- Draws the target's nameplate, and where the debuffs go on it: the side, for the top and bottom the end they start
    -- from, how many to a row and how big. Six of the size they start at are as wide as the nameplate.
    targetPlate = fields.bool(true),
    hideTargetPanel = fields.bool(true),
    targetPlateHealth = fields.option(frames.PLATE_LIFEPOINTS, "percent"),
    targetPlateSide = fields.option(savedappearance.PLATE_SIDES, "top"),
    targetPlateAlign = fields.option(labels.ALIGNS, "left"),
    targetPlatePer = fields.strict(savedappearance.PLATE_PER, 6),
    targetPlateIcon = fields.strict(savedappearance.AURA_ICON, 30),
    -- Names a boss by the short name players use, such as Kerapac for Kerapac, the bound.
    shortBossNames = fields.bool(true),
    plateFont = fields.option(styling.FAMILIES, "noto"),
    plateTextSize = fields.strict(savedappearance.TEXT_SIZE, 12),
    plateEdge = fields.option(styling.EDGES, "shadow"),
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
    -- Its rate, per second or per minute, whether it lists the abilities cast, and its size.
    meterRate = fields.option(styling.METER_RATES, "dpm"),
    meterAbilities = fields.bool(true),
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
  positions = {
    -- The button on the minimap: whether it shows, whether it rides the minimap's border and how far round it in
    -- thousandths, clockwise from the top left corner, and where on the screen it sits when it does not.
    minimapButton = fields.bool(true),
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
-- Each aura row's icon size, such as combatBuffsIcon.
for _, row in ipairs(aurarows) do
  savedappearance.FIELDS.buffs[row.name .. "Icon"] = fields.strict(savedappearance.AURA_ICON, row.icon)
end
-- Every field by name.
local FIELDS = {}
for _, group in pairs(savedappearance.FIELDS) do
  for name, field in pairs(group) do
    FIELDS[name] = field
  end
end

-- The labels saved with the appearance by the element whose Labels table lists them, in order: frames for the unit
-- frames, meter for the damage meter's header, and each aura row's by its name.
savedappearance.LABEL_GROUPS = {
  frames = {
    labeldefs.new("playerName", "Player name", 4),
    labeldefs.new("playerValue", "Player health", 6),
    labeldefs.new("playerPrayer", "Player prayer", 5, false),
    labeldefs.new("targetName", "Target name", 4),
    labeldefs.new("targetValue", "Target health", 6),
  },
  meter = {
    labeldefs.new("meterName", "Fight", 1),
    labeldefs.new("meterTime", "Time", 3),
    labeldefs.new("meterRate", "Rate", 7),
    labeldefs.new("meterTotal", "Total", 9),
  },
}
for _, row in ipairs(aurarows) do
  local group = {}
  for i, def in ipairs(tileicon.AURA_LABELS) do
    group[i] = { id = row.name .. def.id, label = def.label, default = def.default }
  end
  savedappearance.LABEL_GROUPS[row.name] = group
end
local LABEL_DEFAULTS = {}
for _, group in pairs(savedappearance.LABEL_GROUPS) do
  for _, def in ipairs(group) do
    LABEL_DEFAULTS[def.id] = def.default
  end
end

-- Each label's src/settings/labels setting by id, from saved, a stored appearance. One saved before labels had
-- settings kept the text size of each aura row's two under the row's name and Text.
local function readLabels(saved)
  local older = {}
  for _, row in ipairs(aurarows) do
    local text = { size = FIELDS.plateTextSize.check(saved[row.name .. "Text"]) }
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

  -- Saves one field of label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setElementLabel(id, field, value, preview)
    return edit.put("labels", appearance.labels[id], field, labels.check(field, value), preview)
  end

  -- Puts the labels of group, a LABEL_GROUPS entry, back to their defaults.
  function s.resetElementLabels(group)
    for id, setting in pairs(labeldefs.defaults(group)) do
      appearance.labels[id] = setting
    end
    edit.changed()
  end

  -- Saves the fields under look, a list of FIELDS groups, and the labels of groups, a list of LABEL_GROUPS names, as
  -- from has them, another profile's s.appearance().
  function s.takeAppearance(from, look, groups)
    for _, name in ipairs(look) do
      for field in pairs(savedappearance.FIELDS[name]) do
        appearance[field] = from[field]
      end
    end
    for _, group in ipairs(groups or {}) do
      for _, def in ipairs(savedappearance.LABEL_GROUPS[group]) do
        appearance.labels[def.id] = from.labels[def.id]
      end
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
