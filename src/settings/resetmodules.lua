-- The modules the Reset defaults window puts back one by one: a module for each options page that changes the HUD, and
-- Positions. Each names all it covers in a profile, and every saved setting belongs to one module. Pure.
local aurarows = require("src/data/aurarows")
local savedappearance = require("src/settings/savedappearance")
local savedgroups = require("src/settings/savedgroups")

local resetmodules = {}

-- The Style page's fields: its own and the highlights'.
local STYLE = { "texture", "hudBorder", "font", "textStep", "edge", "textColour" }
for _, field in ipairs({ "outOfCombat", "outOfCombatOpacity", "outOfCombatPick", "showWithTarget" }) do
  STYLE[#STYLE + 1] = field
end
table.move(savedappearance.HIGHLIGHTS, 1, #savedappearance.HIGHLIGHTS, #STYLE + 1, STYLE)

-- The Buffs page's fields and label groups: its own and each row's.
local BUFFS = { "auraBars", "buffRows", "playerDebuffs", "targetDebuffs", "missingBuffs", "debuffEdge" }
local BUFF_LABELS = {}
for _, row in ipairs(aurarows) do
  BUFFS[#BUFFS + 1] = row.name .. "Icon"
  BUFF_LABELS[#BUFF_LABELS + 1] = row.name
end

local ACTION_BARS = { "fadeBars", "hoverAllBars" }
for bar = 1, savedappearance.ACTION_BARS do
  for _, field in ipairs({ "barOpacity", "fadeBar", "hoverBar" }) do
    ACTION_BARS[#ACTION_BARS + 1] = field .. bar
  end
end

-- Each module in the order the window lists it: { id, label, covers, look, labels, keys, bars }. covers says what goes
-- back, look lists its src/settings/savedappearance fields, labels its LABEL_GROUPS, keys what else it is saved under,
-- and bars is true for the one that holds the cooldown bars, which have a key each.
resetmodules.LIST = {
  { id = "style", label = "Style", covers = "Text, bar shading, borders, out of combat, highlights", look = STYLE },
  {
    id = "frames",
    label = "Player and target",
    covers = "Sizes, colours, labels, prayer bar",
    look = {
      "playerFrame",
      "targetFrame",
      "playerColour",
      "targetColour",
      "playerHealthColour",
      "targetHealthColour",
      "border",
      "lifepoints",
      "playerWidth",
      "playerHeight",
      "targetWidth",
      "targetHeight",
      "playerPercentFirst",
      "targetPercentFirst",
      "playerReversed",
      "targetReversed",
      "prayerHeight",
      "prayerColour",
      "prayerText",
    },
    labels = { "frames" },
  },
  { id = "party", label = "Party", covers = "Frames and tag places for each group size", keys = { "party" } },
  {
    id = "cooldowns",
    label = "Cooldown manager",
    covers = "Bars, their abilities and icons, ammo",
    look = { "cooldownBars", "globalSwipe", "swipeOpacity" },
    keys = { "cooldownGroups", savedgroups.INDEX, "ammo" },
    bars = true,
  },
  {
    id = "bars",
    label = "Resource bars",
    covers = "Adrenaline, cast bar, stacks, familiar",
    look = { "resourceBars" },
    keys = { "resourceBars", "markers" },
  },
  {
    id = "buffs",
    label = "Buffs",
    covers = "Rows, your own bars, Keep up, colours",
    look = BUFFS,
    labels = BUFF_LABELS,
    keys = {
      "auras",
      "trackedTarget",
      "trackedPlayer",
      "keepUp",
      "missingBuffs",
      "auraRules",
      "auraTimers",
      "auraColours",
      "auraIcons",
      "styleColours",
      "buffGroups",
      "orderBuffs",
      "orderTarget",
      "orderPlayer",
    },
  },
  {
    id = "nameplates",
    label = "Nameplates",
    covers = "Names, the target's nameplate",
    look = {
      "nameplates",
      "enemyNames",
      "targetPlate",
      "hideTargetPanel",
      "targetPlateHealth",
      "targetPlateSide",
      "targetPlateAlign",
      "targetPlatePer",
      "shortBossNames",
      "plateFont",
      "plateTextSize",
      "plateEdge",
      "plateNameColour",
      "plateBossColour",
      "plateEnemyColour",
    },
    keys = { "hiddenNpcs" },
  },
  {
    id = "meter",
    label = "Damage meter",
    covers = "Size, rate and labels",
    look = { "meter", "meterOutOfCombat", "meterOpacity", "meterRate", "meterAbilities", "meterWidth", "meterRows" },
    labels = { "meter" },
  },
  {
    id = "windows",
    label = "Windows",
    covers = "Colours and opacity",
    look = {
      "restyleWindows",
      "windowFrameColour",
      "windowFrameBrightness",
      "windowBackgroundColour",
      "windowBackgroundBrightness",
      "windowOpacity",
    },
    keys = { "windows" },
  },
  { id = "actionbars", label = "Action bars", covers = "Fading and hover", look = ACTION_BARS },
  {
    id = "hidden",
    label = "Hidden interfaces",
    covers = "Cast bar, buff bars",
    look = { "hideCastBar", "hideBuffBars" },
  },
  {
    id = "positions",
    label = "Positions",
    covers = "Places, anchors, the minimap button",
    look = { "minimapButton", "minimapLock", "minimapSpot", "minimapX", "minimapY" },
    keys = { "layout", "anchors", "stackPlaces", "stackGroup", "editMode" },
  },
}

-- The keys module's settings are saved under in store.
local function keysIn(module, store)
  local keys = { table.unpack(module.keys or {}) }
  for _, name in ipairs(module.bars and savedgroups.saved(store) or {}) do
    keys[#keys + 1] = savedgroups.PREFIX .. name
  end
  return keys
end

-- Makes what store saves under module's keys the same as from's, a store too.
function resetmodules.copyKeys(module, from, store)
  for _, key in ipairs(keysIn(module, store)) do
    store.delete(key)
  end
  for _, key in ipairs(keysIn(module, from)) do
    local value = from.get(key)
    if value ~= nil then
      store.set(key, value)
    end
  end
end

return resetmodules
