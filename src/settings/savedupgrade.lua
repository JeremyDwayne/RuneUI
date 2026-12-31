-- Brings a saved profile up to the current defaults and layout of keys, running each upgrade in STEPS once. A size,
-- place or list the profile never saved, which it drew at a default that has changed since, is saved as it drew.
-- Choices a player made stay. Pure: reads and writes go through a store with get(key) and set(key, table), so specs
-- use a fake.
local alerts = require("src/settings/alerts")
local bardefs = require("src/settings/bardefs")
local barupgrade = require("src/settings/barupgrade")
local buffrows = require("src/data/buffrows")
local fields = require("src/settings/fields")
local ids = require("src/data/ids")
local party = require("src/track/party")
local profiles = require("src/settings/profiles")
local savedammo = require("src/settings/savedammo")
local savedbuffs = require("src/settings/savedbuffs")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedlayout = require("src/settings/savedlayout")
local savedresourcebars = require("src/settings/savedresourcebars")
local savedstacks = require("src/settings/savedstacks")
local showrules = require("src/track/showrules")
local sprites = require("src/data/gameids").Sprite
local styling = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local savedupgrade = {}

local tableOr = util.tableOr
local GROUP = bardefs.GROUP

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 30
local KEY = "upgraded"
local BONE_SHIELD = tostring(sprites.BUFF_ICON_NECROMANCY_BONE_SHIELD)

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
  local categories = store.get("auras")
  if type(categories) == "table" and categories[BONE_SHIELD] == "combat" then
    categories[BONE_SHIELD] = "upkeep"
    store.set("auras", categories)
  end
end

-- Gives each bar in "cooldownGroups" a key of its own, unless bars are saved that way already. The old value stays.
local function splitBars(store)
  local saved = tableOr(store.get("cooldownGroups")).groups
  if type(saved) ~= "table" or type(store.get(savedcooldownbars.INDEX)) == "table" then
    return
  end
  local added = {}
  for name, group in pairs(saved) do
    if type(group) == "table" then
      local number = savedcooldownbars.customNumber(name)
      if number ~= nil then
        added[#added + 1] = name
      end
      store.set(savedcooldownbars.PREFIX .. name, group)
    end
  end
  table.sort(added, function(a, b)
    return savedcooldownbars.customNumber(a) < savedcooldownbars.customNumber(b)
  end)
  store.set(savedcooldownbars.INDEX, { names = added })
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
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local group = store.get(savedcooldownbars.PREFIX .. name)
    if type(group) == "table" then
      renamed(group.keys)
      for _, list in pairs(tableOr(group.styles)) do
        renamed(list)
      end
      store.set(savedcooldownbars.PREFIX .. name, group)
    end
  end
end

-- The ammo stacks bar becomes Deathspore's and Wen's, which starts with its settings. Both take the default height,
-- which their names fit, unless the player chose one.
local function splitAmmo(store)
  local bars = tableOr(store.get(savedresourcebars.KEY))
  local spore = bars.ammoStacks
  if type(spore) ~= "table" then
    return
  end
  if spore.height == 6 or spore.height == 8 then
    spore.height = nil
  end
  bars.wenStacks = util.copy(spore)
  store.set(savedresourcebars.KEY, bars)
end

-- The saved appearance, or a new one to save. One saved without the window recolour switch reads it as on, so a new one
-- has it off, as it read.
local function lookOf(store)
  local stored = store.get("appearance")
  return type(stored) == "table" and stored or { restyleWindows = false }
end

-- Gives saved, a stored table, each field of old it has none of, or where old's is a number, no number. Returns saved.
local function keep(saved, old)
  for field, value in pairs(old) do
    local held = saved[field]
    if held == nil or type(value) == "number" and type(held) ~= "number" then
      saved[field] = value
    end
  end
  return saved
end

-- Gives each resource bar of old, { [name] = fields }, those of its fields the profile has not saved.
local function keepBarFields(store, old)
  local bars = tableOr(store.get(savedresourcebars.KEY))
  for name, own in pairs(old) do
    bars[name] = keep(tableOr(bars[name]), own)
  end
  store.set(savedresourcebars.KEY, bars)
end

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

-- Saves each size the profile drew at, from before the thinner defaults.
local function keepSizes(store)
  local look = { frameHeight = 45, combatBuffsIcon = 36, upkeepBuffsIcon = 26 }
  look.playerDebuffsIcon, look.targetDebuffsIcon = 26, 26
  store.set("appearance", keep(lookOf(store), look))
  keepBarFields(store, {
    globalbar = { height = 5 },
    resource = { height = 20 },
    souls = { height = 8 },
    necrosis = { height = 8 },
    bloodlust = { height = 8 },
    bow = { height = 8 },
    ammoStacks = { height = 8 },
    familiarLife = { height = 14 },
    familiarPoints = { height = 14 },
    castbar = { height = 22 },
  })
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
  local bars = tableOr(store.get(savedresourcebars.KEY))
  local value = percentLabel(bars)
  if value.size == nil and bars.resource.textSize == nil then
    value.size = "hud"
    store.set(savedresourcebars.KEY, bars)
  end
end

-- Keeps the buffs of each cooldown bar in the buff rows too, unless the bar saved whether they show there. Every
-- profile has saved its bars by now, as keepStart does.
local function keepBuffRow(store)
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local key = savedcooldownbars.PREFIX .. name
    local bar = tableOr(store.get(key))
    if type(bar.buffRow) ~= "boolean" then
      bar.buffRow = true
      store.set(key, bar)
    end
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

-- A profile that never saved its cooldown bars keeps the ones it started with, and one that did, the sizes its
-- built-in ones left out. Adrenaline keeps its own width, and the buff and debuff rows, the bars added after
-- Defensives and an ammo icon or text turned on their places.
local function keepStart(store, windowHeight, windowWidth)
  local saved = type(store.get(savedcooldownbars.INDEX)) == "table"
  for name, old in pairs(STARTED_BARS) do
    if not saved or savedcooldownbars.customNumber(name) == nil then
      local key = savedcooldownbars.PREFIX .. name
      local bar = tableOr(store.get(key))
      if not saved then
        bar = { keys = split(STARTED_KEYS[name] or ""), styles = {} }
        for style, lists in pairs(STARTED_STYLES) do
          bar.styles[style] = split(lists[name] or "")
        end
      end
      store.set(key, keep(bar, old))
    end
  end
  if not saved then
    store.set(savedcooldownbars.INDEX, { names = { "custom1" } })
  end
  keepBarFields(store, { resource = { match = false } })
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
  keepAnchors(store, {
    globalbar = { target = "rotation", side = "bottom", align = "center", gap = 2, offset = 0 },
    resource = { target = "globalbar", side = "bottom", align = "center", gap = 2, offset = 0 },
    party = { target = "player", side = "left", align = "top", gap = 24, offset = 0 },
  })
  keepBarFields(store, { globalbar = { height = 4 } })
  local bars = tableOr(store.get(savedresourcebars.KEY))
  local value = percentLabel(bars)
  if value.size == nil and bars.resource.textSize == nil then
    value.size = 12
  end
  value.y = value.y or 0
  store.set(savedresourcebars.KEY, bars)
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
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local key = savedcooldownbars.PREFIX .. name
    local bar = tableOr(store.get(key))
    local time = tableOr(tableOr(bar.labels).buff)
    if bar.buffStyle == "bar" and time.place == 7 then
      time.place = nil
      store.set(key, bar)
    end
  end
  savedbuffs.load(store).trackArmy()
end

-- A stack bar saved showing with every style, which each started as, shows with its own alone.
local function ownStyles(store)
  local bars = tableOr(store.get(savedresourcebars.KEY))
  for name, bar in pairs(bars) do
    local def = bardefs.BY_NAME[name]
    if def ~= nil and def.style ~= nil and type(bar) == "table" and type(bar.rule) == "table" then
      if showrules.read(bar.rule).styles == nil then
        bar.rule.styles = { [def.style] = true }
      end
    end
  end
  store.set(savedresourcebars.KEY, bars)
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
  anchors[GROUP], places[GROUP] = held[root], places[root]
  for _, name in ipairs(group) do
    anchors[name], places[name] = nil, nil
  end
  for _, anchor in pairs(anchors) do
    if type(anchor) == "table" and util.indexOf(group, anchor.target) ~= nil then
      anchor.target = GROUP
    end
  end
  store.set("anchors", anchors)
  store.set("layout", places)
end

-- Keeps the thinner global cooldown and stack bars, adrenaline as close to Rotation, and every bar but adrenaline at
-- adrenaline's width.
local function keepBars(store)
  local old = {}
  for _, def in ipairs(bardefs.BARS) do
    old[def.name] = def.name ~= "resource" and { match = true } or nil
  end
  old.globalbar.height = 3
  for _, name in ipairs({ "souls", "necrosis", "sparks", "reave", "bloodlust", "ice", "bow", "corruption" }) do
    old[name].height = 6
  end
  keepBarFields(store, old)
  keepAnchors(store, {
    resource = { target = "rotation", side = "bottom", align = "center", gap = 5, offset = 0 },
  })
end

-- Keeps the damage meter's rate per second, and each action bar showing on its own hover alone.
local function keepLook(store)
  store.set("appearance", keep(lookOf(store), { meterRate = "dps", hoverAllBars = false }))
end

-- Keeps the cast bar and the familiar's bars at their heights, with the familiar's between the stack bars and it.
local function keepLowBars(store)
  keepBarFields(store, {
    castbar = { height = 18 },
    familiarLife = { height = 12 },
    familiarPoints = { height = 12 },
  })
  keepAnchors(store, {
    familiarLife = { target = "stacks", side = "bottom", align = "center", gap = 2, offset = 0 },
    castbar = { target = "familiarPoints", side = "bottom", align = "center", gap = 0, offset = 0 },
    custom3 = { target = "custom1", side = "bottom", align = "center", gap = 6, offset = 0 },
  })
end

-- A cooldown bar's rows grew down or up, and its columns left or right, each centred on the bar's middle.
local CENTRED = { down = "centerdown", up = "centerup", right = "middleright", left = "middleleft" }

-- Names the centred way each cooldown bar grows, as a bar's lines can also start at one end.
local function centreBars(store)
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local key = savedcooldownbars.PREFIX .. name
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
  if type(store.get(savedcooldownbars.INDEX)) ~= "table" then
    savedcooldownbars.load(store).setCooldownBar("major", "indicators", "bottom")
  end
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local key = savedcooldownbars.PREFIX .. name
    local bar = tableOr(store.get(key))
    bar.indicators, bar.labels = "bottom", tableOr(bar.labels)
    for id, place in pairs(TILE_PLACES) do
      bar.labels[id] = tableOr(bar.labels[id])
      bar.labels[id].place = bar.labels[id].place or place
    end
    store.set(key, bar)
  end
  local index = tableOr(store.get(savedcooldownbars.INDEX))
  index.icons = tableOr(index.icons)
  index.icons[ids.AMMO_KEY] = index.icons[ids.AMMO_KEY] or { labels = { itemName = { place = 2 } } }
  for _, art in pairs(index.icons) do
    for id, own in pairs(tableOr(tableOr(art).labels)) do
      if type(own) == "table" then
        own.place = own.place or TILE_PLACES[id]
      end
    end
  end
  store.set(savedcooldownbars.INDEX, index)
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

-- Keeps how a profile's icons said a buff or debuff was missing or running out. Global settings turned a border in the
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
  for _, row in ipairs(buffrows) do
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
  for _, name in ipairs(savedcooldownbars.names(store)) do
    local bar = tableOr(store.get(savedcooldownbars.PREFIX .. name))
    if bar.warn == false then
      bar.timers = tableOr(bar.timers)
      bar.timers.alertBorder, bar.timers.alertFlash = alerts.OFF.alertBorder, alerts.OFF.alertFlash
      bar.warn = nil
      store.set(savedcooldownbars.PREFIX .. name, bar)
    end
  end
end

-- Each cooldown bar gets what all of them shared: its icons' background and border, which the ammo icon followed too,
-- and the global cooldown's wipe. A bar that never showed is off, and shows always once it is on.
local function ownCooldowns(store)
  local look, index, old = lookOf(store), tableOr(store.get(savedcooldownbars.INDEX)), {}
  for _, name in ipairs(savedcooldownbars.names(store)) do
    old[name] = tableOr(store.get(savedcooldownbars.PREFIX .. name))
  end
  -- What every icon shared for field, unless held is one of its own.
  local function shared(field, held)
    return (held == nil or held == "all") and index[field] or held
  end
  local bars = savedcooldownbars.load(store)
  for _, name in ipairs(bars.cooldownBarNames()) do
    local bar = tableOr(old[name])
    bars.setCooldownBar(name, "on", tableOr(bar.rule).show ~= "never")
    bars.setCooldownBar(name, "swipe", look.globalSwipe)
    bars.setCooldownBar(name, "swipeOpacity", look.swipeOpacity)
    bars.setCooldownBar(name, "background", shared("background", bar.background))
    bars.setCooldownBar(name, "border", shared("border", bar.border))
  end
  local ammo = tableOr(store.get(savedammo.KEY))
  local icon = tableOr(ammo.icon)
  icon.background, icon.border = shared("background", icon.background), shared("border", icon.border)
  -- Its name and its stacks each had two ways to be off, of which the label's own stays. Blocks took no notice of it.
  icon.labels = tableOr(icon.labels)
  for id, off in pairs({ name = "none", stacks = "off" }) do
    if icon[id] == off or icon[id] == "blocks" then
      icon.labels[id] = tableOr(icon.labels[id])
      icon.labels[id].on = icon[id] == "blocks"
      icon[id] = icon[id] == "blocks" and "blocks" or nil
    end
  end
  ammo.icon = icon
  store.set(savedammo.KEY, ammo)
  look.globalSwipe, look.swipeOpacity = nil, nil
  store.set("appearance", look)
end

-- Each unit frame gets the border and lifepoints text both shared, the percent first being a format of its own, and
-- each kind of name over a head the font, size and outline all shared. The target's nameplate keeps the HUD's.
local function ownFrames(store)
  local look = lookOf(store)
  for _, frame in ipairs({ "player", "target" }) do
    look[frame .. "Border"], look[frame .. "Lifepoints"] = look.border, look.lifepoints
    if look[frame .. "PercentFirst"] == true and (look.lifepoints or "short") == "short" then
      look[frame .. "Lifepoints"] = "percentFirst"
    end
    look[frame .. "PercentFirst"] = nil
  end
  for _, kind in ipairs({ "player", "enemy" }) do
    look[kind .. "PlateFont"], look[kind .. "PlateEdge"] = look.plateFont, look.plateEdge
    look[kind .. "PlateTextSize"] = look.plateTextSize
  end
  look.targetPlateFont, look.targetPlateEdge = look.font, look.edge
  look.targetPlateTextSize = styling.ROLES.body + (math.tointeger(look.textStep) or 0)
  look.border, look.lifepoints, look.plateFont, look.plateEdge, look.plateTextSize = nil, nil, nil, nil, nil
  store.set("appearance", look)
end

-- Each bar of buffs and debuffs gets the bar under its icons that all of them shared, and Upkeep and the player's own
-- whether they show what is missing.
local function ownBuffBars(store)
  local look, timers, groups = lookOf(store), tableOr(store.get("auraTimers")), tableOr(store.get("buffGroups"))
  local function own(record)
    record = tableOr(record)
    record.iconBar = look.auraBars
    record.shown = look.missingBuffs == false and "active" or nil
    return record
  end
  for _, row in ipairs(buffrows) do
    timers[row.name] = own(timers[row.name])
  end
  for _, group in ipairs(groups) do
    group = tableOr(group)
    group.timers = own(group.timers)
  end
  store.set("auraTimers", timers)
  store.set("buffGroups", groups)
  look.auraBars = nil
  store.set("appearance", look)
end

-- Whether a buff that was kept up would show its tile while missing.
local function keepsBuffs(store)
  return next(tableOr(store.get("keepUp"))) ~= nil or #tableOr(tableOr(store.get("missingBuffs")).families) > 0
end

-- Turning a module off hides all its parts, some of which showed on their own before: the ammo with no cooldown bars,
-- the cast bar with no other resource bars, and the debuffs or what is missing with no buffs. A profile that had one of
-- those keeps it, with the module on and its other parts off.
local function gateParts(store)
  local look = lookOf(store)
  local ammo, bars = tableOr(store.get(savedammo.KEY)), tableOr(store.get(savedresourcebars.KEY))
  if look.cooldownBars == false and (tableOr(ammo.icon).on == true or tableOr(ammo.text).on == true) then
    look.cooldownBars = true
    local cooldownBars = savedcooldownbars.load(store)
    for _, name in ipairs(cooldownBars.cooldownBarNames()) do
      cooldownBars.setCooldownBar(name, "on", false)
    end
  end
  if look.resourceBars == false and tableOr(bars.castbar).on ~= false then
    look.resourceBars = true
    for _, def in ipairs(bardefs.BARS) do
      if def.kind ~= "cast" then
        bars[def.name] = tableOr(bars[def.name])
        bars[def.name].on = false
      end
    end
    store.set(savedresourcebars.KEY, bars)
  end
  local missing = look.missingBuffs ~= false and keepsBuffs(store)
  if look.buffRows == false and (look.playerDebuffs ~= false or look.targetDebuffs ~= false or missing) then
    look.buffRows, look.combatBuffs, look.upkeepBuffs = true, false, missing
    if missing then
      local timers = tableOr(store.get("auraTimers"))
      timers.upkeepBuffs.shown = "missing"
      store.set("auraTimers", timers)
    end
    local groups = tableOr(store.get("buffGroups"))
    for _, group in ipairs(groups) do
      tableOr(group).on = false
    end
    store.set("buffGroups", groups)
  end
  look.missingBuffs = nil
  store.set("appearance", look)
end

-- Each place, saved until now from the window's bottom middle, is saved from the edge it is near.
local function keepEdges(store, windowHeight, windowWidth)
  local function toEdges(owner, field)
    owner[field] = savedlayout.toEdge(owner[field], windowHeight, windowWidth)
  end
  local places, stacks = tableOr(store.get("layout")), store.get("stackPlaces")
  for name in pairs(places) do
    toEdges(places, name)
  end
  store.set("layout", places)
  if type(stacks) == "table" then
    for _, place in pairs(tableOr(stacks.styles)) do
      toEdges(tableOr(place), "position")
    end
    store.set("stackPlaces", stacks)
  end
end

-- A window with an opacity of its own, saved until now as that number, has it as the one setting of its own style.
local function styleWindows(store)
  local windows = tableOr(store.get("windows"))
  for name, opacity in pairs(windows) do
    windows[name] = type(opacity) == "number" and { windowOpacity = opacity } or nil
  end
  store.set("windows", windows)
end

-- What the width of each resource bar and row of timer bars followed, saved until now with the bar's own settings, goes
-- with the anchors. It was that of what the bar was anchored over or under, or for a resource bar beside another that
-- of adrenaline, and now is that of what it is anchored to on any side. A bar in a stack bars group with a place for
-- each combat style is beside another where the group is in any of them. What hangs from the group still follows what
-- the group's home is over or under, or else adrenaline.
local function joinMatches(store, windowHeight, windowWidth)
  local matches, bars = tableOr(store.get("matches")), tableOr(store.get(savedresourcebars.KEY))
  local layout, stacks = savedlayout.load(store, windowHeight, windowWidth), savedstacks.load(store)
  local anchors, homes = layout.anchors(), layout.homes()
  local places = tableOr(store.get("stackPlaces"))
  places = places.perStyle == true and tableOr(places.styles) or {}
  local function isSide(anchor)
    local side = tableOr(anchor).side
    return side == "left" or side == "right"
  end
  -- What at's width came from: for what hangs from the group, what the group's home hangs from.
  local function anchorOf(at)
    local anchor = anchors[at]
    return anchor and anchor.target == GROUP and not anchor.follow and homes[GROUP] or anchor
  end
  local function isBeside(name)
    local at = stacks.placedAs(name)
    local beside = isSide(anchors[at]) and anchors[at] == anchorOf(at)
    for _, place in pairs(at == GROUP and places or {}) do
      beside = beside or isSide(tableOr(place).anchor)
    end
    return beside
  end
  -- Whether name is beside a part and adrenaline over or under it, itself or through other bars, none with a width of
  -- its own. Both had name's own width then.
  local function holdsAdrenaline(name)
    if not isBeside(name) and not isSide(anchorOf(stacks.placedAs(name))) then
      return false
    end
    local at, seen = "resource", {}
    while at ~= nil and not seen[at] and (bardefs.BY_NAME[at] or at == GROUP) do
      if tableOr(bars[at]).match == false then
        return false
      end
      seen[at] = true
      local anchor = anchorOf(at)
      at = anchor and not isSide(anchor) and stacks.placedAs(anchor.target) or nil
      if at == stacks.placedAs(name) then
        return true
      end
    end
    return false
  end
  for _, def in ipairs(bardefs.BARS) do
    local name, match = def.name, tableOr(bars[def.name]).match
    local own = name == "resource" and isBeside(name) or match ~= true and holdsAdrenaline(name)
    if match == false or own then
      matches[name] = false
    elseif match == true or isBeside(name) then
      matches[name] = "resource"
    end
  end
  local function follow(name, timers)
    timers = tableOr(timers)
    if DEBUFF_FRAMES[name] and (timers.match == false or isBeside(name)) then
      matches[name] = false
    elseif timers.show == "bars" and timers.match == true and not isBeside(name) then
      matches[name] = "anchor"
    end
  end
  local rows = tableOr(store.get("auraTimers"))
  for _, row in ipairs(buffrows) do
    follow(row.name, rows[row.name])
  end
  for _, group in ipairs(tableOr(store.get("buffGroups"))) do
    group = tableOr(group)
    follow("buffs" .. tostring(group.id), group.timers)
  end
  store.set("matches", matches)
end

-- The debuffs on the target's nameplate, which drew by the settings of the Target debuffs bar until now, get those as
-- their own. The text size of a bar saved before each of its texts had settings goes for its time and its stacks.
local function ownPlateIcons(store)
  local look, bar = lookOf(store), tableOr(tableOr(store.get("auraTimers")).targetDebuffs)
  look.targetPlateIconBackground, look.targetPlateIconBorder = bar.background, bar.border
  look.targetPlateIconAlertBorder, look.targetPlateIconAlertFlash = bar.alertBorder, bar.alertFlash
  look.targetPlateIconBar = bar.iconBar
  local texts, older = tableOr(look.labels), { size = look.targetDebuffsText }
  texts.targetPlateTime = texts.targetDebuffsTime or older
  texts.targetPlateStacks = texts.targetDebuffsStacks or older
  texts.targetPlateName = texts.targetDebuffsName
  look.labels = texts
  store.set("appearance", look)
end

-- The target's nameplate, which drew in the colours of the target's frame until now, gets those as its own.
local function ownPlateColours(store)
  local look = lookOf(store)
  look.targetPlateColour, look.targetPlateHealthColour = look.targetColour, look.targetHealthColour
  store.set("appearance", look)
end

-- Every upgrade in the order they run, each on a profile whose saved version is below its to. The first eight save
-- what a profile drew at, by which src/settings/barupgrade then places its bars, so they run ahead of their numbers.
-- The rest run in the order of theirs.
local STEPS = {
  { to = 6, run = keepSizes },
  { to = 7, run = keepAdrenalineText },
  { to = 9, run = splitFrames },
  { to = 1, run = refreshLists },
  { to = 2, run = splitBars },
  { to = 17, run = keepStart },
  { to = 20, run = centreBars },
  { to = 20, run = keepTiles },
  { to = 3, run = barupgrade.run },
  { to = 4, run = renameSpecial },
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
  { to = 25, run = ownCooldowns },
  { to = 25, run = ownFrames },
  { to = 25, run = ownBuffBars },
  { to = 25, run = gateParts },
  { to = 26, run = keepEdges },
  { to = 27, run = styleWindows },
  { to = 28, run = joinMatches },
  { to = 29, run = ownPlateIcons },
  { to = 30, run = ownPlateColours },
}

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
  -- A profile that saved nothing has nothing to upgrade.
  for _, step in ipairs(profiles.used(store) and STEPS or {}) do
    if version < step.to then
      step.run(store, windowHeight, windowWidth)
    end
  end
  savedupgrade.markCurrent(store)
end

return savedupgrade
