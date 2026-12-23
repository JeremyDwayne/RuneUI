-- Brings a saved profile up to the current defaults and layout of keys, running each upgrade in STEPS once. A size,
-- place or list the profile never saved, which it drew at a default that has changed since, is saved as it drew.
-- Choices a player made stay. Pure: reads and writes go through a store with get(key) and set(key, table), so specs
-- use a fake.
local alerts = require("src/settings/alerts")
local aurarows = require("src/data/aurarows")
local bardefs = require("src/settings/bardefs")
local barupgrade = require("src/settings/barupgrade")
local fields = require("src/settings/fields")
local ids = require("src/data/ids")
local party = require("src/track/party")
local profiles = require("src/settings/profiles")
local savedauras = require("src/settings/savedauras")
local savedbars = require("src/settings/savedbars")
local savedammo = require("src/settings/savedammo")
local savedgroups = require("src/settings/savedgroups")
local savedlayout = require("src/settings/savedlayout")
local savedstacks = require("src/settings/savedstacks")
local showrules = require("src/track/showrules")
local styling = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local savedupgrade = {}

local tableOr = util.tableOr

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 24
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

-- The Major and Rotation lists refreshLists replaces with those in STARTED_STYLES, each joined by spaces.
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

-- The cooldown bars keepStart keeps, with their Major and Rotation lists by style and their shared lists, each list
-- joined by spaces.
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
-- How far under the Major bar's top keepStart keeps the ammo icon and text, by src/settings/savedammo ELEMENTS id.
local AMMO_BELOW = { icon = 96, text = 156 }

-- The keys of a list joined by spaces.
local function split(joined)
  local keys = {}
  for key in joined:gmatch("%S+") do
    keys[#keys + 1] = key
  end
  return keys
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

-- Takes abilities the game removed out of the cooldown bars, gives a style whose lists were never changed the ones
-- that replaced them, and moves Bone Shield to the upkeep row.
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

-- Gives each bar in "cooldownGroups" a key of its own, unless bars are saved that way already. The old value stays.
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

-- The special attack tile, saved under Instability's key, takes a key of its own, as Instability has its own tile.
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

-- The ammo stacks bar becomes Deathspore's and Wen's, which starts with its settings. Both take the default height,
-- which their names fit, unless the player chose one.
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

-- The sizes keepSizes keeps, from before the thinner defaults: the appearance fields', and each resource bar's
-- height.
local OLD_LOOK = { frameHeight = 45, combatBuffsIcon = 36, upkeepBuffsIcon = 26, playerDebuffsIcon = 26 }
OLD_LOOK.targetDebuffsIcon = 26
local OLD_BARS = { globalbar = 5, resource = 20, souls = 8, necrosis = 8, bloodlust = 8, bow = 8, ammoStacks = 8 }
OLD_BARS.familiarLife, OLD_BARS.familiarPoints, OLD_BARS.castbar = 14, 14, 22

-- The saved appearance, or a new one to save. One saved without the window recolour switch reads it as on, so a new one
-- has it off, as it read.
local function lookOf(store)
  local stored = store.get("appearance")
  return type(stored) == "table" and stored or { restyleWindows = false }
end

-- Saves each size the profile drew at an old default.
local function keepSizes(store)
  local look = lookOf(store)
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

-- The label setting of adrenaline's percent in bars, the saved resource bars, making each table it lacks.
local function percentLabel(bars)
  bars.resource = tableOr(bars.resource)
  bars.resource.labels = tableOr(bars.resource.labels)
  bars.resource.labels.value = tableOr(bars.resource.labels.value)
  return bars.resource.labels.value
end

-- Keeps adrenaline's percent at the HUD's text size, unless the profile saved a size for it.
local function keepAdrenalineText(store)
  local bars = tableOr(store.get(savedbars.KEY))
  local value = percentLabel(bars)
  if value.size == nil and bars.resource.textSize == nil then
    value.size = "hud"
    store.set(savedbars.KEY, bars)
  end
end

-- Keeps the buffs of each cooldown bar in the buff rows too, unless the bar saved whether they show there.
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

-- Each unit frame takes the width and height the two shared, when the profile saved them.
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

-- What keepPlaces keeps: the anchors a profile drew with, its global cooldown's height and its percent's size.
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

-- A profile that never saved its cooldown bars keeps the ones it started with, and one that did, the sizes its
-- built-in ones left out. Adrenaline keeps its own width, and the buff and debuff rows, the bars added after
-- Defensives and an ammo icon or text turned on their places.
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

-- Keeps the global cooldown between Rotation and adrenaline at its height, the party grid beside the player frame,
-- and adrenaline's percent on the bar's middle at its size.
local function keepPlaces(store)
  keepAnchors(store, oldAnchors())
  local bars = tableOr(store.get(savedbars.KEY))
  bars.globalbar = tableOr(bars.globalbar)
  if type(bars.globalbar.height) ~= "number" then
    bars.globalbar.height = OLD_GLOBAL_HEIGHT
  end
  local value = percentLabel(bars)
  if value.size == nil and bars.resource.textSize == nil then
    value.size = OLD_PERCENT_SIZE
  end
  value.y = value.y or 0
  store.set(savedbars.KEY, bars)
end

-- How a duo's and a party's cells drew before they started in one column with their tags left of them.
local OLD_PARTY = {
  duo = { w = 112, h = 46, fill = "rows", tagPlace = "in7", tagGrow = "row" },
  party = { w = 84, h = 40, fill = "rows", tagPlace = "in7", tagGrow = "row" },
}

-- A duo's and a party's cells keep each of those the profile has not saved.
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

-- How a large group's and a raid's cells drew before renewGroups, a raid's with its name in the middle.
local OLD_GROUPS = {
  large = { w = 80, h = 38, columns = 4, rows = 4, fill = "rows", tagPlace = "in7", tagGrow = "row" },
  raid = { w = 66, h = 22, columns = 5, rows = 5, fill = "rows", tagPlace = "in4", tagGrow = "row" },
}

-- How every size's grid filled, which joinGrow reads.
local START_FILL = "columns"

-- A large group's or a raid's cells the profile changed in none of those take their current start, and others keep
-- each it has not saved. The tags in a line go with the way they grow.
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
      tier[field] = changed and own[field] or party.TIER_DEFAULTS[id][field] or START_FILL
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

-- One tracker for the necromancy spirits joins the upkeep row, a solid border round a running buff, which was the
-- default, takes the running light, and a bar in the Bar style, whose time sat small at the bottom left, has it large
-- in the middle.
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

-- A stack bar saved showing with every style, which each started as, shows with its own alone.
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

-- The most stack bars that hang from one another, above or below, become the stack bars group, where the first of
-- them hung and in the order they showed. Any other stays out of it, and what hung from a bar in the group hangs from
-- the group.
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

-- The height keepBars keeps for the global cooldown and for each of these stack bars.
local THIN_GLOBAL, THIN_STACK = 3, 6
local THIN = { "souls", "necrosis", "sparks", "reave", "bloodlust", "ice", "bow", "corruption" }

-- Keeps the thinner global cooldown and stack bars, adrenaline as close to Rotation, and every bar but adrenaline at
-- adrenaline's width.
local function keepBars(store)
  local bars = tableOr(store.get(savedbars.KEY))
  local function keep(name, field, value)
    bars[name] = tableOr(bars[name])
    if bars[name][field] == nil then
      bars[name][field] = value
    end
  end
  for _, def in ipairs(bardefs.BARS) do
    if def.name ~= "resource" then
      keep(def.name, "match", true)
    end
  end
  keep("globalbar", "height", THIN_GLOBAL)
  for _, name in ipairs(THIN) do
    keep(name, "height", THIN_STACK)
  end
  store.set(savedbars.KEY, bars)
  keepAnchors(store, {
    resource = { target = "rotation", side = "bottom", align = "center", gap = 5, offset = 0 },
  })
end

-- Keeps the damage meter's rate per second, and each action bar showing on its own hover alone.
local function keepLook(store)
  local look = lookOf(store)
  look.meterRate = look.meterRate or "dps"
  look.hoverAllBars = look.hoverAllBars == true
  store.set("appearance", look)
end

-- The heights and places keepLowBars keeps.
local LOW_BARS = { castbar = 18, familiarLife = 12, familiarPoints = 12 }
local function lowAnchors()
  return {
    familiarLife = { target = "stacks", side = "bottom", align = "center", gap = 2, offset = 0 },
    castbar = { target = "familiarPoints", side = "bottom", align = "center", gap = 0, offset = 0 },
    custom3 = { target = "custom1", side = "bottom", align = "center", gap = 6, offset = 0 },
  }
end

-- Keeps the cast bar and the familiar's bars at their heights, with the familiar's between the stack bars and it.
local function keepLowBars(store)
  local bars = tableOr(store.get(savedbars.KEY))
  for name, height in pairs(LOW_BARS) do
    bars[name] = tableOr(bars[name])
    if type(bars[name].height) ~= "number" then
      bars[name].height = height
    end
  end
  store.set(savedbars.KEY, bars)
  keepAnchors(store, lowAnchors())
end

-- A cooldown bar's rows grew down or up, and its columns left or right, each centred on the bar's middle.
local CENTRED = { down = "centerdown", up = "centerup", right = "middleright", left = "middleleft" }

-- Names the centred way each cooldown bar grows, as a bar's lines can also start at one end.
local function centreBars(store)
  for _, name in ipairs(savedgroups.saved(store)) do
    local key = savedgroups.PREFIX .. name
    local bar = store.get(key)
    if type(bar) == "table" and CENTRED[bar.grow] then
      bar.grow = CENTRED[bar.grow]
      store.set(key, bar)
    end
  end
end

-- Whether a tier, or the grid every tier once shared, saves field as value.
local function grew(tier, grid, field, value)
  return (tier[field] or grid[field]) == value
end

-- Joins how each size of group filled its grid and the two directions it grew into the one way it grows.
local function joinGrow(store)
  local saved = store.get("party")
  if type(saved) ~= "table" then
    return
  end
  local tiers, grid = tableOr(saved.tiers), tableOr(saved.grid)
  for id in pairs(party.TIER_DEFAULTS) do
    local tier = tableOr(tiers[id])
    local across = grew(tier, grid, "growX", "left") and "left" or "right"
    local down = grew(tier, grid, "growY", "up") and "up" or "down"
    tier.grow = grew(tier, grid, "fill", "rows") and across .. down or down .. across
    tier.fill, tier.growX, tier.growY = nil, nil, nil
    tiers[id] = tier
  end
  saved.tiers, saved.grid = tiers, nil
  store.set("party", saved)
end

-- Where a cooldown icon's labels sat, with its charge and stack bars along the bottom, before its keybind took the
-- bottom left.
local TILE_PLACES = { keybind = 3, count = 7, name = 8, itemName = 8 }

-- Keeps every cooldown icon's labels where they sat, and its bars along the bottom, the labels an icon has of its own
-- among them.
local function keepTiles(store)
  if type(store.get(savedgroups.INDEX)) ~= "table" then
    savedgroups.load(store).setGroup("major", "indicators", "bottom")
  end
  for _, name in ipairs(savedgroups.saved(store)) do
    local key = savedgroups.PREFIX .. name
    local bar = tableOr(store.get(key))
    bar.indicators, bar.labels = "bottom", tableOr(bar.labels)
    for id, place in pairs(TILE_PLACES) do
      bar.labels[id] = tableOr(bar.labels[id])
      bar.labels[id].place = bar.labels[id].place or place
    end
    store.set(key, bar)
  end
  local index = tableOr(store.get(savedgroups.INDEX))
  index.icons = tableOr(index.icons)
  index.icons[ids.AMMO_KEY] = index.icons[ids.AMMO_KEY] or { labels = { itemName = { place = 2 } } }
  for _, art in pairs(index.icons) do
    for id, own in pairs(tableOr(tableOr(art).labels)) do
      if type(own) == "table" then
        own.place = own.place or TILE_PLACES[id]
      end
    end
  end
  store.set(savedgroups.INDEX, index)
end

-- Keeps the square borders a profile saved before rounded ones drew with, on its unit frames too.
local function keepSquare(store)
  local look = lookOf(store)
  look.hudBorder = "square"
  if look.border == "runeui" then
    look.border = "hud"
  end
  store.set("appearance", look)
end

-- The colours a debuff's border was picked from besides orange, how wide the profiles a player starts from saved their
-- debuff bars, as wide as their unit frames, and the frame each row hangs from.
local DEBUFF_EDGES = { yellow = 0xffea00, white = 0xffffff, blue = 0x3a8dde }
local STARTED_WIDTH = 220
local DEBUFF_FRAMES = { playerDebuffs = "player", targetDebuffs = "target" }

-- Keeps the colour of a profile's debuff borders, now a border of each debuff row, the size of the debuffs on the
-- target's nameplate, whether the game's debuff bar shows, which had one setting with its buff bar, and the width of
-- debuff bars that the player chose or hung from something other than their unit frame.
local function keepDebuffs(store)
  local look, timers, anchors = lookOf(store), tableOr(store.get("auraTimers")), tableOr(store.get("anchors"))
  look.hideDebuffBars, look.targetPlateIcon = look.hideBuffBars, look.targetDebuffsIcon
  local edge = DEBUFF_EDGES[look.debuffEdge]
  look.debuffEdge = nil
  store.set("appearance", look)
  for row, frame in pairs(DEBUFF_FRAMES) do
    local bars, anchor = tableOr(timers[row]), anchors[row]
    bars.border = bars.border or edge
    local chosen = bars.width ~= nil and bars.width ~= STARTED_WIDTH
    if bars.show == "bars" and (chosen or anchor and tableOr(anchor).target ~= frame) then
      bars.match = false
    end
    timers[row] = bars
  end
  store.set("auraTimers", timers)
end

-- The ammo icon's border, which was a shape or the HUD's, becomes a border as an icon of a cooldown bar has.
local function ownAmmoBorder(store)
  local ammo = tableOr(store.get(savedammo.KEY))
  if ammo.icon ~= nil then
    ammo.icon = tableOr(ammo.icon)
    ammo.icon.border = tileborder.HUD[ammo.icon.border]
    store.set(savedammo.KEY, ammo)
  end
end

-- Keeps how a profile's icons said a buff or debuff was missing or running out. The Style page turned a border in the
-- running buff highlight's colour on for every icon, timer bars' only for what was kept up, and a flash on for the
-- icons of what was kept up, not timer bars, and each cooldown bar could leave out both.
local function ownAlerts(store)
  local look, timers, groups = lookOf(store), tableOr(store.get("auraTimers")), tableOr(store.get("buffGroups"))
  local border = nil
  if look.upkeepBorder == false then
    look.alertBorder = alerts.OFF.alertBorder
  else
    local default = alerts.DEFAULTS.alertBorder
    local rgb = fields.rgb(styling.colourRgb(look.runColour, default.colour)) or default.colour
    border = tileborder.new(rgb, default.width, false)
    look.alertBorder = border ~= default and border or nil
  end
  -- bars as a row or group has them, kept while it can hold what is kept up and others while it can hold the rest.
  local function mark(bars, kept, others)
    bars = tableOr(bars)
    local asBars = bars.show == "bars"
    bars.alertBorder = others and not asBars and border or nil
    bars.alertFlash = kept and asBars and alerts.OFF.alertFlash or nil
    return bars
  end
  for _, row in ipairs(aurarows) do
    timers[row.name] = mark(timers[row.name], row.kept, not row.kept)
  end
  for _, group in ipairs(groups) do
    if type(group) == "table" then
      group.timers = mark(group.timers, true, true)
    end
  end
  store.set("auraTimers", timers)
  store.set("buffGroups", groups)
  look.alertFlash = look.endFlash == false and alerts.OFF.alertFlash or nil
  look.upkeepBorder, look.endFlash = nil, nil
  store.set("appearance", look)
  for _, name in ipairs(savedgroups.saved(store)) do
    local bar = tableOr(store.get(savedgroups.PREFIX .. name))
    if bar.warn == false then
      bar.timers = tableOr(bar.timers)
      bar.timers.alertBorder, bar.timers.alertFlash = alerts.OFF.alertBorder, alerts.OFF.alertFlash
      bar.warn = nil
      store.set(savedgroups.PREFIX .. name, bar)
    end
  end
end

-- Every upgrade in the order they run, each on a profile whose saved version is below its to, and on one that never
-- saved anything only when marked new. The sizes and lists a profile drew with are saved before
-- src/settings/barupgrade, which places bars by them.
local STEPS = {
  { to = 6, run = keepSizes },
  { to = 7, run = keepAdrenalineText },
  { to = 9, run = splitFrames, new = true },
  { to = 1, run = refreshLists, new = true },
  { to = 2, run = splitBars, new = true },
  { to = 17, run = keepStart },
  { to = 20, run = centreBars },
  { to = 20, run = keepTiles },
  { to = 3, run = barupgrade.run, new = true },
  { to = 4, run = renameSpecial, new = true },
  { to = 8, run = keepBuffRow },
  { to = 9, run = keepPlaces },
  { to = 10, run = splitAmmo },
  { to = 11, run = keepParty },
  { to = 12, run = renewGroups },
  { to = 13, run = renewBuffLook },
  { to = 16, run = ownStyles },
  { to = 16, run = groupStacks },
  { to = 18, run = keepBars },
  { to = 18, run = keepLook },
  { to = 19, run = keepLowBars },
  { to = 20, run = joinGrow },
  { to = 21, run = keepSquare },
  { to = 22, run = keepDebuffs },
  { to = 23, run = ownAmmoBorder },
  { to = 24, run = ownAlerts },
}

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
  for _, step in ipairs(STEPS) do
    if version < step.to and (earlier or step.new) then
      step.run(store, windowHeight, windowWidth)
    end
  end
  savedupgrade.markCurrent(store)
end

return savedupgrade
