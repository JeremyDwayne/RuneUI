-- Brings a saved profile up to the current defaults, once per profile: takes abilities the game removed out of
-- the cooldown groups, gives a style whose lists were never changed the current src/presets lists, and moves
-- Bone Shield to the upkeep row. Choices a player made stay. Pure: reads and writes go through a store with
-- get(key) and set(key, table), so specs use a fake.
local presets = require("src/presets")

local savedupgrade = {}

-- The number of the latest upgrade, saved under KEY in each profile that has had it.
local VERSION = 1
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

-- Upgrades the profile store reads, unless it has been.
function savedupgrade.run(store)
  local version = tableOr(store.get(KEY)).version
  if type(version) == "number" and version >= VERSION then
    return
  end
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
  store.set(KEY, { version = VERSION })
end

return savedupgrade
