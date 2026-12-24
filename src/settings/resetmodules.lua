-- The modules the Reset defaults window puts back one by one: a module for each options page that changes the HUD, and
-- Positions. Each names all it covers in a profile, and every saved setting belongs to one module. Pure.
local aurarows = require("src/data/aurarows")
local savedgroups = require("src/settings/savedgroups")

local resetmodules = {}

-- Each aura row's label group.
local BUFF_LABELS = {}
for i, row in ipairs(aurarows) do
  BUFF_LABELS[i] = row.name
end

-- Each module in the order the window lists it: { id, label, covers, look, labels, keys, bars }. covers says what goes
-- back, look lists its src/settings/savedappearance FIELDS groups, labels its LABEL_GROUPS, keys what else it is saved
-- under, and bars is true for the one that holds the cooldown bars, which have a key each.
resetmodules.LIST = {
  {
    id = "style",
    label = "Style",
    covers = "Text, shading, borders, fading, highlights",
    look = { "style", "highlights" },
  },
  {
    id = "frames",
    label = "Player and target",
    covers = "Sizes, colours, labels, prayer bar",
    look = { "frames" },
    labels = { "frames" },
  },
  { id = "party", label = "Party", covers = "Frames and tag places for each group size", keys = { "party" } },
  {
    id = "cooldowns",
    label = "Cooldown manager",
    covers = "Bars, their abilities and icons, ammo",
    look = { "cooldowns" },
    keys = { "cooldownGroups", savedgroups.INDEX, "ammo" },
    bars = true,
  },
  {
    id = "bars",
    label = "Resource bars",
    covers = "Adrenaline, cast bar, stacks, familiar",
    look = { "bars" },
    keys = { "resourceBars", "markers" },
  },
  {
    id = "buffs",
    label = "Buffs",
    covers = "Rows, your own bars, Keep up, colours",
    look = { "buffs" },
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
    look = { "nameplates" },
    keys = { "hiddenNpcs" },
  },
  {
    id = "meter",
    label = "Damage meter",
    covers = "Size, rate and labels",
    look = { "meter" },
    labels = { "meter" },
  },
  {
    id = "windows",
    label = "Windows",
    covers = "Colours and opacity",
    look = { "windows" },
    keys = { "windows" },
  },
  { id = "actionbars", label = "Action bars", covers = "Fading and hover", look = { "actionbars" } },
  {
    id = "positions",
    label = "Positions",
    covers = "Places, anchors, the minimap button",
    look = { "positions" },
    keys = { "layout", "anchors", "stackPlaces", "stackGroup", "editMode" },
  },
}

-- The keys module's settings are saved under in store. module is one of LIST or src/settings/profiles' whole profile.
function resetmodules.keysIn(module, store)
  local keys = { table.unpack(module.keys or {}) }
  for _, name in ipairs(module.bars and savedgroups.saved(store) or {}) do
    keys[#keys + 1] = savedgroups.PREFIX .. name
  end
  return keys
end

-- Makes what store saves under module's keys the same as from's, a store too.
function resetmodules.copyKeys(module, from, store)
  for _, key in ipairs(resetmodules.keysIn(module, store)) do
    store.delete(key)
  end
  for _, key in ipairs(resetmodules.keysIn(module, from)) do
    local value = from.get(key)
    if value ~= nil then
      store.set(key, value)
    end
  end
end

return resetmodules
