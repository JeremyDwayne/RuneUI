-- Brings a saved profile up to the current defaults and layout of keys, each upgrade once per profile. The first takes
-- abilities the game removed out of the cooldown groups, gives a style whose lists were never changed the ones
-- that replaced them, and moves Bone Shield to the upkeep row. The second gives each cooldown bar a key of its own,
-- leaving the old "cooldownGroups" value as it was. The third, src/barupgrade, splits the resource bar into its bars.
-- The fourth gives the special attack tile its own key, as Instability's became that special's own tile. The sixth
-- keeps the sizes an earlier profile drew with, before the thinner defaults, and runs first, since the third places
-- bars by their sizes. A profile that has never saved anything is new and takes the new sizes. The seventh keeps
-- adrenaline's percent at the HUD text size, which it drew at before it started at 12 pt, and runs after the sixth. The
-- eighth keeps each cooldown bar showing a running buff in its buff row too, as an earlier profile did before bars
-- started without it, and runs after the rest. The ninth gives the player and target frames the one size both shared,
-- and runs before the third, which reads it. After the rest it keeps the global cooldown 4 px high between Rotation and
-- adrenaline, where an earlier profile drew it before it started 3 px high on top of adrenaline, adrenaline's percent
-- at 12 pt on the bar's middle, and the party grid beside the player frame. The tenth splits the ammo stacks bar into
-- Deathspore's and Wen's. The eleventh keeps a duo's and a party's cells the size they were, filling rows with their
-- tags inside. The twelfth gives a large group's and a raid's cells their current start where the player changed
-- neither size, fill nor tags. The thirteenth files the one tracker for the necromancy spirits in the upkeep row, gives
-- a solid running buff border its running light and moves the time of a bar's Bar style to the icon's middle, where it
-- draws large. The sixteenth has a stack bar that showed with every style show with its own, and puts the stack bars
-- that hang from one another in one group. The seventeenth keeps the cooldown bars, their sizes, adrenaline's own width
-- and the places of the buff and debuff rows, as an earlier profile drew them before a new one started with nine
-- Rotation icons and its debuffs under the frames. It runs before the third, which places bars by their sizes. The
-- fifth, fourteenth and fifteenth change nothing, as the sixteenth places every stack bar. Choices a player made stay.
-- Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/bardefs")
local barupgrade = require("src/barupgrade")
local party = require("src/party")
local profiles = require("src/profiles")
local savedauras = require("src/savedauras")
local savedbars = require("src/savedbars")
local savedammo = require("src/savedammo")
local savedgroups = require("src/savedgroups")
local savedlayout = require("src/savedlayout")
local savedstacks = require("src/savedstacks")
local showrules = require("src/showrules")
local util = require("src/util")

local savedupgrade = {}

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 17
local KEY = "upgraded"
local BONE_SHIELD = tostring(id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD)

-- Abilities no longer in the game, and the two that are now casts of Dismember, whose tile shows them.
local REMOVED = {
  MAGIC_METAMORPHOSIS = true,
  MAGIC_IMPACT2 = true,
  RANGED_UNLOAD = true,
  RANGED_EXPLOSIVE_SHOT = true,
  RANGED_FRAGMENTATION_SHOT = true,
  RANGED_PUNCTURE_ARROW = true,
  STRENGTH_DESTROY = true,
  STRENGTH_QUAKE = true,
  ATTACK_EVISCERATE = true,
  ATTACK_HAEMORRHAGE = true,
}

-- The major and rotation keys a profile without the upgrade started with, each list joined by spaces.
local STARTED = {
  necromancy = {
    major = "NECROMANCY_LIVING_DEATH NECROMANCY_DEATH_SKULLS",
    rotation = "NECROMANCY_SOUL_SAP NECROMANCY_DEATH_TOUCH NECROMANCY_FINGER_OF_DEATH NECROMANCY_VOLLEY_OF_SOULS "
      .. "NECROMANCY_BLOAT NECROMANCY_COMMAND_VENGEFUL_GHOST",
  },
  magic = {
    major = "MAGIC_SUNSHINE MAGIC_TSUNAMI MAGIC_OVERLOAD MAGIC_METAMORPHOSIS",
    rotation = "MAGIC_CONCENTRATED_BLAST MAGIC_SONIC_BOOM MAGIC_DRAGON_BREATH MAGIC_MAGMA_TEMPEST MAGIC_WILD_MAGIC "
      .. "MAGIC_CHOKE",
  },
  ranged = {
    major = "RANGED_DEATHS_SWIFTNESS RANGED_HEADSHOT RANGED_UNLOAD RANGED_SHADOW_TENDRILS",
    rotation = "RANGED_RAPID_FIRE RANGED_SNAP_SHOT RANGED_RICOCHET RANGED_BOMBARDMENT RANGED_CORRUPTION "
      .. "RANGED_GALESHOT",
  },
  melee = {
    major = "STRENGTH_BERSERK ATTACK_METEOR_STRIKE ATTACK_OVERPOWER ATTACK_EVISCERATE",
    rotation = "STRENGTH_ASSAULT ATTACK_WHIRLWIND STRENGTH_DESTROY MELEE_DISMEMBER ATTACK_CHARGE ATTACK_FLURRY",
  },
}

-- The cooldown bars a profile started with before the seventeenth upgrade, their Major and Rotation lists by style and
-- their shared lists each joined by spaces.
local STARTED_BARS = {
  major = { title = "Major", size = 35, perRow = 6, gap = 2, shared = false },
  rotation = { title = "Rotation", size = 45, perRow = 6, gap = 2, shared = false },
  utility = { title = "Utility", size = 30, perRow = 8, gap = 2, shared = true },
  custom1 = { title = "Defensives", size = 30, perRow = 8, gap = 2, shared = true },
}
local STARTED_STYLES = {
  necromancy = {
    major = "NECROMANCY_DEATH_SKULLS NECROMANCY_LIVING_DEATH NECROMANCY_SPLIT_SOUL",
    rotation = "NECROMANCY_SOUL_SAP NECROMANCY_DEATH_TOUCH NECROMANCY_VOLLEY_OF_SOULS NECROMANCY_FINGER_OF_DEATH "
      .. "NECROMANCY_BLOAT NECROMANCY_COMMAND_SKELETON_WARRIOR",
  },
  magic = {
    major = "MAGIC_SUNSHINE MAGIC_TSUNAMI MAGIC_OVERLOAD MAGIC_SMOKE_TENDRILS MAGIC_CHASTISE",
    rotation = "MAGIC_CONCENTRATED_BLAST MAGIC_COMBUST MAGIC_SONIC_BOOM MAGIC_WILD_MAGIC MAGIC_CHOKE MAGIC_CHAIN",
  },
  ranged = {
    major = "RANGED_DEATHS_SWIFTNESS RANGED_IMBUE_SHADOWS RANGED_SHADOW_TENDRILS RANGED_HEADSHOT",
    rotation = "RANGED_RICOCHET RANGED_GALESHOT RANGED_RAPID_FIRE RANGED_SNIPE RANGED_SNAP_SHOT RANGED_PIERCING_SHOT",
  },
  melee = {
    major = "STRENGTH_BERSERK ATTACK_METEOR_STRIKE STRENGTH_CHAOS_ROAR ATTACK_OVERPOWER",
    rotation = "ATTACK_ADAPTIVE_SWEEP MELEE_DISMEMBER ATTACK_WHIRLWIND ATTACK_FLURRY STRENGTH_FURY STRENGTH_ASSAULT",
  },
}
local STARTED_KEYS = {
  utility = "ATTACK_BLADED_DIVE MAGIC_SURGE RANGED_ESCAPE CONSTITUTION_SPECIAL_ATTACK "
    .. "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET",
  custom1 = "DEFENCE_FREEDOM DEFENCE_ANTICIPATION DEFENCE_RESONANCE DEFENCE_DEVOTION DEFENCE_BARRICADE "
    .. "DEFENCE_REFLECT DEFENCE_DEBILITATE DEFENCE_HEROISM",
}
-- How far under the Major bar's top the ammo icon and text started then, by src/savedammo ELEMENTS id.
local AMMO_BELOW = { icon = 96, text = 156 }

-- The keys of a list joined by spaces.
local function split(joined)
  local keys = {}
  for key in joined:gmatch("%S+") do
    keys[#keys + 1] = key
  end
  return keys
end

local function tableOr(value)
  return type(value) == "table" and value or {}
end

-- The ability keys of list that drop does not hold, in order.
local function without(list, drop)
  local out = {}
  for _, key in ipairs(tableOr(list)) do
    if type(key) == "string" and not drop[key] then
      out[#out + 1] = key
    end
  end
  return out
end

-- Upgrades groups, { [name] = saved group }, in place.
local function upgradeGroups(groups)
  local major, rotation = tableOr(groups.major), tableOr(groups.rotation)
  local untouched = {}
  for style, started in pairs(STARTED) do
    untouched[style] = table.concat(without(tableOr(major.styles)[style], {}), " ") == started.major
      and table.concat(without(tableOr(rotation.styles)[style], {}), " ") == started.rotation
  end
  -- The keys the other groups show, by style, which a refilled list leaves out so no ability shows twice.
  local elsewhere = { necromancy = {}, magic = {}, ranged = {}, melee = {} }
  for name, group in pairs(groups) do
    group = tableOr(group)
    group.keys = without(group.keys, REMOVED)
    local styles = tableOr(group.styles)
    for style, held in pairs(elsewhere) do
      styles[style] = without(styles[style], REMOVED)
      if name ~= "major" and name ~= "rotation" then
        for _, key in ipairs(group.shared == false and styles[style] or group.keys) do
          held[key] = true
        end
      end
    end
    group.styles = styles
  end
  for style in pairs(STARTED) do
    if untouched[style] then
      major.styles[style] = without(split(STARTED_STYLES[style].major), elsewhere[style])
      rotation.styles[style] = without(split(STARTED_STYLES[style].rotation), elsewhere[style])
    end
  end
end

-- The first upgrade: abilities the game removed, the lists that replaced the first ones and Bone Shield's row.
local function refreshLists(store)
  local saved = store.get("cooldownGroups")
  if type(saved) == "table" and type(saved.groups) == "table" then
    upgradeGroups(saved.groups)
    store.set("cooldownGroups", saved)
  end
  local auras = store.get("auras")
  if type(auras) == "table" and auras[BONE_SHIELD] == "combat" then
    auras[BONE_SHIELD] = "upkeep"
    store.set("auras", auras)
  end
end

-- The second upgrade: each bar in "cooldownGroups" under its own key, unless bars are saved that way already.
local function splitBars(store)
  local saved = tableOr(store.get("cooldownGroups")).groups
  if type(saved) ~= "table" or type(store.get(savedgroups.INDEX)) == "table" then
    return
  end
  local added = {}
  for name, group in pairs(saved) do
    if type(group) == "table" then
      local number = savedgroups.customNumber(name)
      if number ~= nil then
        added[#added + 1] = name
      end
      store.set(savedgroups.PREFIX .. name, group)
    end
  end
  table.sort(added, function(a, b)
    return savedgroups.customNumber(a) < savedgroups.customNumber(b)
  end)
  store.set(savedgroups.INDEX, { names = added })
end

-- The fourth upgrade: the special attack tile, saved under Instability's key, takes the key of its own.
local function renameSpecial(store)
  local function renamed(list)
    for i, key in ipairs(tableOr(list)) do
      if key == "WEAPON_INSTABILITY" then
        list[i] = "CONSTITUTION_SPECIAL_ATTACK"
      end
    end
    return list
  end
  for _, name in ipairs(savedgroups.saved(store)) do
    local group = store.get(savedgroups.PREFIX .. name)
    if type(group) == "table" then
      renamed(group.keys)
      for _, list in pairs(tableOr(group.styles)) do
        renamed(list)
      end
      store.set(savedgroups.PREFIX .. name, group)
    end
  end
end

-- The tenth upgrade: the ammo stacks bar becomes Deathspore's and Wen's, which starts with its settings.
-- Both take the new default height, which their names fit, unless the player chose one.
local function splitAmmo(store)
  local bars = tableOr(store.get(savedbars.KEY))
  local spore = bars.ammoStacks
  if type(spore) ~= "table" then
    return
  end
  if spore.height == 6 or spore.height == 8 then
    spore.height = nil
  end
  bars.wenStacks = {}
  for field, value in pairs(spore) do
    bars.wenStacks[field] = value
  end
  store.set(savedbars.KEY, bars)
end

-- The sizes before the thinner defaults: the appearance fields', and each resource bar's height.
local OLD_LOOK = { frameHeight = 45, combatBuffsIcon = 36, upkeepBuffsIcon = 26, playerDebuffsIcon = 26 }
OLD_LOOK.targetDebuffsIcon = 26
local OLD_BARS = { globalbar = 5, resource = 20, souls = 8, necrosis = 8, bloodlust = 8, bow = 8, ammoStacks = 8 }
OLD_BARS.familiarLife, OLD_BARS.familiarPoints, OLD_BARS.castbar = 14, 14, 22

-- The sixth upgrade: each size the profile has not saved, which it drew at the old default, saved at that default.
local function keepSizes(store)
  local stored = store.get("appearance")
  -- An appearance saved without the window recolour switch reads it as on, so a new one saves it off as it read.
  local look = type(stored) == "table" and stored or { restyleWindows = false }
  for field, size in pairs(OLD_LOOK) do
    if type(look[field]) ~= "number" then
      look[field] = size
    end
  end
  store.set("appearance", look)
  local bars = tableOr(store.get(savedbars.KEY))
  for name, height in pairs(OLD_BARS) do
    local bar = tableOr(bars[name])
    if type(bar.height) ~= "number" then
      bar.height = height
    end
    bars[name] = bar
  end
  store.set(savedbars.KEY, bars)
end

-- The seventh upgrade: adrenaline's percent, which the profile drew at the HUD text size, keeps it now that it starts
-- at 12 pt. A size the player chose, or one saved before labels, stays.
local function keepAdrenalineText(store)
  local bars = tableOr(store.get(savedbars.KEY))
  local bar = tableOr(bars.resource)
  local labelSet = tableOr(bar.labels)
  local value = tableOr(labelSet.value)
  if value.size ~= nil or bar.textSize ~= nil then
    return
  end
  value.size = "hud"
  labelSet.value, bar.labels, bars.resource = value, labelSet, bar
  store.set(savedbars.KEY, bars)
end

-- The eighth upgrade: each bar that never saved whether the buff rows also show its buffs, which an earlier profile
-- drew them in, saves that they do.
local function keepBuffRow(store)
  local bars = savedgroups.load(store)
  local unset = {}
  for _, name in ipairs(bars.groupNames()) do
    local saved = store.get(savedgroups.PREFIX .. name)
    if type(saved) ~= "table" or type(saved.buffRow) ~= "boolean" then
      unset[#unset + 1] = name
    end
  end
  for _, name in ipairs(unset) do
    bars.setGroup(name, "buffRow", true)
  end
end

-- The ninth upgrade, on the look: each unit frame takes the width and height both shared, when the profile saved them.
local function splitFrames(store)
  local look = store.get("appearance")
  if type(look) ~= "table" or look.frameWidth == nil and look.frameHeight == nil then
    return
  end
  for _, side in ipairs({ "Width", "Height" }) do
    for _, frame in ipairs({ "player", "target" }) do
      look[frame .. side] = look[frame .. side] or look["frame" .. side]
    end
    look["frame" .. side] = nil
  end
  store.set("appearance", look)
end

-- The anchors an earlier profile drew with where the defaults have changed since, and its global cooldown's height.
local function oldAnchors()
  return {
    globalbar = { target = "rotation", side = "bottom", align = "center", gap = 2, offset = 0 },
    resource = { target = "globalbar", side = "bottom", align = "center", gap = 2, offset = 0 },
    party = { target = "player", side = "left", align = "top", gap = 24, offset = 0 },
  }
end
local OLD_GLOBAL_HEIGHT = 4
local OLD_PERCENT_SIZE = 12

-- Gives each element of old, { [name] = anchor }, that the profile neither anchored nor placed that anchor.
local function keepAnchors(store, old)
  local anchors, places = tableOr(store.get("anchors")), tableOr(store.get("layout"))
  for name, anchor in pairs(old) do
    if anchors[name] == nil and places[name] == nil then
      anchors[name] = anchor
    end
  end
  store.set("anchors", anchors)
end

-- The seventeenth upgrade: a profile that never saved its cooldown bars keeps the ones it started with, and one that
-- did, the sizes its built-in ones left out. Adrenaline keeps its own width, and the buff and debuff rows, the bars
-- added after Defensives and an ammo icon or text turned on their places.
local function keepStart(store, windowHeight, windowWidth)
  local saved = type(store.get(savedgroups.INDEX)) == "table"
  for name, old in pairs(STARTED_BARS) do
    if not saved or savedgroups.customNumber(name) == nil then
      local key = savedgroups.PREFIX .. name
      local bar = tableOr(store.get(key))
      if not saved then
        bar = { keys = split(STARTED_KEYS[name] or ""), styles = {} }
        for style, lists in pairs(STARTED_STYLES) do
          bar.styles[style] = split(lists[name] or "")
        end
      end
      for field, value in pairs(old) do
        if type(bar[field]) ~= type(value) then
          bar[field] = value
        end
      end
      store.set(key, bar)
    end
  end
  if not saved then
    store.set(savedgroups.INDEX, { names = { "custom1" } })
  end
  local bars = tableOr(store.get(savedbars.KEY))
  bars.resource = tableOr(bars.resource)
  if bars.resource.match == nil then
    bars.resource.match = false
  end
  store.set(savedbars.KEY, bars)
  keepAnchors(store, {
    upkeepBuffs = { target = "player", side = "bottom", align = "left", gap = 2, offset = 0 },
    playerDebuffs = { target = "player", side = "top", align = "left", gap = 4, offset = 0 },
    targetDebuffs = { target = "target", side = "top", align = "right", gap = 4, offset = 0 },
    custom2 = { target = "custom1", side = "bottom", align = "center", gap = 6, offset = 0 },
    custom3 = { target = "custom2", side = "bottom", align = "center", gap = 6, offset = 0 },
  })
  local anchors, places = tableOr(store.get("anchors")), tableOr(store.get("layout"))
  local ammo, major = tableOr(store.get(savedammo.KEY)), savedlayout.start(windowHeight, windowWidth).major
  for _, def in ipairs(savedammo.ELEMENTS) do
    local name = def.element
    if tableOr(ammo[def.id]).on == true and anchors[name] == nil and places[name] == nil then
      places[name] = { x = 145, y = major.y + AMMO_BELOW[def.id], anchorX = 0.5, anchorY = 1 }
      store.set("layout", places)
    end
  end
end

-- The ninth upgrade, after the rest: the elements with an old anchor keep it, and the global cooldown's height and
-- adrenaline's percent keep what the profile has not saved.
local function keepPlaces(store)
  keepAnchors(store, oldAnchors())
  local bars = tableOr(store.get(savedbars.KEY))
  local global, resource = tableOr(bars.globalbar), tableOr(bars.resource)
  local labelSet = tableOr(resource.labels)
  local value = tableOr(labelSet.value)
  if type(global.height) ~= "number" then
    global.height = OLD_GLOBAL_HEIGHT
  end
  if value.size == nil and resource.textSize == nil then
    value.size = OLD_PERCENT_SIZE
  end
  value.y = value.y or 0
  labelSet.value, resource.labels = value, labelSet
  bars.globalbar, bars.resource = global, resource
  store.set(savedbars.KEY, bars)
end

-- How a duo's and a party's cells drew before they started in one column with their tags left of them.
local OLD_PARTY = {
  duo = { w = 112, h = 46, fill = "rows", tagPlace = "in7", tagGrow = "row" },
  party = { w = 84, h = 40, fill = "rows", tagPlace = "in7", tagGrow = "row" },
}

-- The eleventh upgrade: a duo's and a party's cells keep each of those the profile has not saved.
local function keepParty(store)
  local saved = tableOr(store.get("party"))
  local tiers, grid = tableOr(saved.tiers), tableOr(saved.grid)
  for id, old in pairs(OLD_PARTY) do
    local tier = tableOr(tiers[id])
    for field, value in pairs(old) do
      if tier[field] == nil and grid[field] == nil then
        tier[field] = value
      end
    end
    tiers[id] = tier
  end
  saved.tiers = tiers
  store.set("party", saved)
end

-- How a large group's and a raid's cells started before the twelfth upgrade, a raid's with its name in the middle.
local OLD_GROUPS = {
  large = { w = 80, h = 38, columns = 4, rows = 4, fill = "rows", tagPlace = "in7", tagGrow = "row" },
  raid = { w = 66, h = 22, columns = 5, rows = 5, fill = "rows", tagPlace = "in4", tagGrow = "row" },
}

-- The twelfth upgrade, after the rest: a large group's or a raid's cells the profile changed in none of those take
-- their current start, and others keep each it has not saved. The tags in a line go with the way they grow.
local function renewGroups(store)
  local saved = tableOr(store.get("party"))
  local tiers, grid = tableOr(saved.tiers), tableOr(saved.grid)
  for id, old in pairs(OLD_GROUPS) do
    local tier = tableOr(tiers[id])
    local own, changed = {}, false
    for field, value in pairs(old) do
      own[field] = tier[field] or grid[field] or value
      changed = changed or own[field] ~= value
    end
    for field in pairs(old) do
      tier[field] = changed and own[field] or party.TIER_DEFAULTS[id][field]
    end
    if not changed then
      tier.tagLine = nil
    elseif id == "raid" then
      tier.labels = tableOr(tier.labels)
      tier.labels.name = tableOr(tier.labels.name)
      tier.labels.name.place = tier.labels.name.place or 2
    end
    tiers[id] = tier
  end
  saved.tiers = tiers
  store.set("party", saved)
end

-- The thirteenth upgrade: one tracker for the necromancy spirits joins the upkeep row, a solid border round a running
-- buff, which was the default, takes the running light, and a bar in the Bar style, whose time sat small at the bottom
-- left, has it in the middle.
local function renewBuffLook(store)
  local look = store.get("appearance")
  if type(look) == "table" and look.runBorder == "solid" then
    look.runBorder = nil
    store.set("appearance", look)
  end
  for _, name in ipairs(savedgroups.saved(store)) do
    local key = savedgroups.PREFIX .. name
    local bar = tableOr(store.get(key))
    local time = tableOr(tableOr(bar.labels).buff)
    if bar.buffStyle == "bar" and time.place == 7 then
      time.place = nil
      store.set(key, bar)
    end
  end
  savedauras.load(store).trackArmy()
end

-- The sixteenth upgrade: a stack bar saved showing with every style, which each started as, shows with its own alone.
local function ownStyles(store)
  local bars = tableOr(store.get(savedbars.KEY))
  for name, bar in pairs(bars) do
    local def = bardefs.BY_NAME[name]
    if def ~= nil and def.style ~= nil and type(bar) == "table" and type(bar.rule) == "table" then
      if showrules.read(bar.rule).styles == nil then
        bar.rule.styles = { [def.style] = true }
      end
    end
  end
  store.set(savedbars.KEY, bars)
end

-- The bar each stack bar hung under by default before they were a group.
local HUNG_UNDER = { souls = "resource" }
for i = 2, #bardefs.STACKS do
  HUNG_UNDER[bardefs.STACKS[i]] = bardefs.STACKS[i - 1]
end
-- How far from the bar it hangs from, across or down, a stack bar still counts as in the same column.
local COLUMN = 24

-- The sixteenth upgrade: the most stack bars that hang from one another, above or below, become the group, where the
-- first of them hung and in the order they showed. Any other stays out of it, and what hung from a bar in the group
-- hangs from the group.
local function groupStacks(store)
  local anchors, places = store.get("anchors"), tableOr(store.get("layout"))
  if type(anchors) ~= "table" then
    return
  end
  local held = {}
  for _, name in ipairs(bardefs.STACKS) do
    held[name] = anchors[name]
    if held[name] == nil and places[name] == nil then
      held[name] = { target = HUNG_UNDER[name], side = "bottom", align = "center", gap = 2, offset = 0 }
    end
  end
  -- The stack bar name hangs from in its column, or nil.
  local function over(name)
    local anchor = held[name]
    if type(anchor) ~= "table" or util.indexOf(bardefs.STACKS, anchor.target) == nil then
      return nil
    end
    local near = math.abs(tonumber(anchor.gap) or 0) <= COLUMN and math.abs(tonumber(anchor.offset) or 0) <= COLUMN
    return near and (anchor.side == "top" or anchor.side == "bottom") and anchor.target or nil
  end
  -- The bars that hang from first, itself among them, top to bottom, leaving out any already seen.
  local function column(first, seen)
    local names = { first }
    seen[first] = true
    for _, name in ipairs(bardefs.STACKS) do
      if over(name) == first and not seen[name] then
        local at = held[name].side == "top" and 0 or #names
        for i, each in ipairs(column(name, seen)) do
          table.insert(names, at + i, each)
        end
      end
    end
    return names
  end
  local group, root = {}, nil
  for _, name in ipairs(bardefs.STACKS) do
    local names = over(name) == nil and column(name, {}) or {}
    if #names > #group then
      group, root = names, name
    end
  end
  if root == nil then
    return
  end
  local alone = {}
  for _, name in ipairs(bardefs.STACKS) do
    alone[name] = util.indexOf(group, name) == nil or nil
  end
  store.set(savedstacks.KEY, { order = savedstacks.complete(group), alone = alone })
  anchors[bardefs.GROUP], places[bardefs.GROUP] = held[root], places[root]
  for _, name in ipairs(group) do
    anchors[name], places[name] = nil, nil
  end
  for _, anchor in pairs(anchors) do
    if type(anchor) == "table" and util.indexOf(group, anchor.target) ~= nil then
      anchor.target = bardefs.GROUP
    end
  end
  store.set("anchors", anchors)
  store.set("layout", places)
end

-- Whether store holds a profile's setting, which a profile new to RuneUI does not.
local function used(store)
  for _, key in ipairs(profiles.KEYS) do
    if store.get(key) ~= nil then
      return true
    end
  end
  return false
end

-- Marks the profile store writes to as having had every upgrade, as a profile written in the current layout of keys.
function savedupgrade.markCurrent(store)
  store.set(KEY, { version = VERSION })
end

-- Runs each upgrade the profile store reads has not had, in a game window windowHeight by windowWidth, nil when
-- unknown.
function savedupgrade.run(store, windowHeight, windowWidth)
  local version = tableOr(store.get(KEY)).version
  version = type(version) == "number" and math.floor(version) or 0
  if version >= VERSION then
    return
  end
  local earlier = used(store)
  if version < 6 and earlier then
    keepSizes(store)
  end
  if version < 7 and earlier then
    keepAdrenalineText(store)
  end
  if version < 9 then
    splitFrames(store)
  end
  if version < 1 then
    refreshLists(store)
  end
  if version < 2 then
    splitBars(store)
  end
  if version < 17 and earlier then
    keepStart(store, windowHeight, windowWidth)
  end
  if version < 3 then
    barupgrade.run(store, windowHeight, windowWidth)
  end
  if version < 4 then
    renameSpecial(store)
  end
  if version < 8 and earlier then
    keepBuffRow(store)
  end
  if version < 9 and earlier then
    keepPlaces(store)
  end
  if version < 10 and earlier then
    splitAmmo(store)
  end
  if version < 11 and earlier then
    keepParty(store)
  end
  if version < 12 and earlier then
    renewGroups(store)
  end
  if version < 13 and earlier then
    renewBuffLook(store)
  end
  if version < 16 and earlier then
    ownStyles(store)
    groupStacks(store)
  end
  savedupgrade.markCurrent(store)
end

return savedupgrade
