-- The modules the Reset HUD window puts back one by one: one for each entry of the options' sidebar that changes the
-- HUD, and Positions. Each names all it covers in a profile, and every saved setting belongs to one module. Pure.
local savedcooldownbars = require("src/settings/savedcooldownbars")

local resetmodules = {}

-- Each module in the order the window lists it: { id, label, covers, keys, bars }. covers says what goes back, which is
-- what src/settings/savedappearance has under its id, what it is saved under itself, keys, and with bars the cooldown
-- bars, which have a key each.
resetmodules.LIST = {
  {
    id = "style",
    label = "Global settings",
    covers = "Text, textures, borders, fading, glows, combat style colours",
    keys = { "styleColours" },
  },
  { id = "frames", label = "Unit frames", covers = "Sizes, colours, text, prayer bar" },
  { id = "party", label = "Party frames", covers = "Frames and role tags for each group size", keys = { "party" } },
  {
    id = "cooldowns",
    label = "Cooldown manager",
    covers = "Bars, their abilities and icons, ammo, extra action button",
    keys = { "cooldownGroups", savedcooldownbars.INDEX, "ammo" },
    bars = true,
  },
  {
    id = "bars",
    label = "Resource bars",
    covers = "Adrenaline, cast bar, stacks, familiar",
    keys = { "resourceBars", "markers" },
  },
  {
    id = "buffs",
    label = "Buffs and debuffs",
    covers = "Bars, your own among them, icons, hidden buffs",
    keys = {
      "auras",
      "otherBuffs",
      "trackedTarget",
      "trackedPlayer",
      "keepUp",
      "missingBuffs",
      "auraRules",
      "auraTimers",
      "auraColours",
      "auraIcons",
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
    keys = { "hiddenNpcs" },
  },
  { id = "meter", label = "Damage meter", covers = "Size, rate and text" },
  { id = "windows", label = "Window skins", covers = "Colours and opacity", keys = { "windows" } },
  { id = "actionbars", label = "Action bars", covers = "Fading and mouseover" },
  { id = "books", label = "Ability books", covers = "Filters and what they hide", keys = { "hiddenAbilities" } },
  {
    id = "positions",
    label = "Positions",
    covers = "Places, anchors, widths, Defensives' rows, minimap button",
    keys = { "layout", "start", "anchors", "matches", "stackPlaces", "stackGroup", "editMode" },
  },
}

-- The keys module's settings are saved under in store. module is one of LIST or src/settings/profiles' whole profile.
function resetmodules.keysIn(module, store)
  local keys = { table.unpack(module.keys or {}) }
  for _, name in ipairs(module.bars and savedcooldownbars.names(store) or {}) do
    keys[#keys + 1] = savedcooldownbars.PREFIX .. name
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
