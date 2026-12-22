-- Brings a saved profile up to the current defaults and layout of keys, each upgrade once per profile. The first
-- takes abilities the game removed out of the cooldown groups, gives a style whose lists were never changed the
-- current src/presets lists, and moves Bone Shield to the upkeep row. The second gives each cooldown bar a key of its
-- own, leaving the old "cooldownGroups" value as it was. The third, src/barupgrade, splits the resource bar into its
-- bars. The fourth gives the special attack tile its own key, as Instability's became that special's own tile. The
-- fifth hangs what hung under Bloodlust under the ammo stacks bar, which hangs from the bow's bar under Bloodlust, so
-- the two new bars join the chain and take no room until they show. The sixth keeps the sizes an earlier profile drew
-- with, before the thinner defaults, and runs first, since the third places bars by their sizes. A profile that has
-- never saved anything is new and takes the new sizes. The seventh keeps adrenaline's percent at the HUD text size,
-- which it drew at before it started at 12 pt, and runs after the sixth. The eighth keeps each cooldown bar showing a
-- running buff in its buff row too, as an earlier profile did before bars started without it, and runs after the
-- rest. The ninth gives the player and target frames the one size both shared, and runs before the third, which reads
-- it. After the rest it keeps the global cooldown 4 px high between Rotation and adrenaline, where an earlier profile
-- drew it before it started 3 px high on top of adrenaline, adrenaline's percent at 12 pt on the bar's middle, and
-- the party grid beside the player frame. The tenth splits the ammo stacks bar into Deathspore's and Wen's. The
-- eleventh keeps a duo's and a party's cells the size they were, filling rows with their tags inside. The twelfth
-- gives a large group's and a raid's cells their current start where the player changed neither size, fill nor tags,
-- and runs last. The thirteenth files the one tracker for the necromancy spirits in the upkeep row, gives a solid
-- running buff border its running light and moves the time of a bar's Bar style to the icon's middle, where it draws
-- large. The fourteenth hangs what hung under Necrosis under Death Spark's bar, which takes no room until the Omni
-- guard is worn, and the fifteenth does the same with the bars of three more weapons. The sixteenth has a
-- stack bar that showed with every style show with its own. Choices a player made stay.
-- Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/bardefs")
local barupgrade = require("src/barupgrade")
local party = require("src/party")
local presets = require("src/presets")
local profiles = require("src/profiles")
local savedauras = require("src/savedauras")
local savedbars = require("src/savedbars")
local savedgroups = require("src/savedgroups")
local showrules = require("src/showrules")

local savedupgrade = {}

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 16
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
      major.styles[style] = without(presets.STYLES[style].major, elsewhere[style])
      rotation.styles[style] = without(presets.STYLES[style].rotation, elsewhere[style])
    end
  end
end

-- The first upgrade: abilities the game removed, the current starting lists and Bone Shield's row.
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

-- Puts what a profile anchored under the bar called over, but for the bars in except, under the bar called last, which
-- now follows it. Saved anchors only, since a profile with none takes the new defaults.
local function chain(store, over, last, except)
  local anchors = store.get("anchors")
  if type(anchors) ~= "table" then
    return
  end
  local moved = false
  for name, anchor in pairs(anchors) do
    local under = type(anchor) == "table" and anchor.target == over and anchor.side == "bottom"
    if under and not except[name] then
      anchor.target = last
      moved = true
    end
  end
  if moved then
    store.set("anchors", anchors)
  end
end

-- The fifth upgrade: what hung under Bloodlust goes under the ammo stacks bar, the last of the bars that follow it.
local function chainNewBars(store)
  chain(store, "bloodlust", "ammoStacks", { ice = true, bow = true, ammoStacks = true })
end

-- The tenth upgrade: the ammo stacks bar becomes Deathspore's and Wen's, which starts with its settings and hangs under
-- it. Both take the new default height, which their names fit, unless the player chose one.
local function splitAmmo(store)
  chain(store, "ammoStacks", "wenStacks", { wenStacks = true })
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

-- The ninth upgrade, after the rest: each element with an old anchor that the profile neither anchored nor placed
-- keeps it, and the global cooldown's height and adrenaline's percent keep what the profile has not saved.
local function keepPlaces(store)
  local anchors, places = tableOr(store.get("anchors")), tableOr(store.get("layout"))
  for name, anchor in pairs(oldAnchors()) do
    if anchors[name] == nil and places[name] == nil then
      anchors[name] = anchor
    end
  end
  store.set("anchors", anchors)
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

local UPGRADES = { refreshLists, splitBars, barupgrade.run, renameSpecial, chainNewBars }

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
  for i = math.max(0, version) + 1, #UPGRADES do
    UPGRADES[i](store, windowHeight, windowWidth)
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
  if version < 14 and earlier then
    chain(store, "necrosis", "sparks", { sparks = true })
  end
  if version < 15 and earlier then
    chain(store, "sparks", "reave", { reave = true })
    chain(store, "bloodlust", "ice", { ice = true })
    chain(store, "bow", "corruption", { corruption = true })
  end
  if version < 16 and earlier then
    ownStyles(store)
  end
  savedupgrade.markCurrent(store)
end

return savedupgrade
