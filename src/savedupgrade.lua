-- Brings a saved profile up to the current defaults and layout of keys, each upgrade once per profile. The first
-- takes abilities the game removed out of the cooldown groups, gives a style whose lists were never changed the
-- current src/presets lists, and moves Bone Shield to the upkeep row. The second gives each cooldown bar a key of
-- its own, leaving the old "cooldownGroups" value as it was. The third, src/barupgrade, splits the resource bar into
-- its bars. The fourth gives the special attack tile its own key, as Instability's became that special's own tile. The
-- fifth hangs what hung under Bloodlust under the ammo stacks bar, which hangs from the bow's bar under Bloodlust, so
-- the two new bars join the chain and take no room until they show. Choices a player made stay. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local barupgrade = require("src/barupgrade")
local presets = require("src/presets")
local savedgroups = require("src/savedgroups")

local savedupgrade = {}

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 5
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

-- The fifth upgrade: what a profile anchored under Bloodlust goes under the ammo stacks bar, the last of the two bars
-- that now follow it. Saved anchors only, since a profile with none takes the new defaults.
local function chainNewBars(store)
  local anchors = store.get("anchors")
  if type(anchors) ~= "table" then
    return
  end
  local moved = false
  for name, anchor in pairs(anchors) do
    local under = type(anchor) == "table" and anchor.target == "bloodlust" and anchor.side == "bottom"
    if under and name ~= "bow" and name ~= "ammoStacks" then
      anchor.target = "ammoStacks"
      moved = true
    end
  end
  if moved then
    store.set("anchors", anchors)
  end
end

local UPGRADES = { refreshLists, splitBars, barupgrade.run, renameSpecial, chainNewBars }

-- Runs each upgrade the profile store reads has not had, in a game window windowHeight by windowWidth, nil when
-- unknown.
function savedupgrade.run(store, windowHeight, windowWidth)
  local version = tableOr(store.get(KEY)).version
  version = type(version) == "number" and math.floor(version) or 0
  if version >= VERSION then
    return
  end
  for i = math.max(0, version) + 1, VERSION do
    UPGRADES[i](store, windowHeight, windowWidth)
  end
  store.set(KEY, { version = VERSION })
end

return savedupgrade
