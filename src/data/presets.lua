-- Preset cooldown bar lists: what each style's Major and Rotation bars, the shared Utility bar and a new install's
-- Defensives and Conjures bars start with, and each preset ability's name and icon so its tile draws before the
-- ability first fires. Pure data.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

local presets = {}

-- { [key] = { name, icon, forms } } for every preset key. The icon is the ability struct's sprite, which the
-- action bars also show, so a preset tile picks up its keybind before the ability fires. forms, when present,
-- lists { name, icon, struct } for each form the ability's bar slot can show, its own first, without a struct:
-- upgrades such as Greater Sunshine and recast stages, which share the ability's cooldown. struct names the one that
-- describes the form, without its COMBATV2_ABILITY_ start.
presets.INFO = {}

-- Keys from { key, name, icon, { { name, icon, struct } } } entries, the last listing other forms, recording each
-- entry in INFO.
local function list(entries)
  local keys = {}
  for _, entry in ipairs(entries) do
    local info = { name = entry[2], icon = entry[3] }
    if entry[4] ~= nil then
      info.forms = { { name = entry[2], icon = entry[3] } }
      for _, form in ipairs(entry[4]) do
        info.forms[#info.forms + 1] = { name = form[1], icon = form[2], struct = form[3] }
      end
    end
    keys[#keys + 1] = entry[1]
    presets.INFO[entry[1]] = info
  end
  return keys
end

-- The special attacks, which end every style's Major list. Weapon specials depend on the weapon, so one tile stands
-- for them all.
local SPECIALS = list({
  { ids.SPECIAL_KEY, "Weapon Special Attack", id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7 },
  { ids.ESSENCE_KEY, "Essence of Finality", id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX },
})

-- Major and Rotation keys by combat style, in display order. Every Rotation list runs from what builds to what
-- spends: two builders, the basic attack, a long cooldown, the set-up where the style has one, two spenders and
-- another hard hit or damage over time in the style's own order, then what hits an area. Major holds what opens a
-- burst, the ultimate, what is cast inside it, and the special attacks.
presets.STYLES = {
  necromancy = {
    major = list({
      { "NECROMANCY_INVOKE_DEATH", "Invoke Death", id.Sprite.SPELL_ICON_NECROMANCY_INVOKE_DEATH },
      { "NECROMANCY_LIVING_DEATH", "Living Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH },
      { "NECROMANCY_SPLIT_SOUL", "Split Soul", id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL },
      { "NECROMANCY_DEATH_SKULLS", "Death Skulls", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_SKULLS },
      { "NECROMANCY_THREADS_OF_FATE", "Threads of Fate", id.Sprite.SPELL_ICON_NECROMANCY_THREADS_OF_FATE },
    }),
    rotation = list({
      { "NECROMANCY_DEATH_TOUCH", "Touch of Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_TOUCH },
      { "NECROMANCY_SOUL_SAP", "Soul Sap", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_SAP },
      { "NECROMANCY_BASIC_ATTACK", "Basic Attack", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_BASIC_ATTACK },
      { "NECROMANCY_BLOAT", "Bloat", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_BLOAT },
      { "NECROMANCY_VOLLEY_OF_SOULS", "Volley of Souls", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_VOLLEY },
      { "NECROMANCY_FINGER_OF_DEATH", "Finger of Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH },
      { "NECROMANCY_SOUL_STRIKE", "Soul Strike", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_STRIKE },
      {
        "NECROMANCY_SPECTRAL_SCYTHE",
        "Spectral Scythe",
        id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SCYTHE,
        {
          {
            "Spectral Scythe",
            id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SPIN,
            "NECROMANCY_SPECTRAL_SCYTHE_RECAST_1",
          },
          {
            "Spectral Scythe",
            id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SMASH,
            "NECROMANCY_SPECTRAL_SCYTHE_RECAST_2",
          },
        },
      },
      { "NECROMANCY_BLOOD_SIPHON", "Blood Siphon", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_BLOOD_SIPHON },
    }),
  },
  magic = {
    major = list({
      { "MAGIC_CHASTISE", "Runic Charge", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_RUNIC_CHARGE },
      {
        "MAGIC_SUNSHINE",
        "Sunshine",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SUNSHINE,
        { { "Greater Sunshine", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE, "MAGIC_SOLAR_CHARGE" } },
      },
      { "MAGIC_TSUNAMI", "Tsunami", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_9 },
      { "MAGIC_OVERLOAD", "Omnipower", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_11 },
      { "MAGIC_SMOKE_TENDRILS", "Smoke Tendrils", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_15 },
    }),
    rotation = list({
      {
        "MAGIC_CONCENTRATED_BLAST",
        "Concentrated Blast",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CONCENTRATED,
        {
          {
            "Greater Concentrated Blast",
            id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CONCENTRATED_GREATER,
            "MAGIC_GREATER_CONCENTRATED_BLAST",
          },
        },
      },
      { "MAGIC_DRAGON_BREATH", "Dragon Breath", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_5 },
      { "MAGIC_BASIC_ATTACK", "Basic Attack", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_BASIC_ATTACK },
      { "MAGIC_COMBUST", "Combust", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST },
      {
        "MAGIC_SONIC_BOOM",
        "Sonic Wave",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE,
        {
          { "Greater Sonic Wave", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE_GREATER, "MAGIC_GREATER_SONIC_WAVE" },
        },
      },
      { "MAGIC_WILD_MAGIC", "Wild Magic", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_8 },
      { "MAGIC_CHOKE", "Asphyxiate", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_6 },
      {
        "MAGIC_MAGMA_TEMPEST",
        "Magma Tempest",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_MAGMA_TEMPEST,
        {
          {
            "Magma Tempest",
            id.Sprite.COMBAT_ABILITY_ICON_MAGIC_MAGMA_TEMPEST_REVOLUTION,
            "MAGIC_MAGMA_TEMPEST_REVOLUTION",
          },
        },
      },
      {
        "MAGIC_CHAIN",
        "Chain",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN,
        { { "Greater Chain", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN_GREATER, "MAGIC_GREATER_CHAIN" } },
      },
    }),
  },
  ranged = {
    major = list({
      {
        "RANGED_DEATHS_SWIFTNESS",
        "Death's Swiftness",
        id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEATHS_SWIFTNESS,
        { { "Greater Death's Swiftness", id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEATHS_SHROUD, "RANGED_DEATHS_SHROUD" } },
      },
      { "RANGED_IMBUE_SHADOWS", "Imbue: Shadows", id.Sprite.COMBAT_ABILITY_ICON_RANGED_IMBUE_SHADOWS },
      { "RANGED_HEADSHOT", "Deadshot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEADSHOT },
      { "RANGED_SHADOW_TENDRILS", "Shadow Tendrils", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_15 },
    }),
    rotation = list({
      { "RANGED_PIERCING_SHOT", "Piercing Shot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_HONING_SHOTS },
      { "RANGED_BASIC_ATTACK", "Basic Attack", id.Sprite.COMBAT_ABILITY_ICON_RANGED_BASIC_ATTACK },
      {
        "RANGED_RICOCHET",
        "Ricochet",
        id.Sprite.COMBAT_ABILITY_ICON_RANGED_RICOCHET,
        { { "Greater Ricochet", id.Sprite.COMBAT_ABILITY_ICON_RANGED_RICOCHET_GREATER, "RANGED_GREATER_RICOCHET" } },
      },
      { "RANGED_GALESHOT", "Galeshot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_GALESHOT },
      { "RANGED_RAPID_FIRE", "Rapid Fire", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_7 },
      { "RANGED_SNAP_SHOT", "Snap Shot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_SNAP_SHOT },
      { "RANGED_SNIPE", "Snipe", id.Sprite.COMBAT_ABILITY_ICON_RANGED_SNIPE },
      { "RANGED_CORRUPTION", "Corruption Shot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT },
      { "RANGED_BOMBARDMENT", "Bombardment", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_8 },
    }),
  },
  melee = {
    major = list({
      { "ATTACK_METEOR_STRIKE", "Meteor Strike", id.Sprite.COMBAT_ABILITY_ICON_MELEE_METEOR_STRIKE },
      { "STRENGTH_BERSERK", "Berserk", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_9 },
      { "ATTACK_OVERPOWER", "Overpower", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_9 },
      { "STRENGTH_CHAOS_ROAR", "Chaos Roar", id.Sprite.COMBAT_ABILITY_ICON_MELEE_CHAOS_ROAR },
    }),
    rotation = list({
      { "ATTACK_ADAPTIVE_SWEEP", "Rend", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_4 },
      { "ATTACK_SEVER", "Adaptive Strike", id.Sprite.COMBAT_ABILITY_ICON_MELEE_ADAPTIVE_STRIKE },
      { "MELEE_BASIC_ATTACK", "Basic Attack", id.Sprite.COMBAT_ABILITY_ICON_MELEE_BASIC_ATTACK },
      { "STRENGTH_PUNISH", "Punish", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_2 },
      {
        "STRENGTH_FURY",
        "Fury",
        id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_3,
        { { "Greater Fury", id.Sprite.COMBAT_ABILITY_ICON_MUTATED_FURY, "STRENGTH_FURY_OVERRIDE" } },
      },
      {
        "MELEE_DISMEMBER",
        "Dismember",
        id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER,
        {
          { "Slaughter", id.Sprite.COMBAT_ABILITY_ICON_MELEE_SLAUGHTER, "MELEE_DISMEMBER_RECAST_1" },
          { "Massacre", id.Sprite.COMBAT_ABILITY_ICON_MELEE_MASSACRE, "MELEE_DISMEMBER_RECAST_2" },
        },
      },
      { "STRENGTH_ASSAULT", "Assault", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_6 },
      { ids.FLURRY_HURRICANE_KEY, "Flurry or Hurricane", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_8 },
    }),
  },
}
for _, lists in pairs(presets.STYLES) do
  for _, key in ipairs(SPECIALS) do
    lists.major[#lists.major + 1] = key
  end
end
-- The tile for the ammo or spell in use, which src/track/ammo names, as either is changed for a burst.
for _, style in ipairs({ "magic", "ranged" }) do
  table.insert(presets.STYLES[style].major, 1, ids.AMMO_KEY)
end

-- The shared Utility bar's keys: movement, the vulnerability bomb for its action bar slot's keybind, then Barge, which
-- NEEDS_STYLE shows with melee only.
presets.UTILITY = list({
  { "ATTACK_BLADED_DIVE", "Dive", id.Sprite.COMBAT_ABILITY_ICON_ATTACK_DIVE },
  { "MAGIC_SURGE", "Surge", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_2 },
  { "RANGED_ESCAPE", "Escape", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_2 },
  { "ITEM_VULNERABILITY_BOMB", "Vulnerability bomb", ids.item(id.Obj.HERB_VULNERABILITY_BOMB) },
  {
    "ATTACK_CHARGE",
    "Barge",
    id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_1,
    { { "Greater Barge", id.Sprite.COMBAT_ABILITY_ICON_MUTATED_BARGE, "ATTACK_CHARGE_OVERRIDE" } },
  },
})

-- The combat style whose weapon an ability needs to show on a bar every style shares, by key.
presets.NEEDS_STYLE = { ATTACK_CHARGE = "melee" }

-- The Defensives bar's keys.
presets.DEFENSIVES = list({
  { "DEFENCE_FREEDOM", "Freedom", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_1 },
  { "DEFENCE_ANTICIPATION", "Anticipation", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_0 },
  { "DEFENCE_DEVOTION", "Devotion", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_14 },
  { "DEFENCE_RESONANCE", "Resonance", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_3 },
  { "DEFENCE_REFLECT", "Reflect", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_6 },
  { "DEFENCE_DIVERT", "Divert", id.Sprite.COMBAT_ABILITY_ICON_DEFENCE_DIVERT },
  { "DEFENCE_NATURAL_INSTINCT", "Natural Instinct", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_12 },
  { "DEFENCE_DEBILITATE", "Debilitate", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_7 },
  { "DEFENCE_BARRICADE", "Barricade", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_9 },
  { "DEFENCE_HEROISM", "Immortality", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_11 },
})

-- The Conjures bar's keys, for necromancy: the army first, then each spirit on its own.
presets.CONJURES = list({
  {
    "NECROMANCY_CONJURE_UNDEAD_ARMY",
    "Conjure Undead Army",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP,
  },
  {
    "NECROMANCY_CONJURE_VENGEFUL_GHOST",
    "Conjure Vengeful Ghost",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_VENGEFUL_GHOST,
  },
  {
    "NECROMANCY_CONJURE_SKELETON_WARRIOR",
    "Conjure Skeleton Warrior",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_SKELETON_WARRIOR,
  },
  {
    "NECROMANCY_CONJURE_PUTRID_ZOMBIE",
    "Conjure Putrid Zombie",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_PUTRID_ZOMBIE,
  },
  {
    "NECROMANCY_CONJURE_PHANTOM_GUARDIAN",
    "Conjure Phantom Guardian",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_PHANTOM_GUARDIAN,
  },
})

-- The defensive abilities, from every style, by cooldown key: what a template's Defensives buff row shows while
-- their buffs run. Upkeep effects such as Darkness are not among them.
presets.DAMAGE_REDUCTION = {
  "DEFENCE_RESONANCE",
  "DEFENCE_REFLECT",
  "DEFENCE_BARRICADE",
  "DEFENCE_DEVOTION",
  "DEFENCE_DIVERT",
  "DEFENCE_ANTICIPATION",
  "DEFENCE_FREEDOM",
  "DEFENCE_PREPARATION",
  "DEFENCE_HEROISM",
  "DEFENCE_NATURAL_INSTINCT",
  "MAGIC_DISRUPTION_SHIELD",
}

-- The tiles that show one of two abilities by the hands wielded, as only one can be cast: { two, dual }, the keys with
-- a two-handed weapon and dual wielding, by tile key.
presets.BY_HANDS = { [ids.FLURRY_HURRICANE_KEY] = { two = "ATTACK_WHIRLWIND", dual = "ATTACK_FLURRY" } }

-- Abilities no bar starts with, listed so the ability picker offers them before they are first used.
list({
  {
    "ATTACK_FLURRY",
    "Flurry",
    id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_7,
    { { "Greater Flurry", id.Sprite.COMBAT_ABILITY_ICON_MUTATED_FLURRY, "ATTACK_FLURRY_OVERRIDE" } },
  },
  { "ATTACK_WHIRLWIND", "Hurricane", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_8 },
  {
    "NECROMANCY_COMMAND_VENGEFUL_GHOST",
    "Command Vengeful Ghost",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_COMMAND_VENGEFUL_GHOST,
  },
  {
    "NECROMANCY_COMMAND_SKELETON_WARRIOR",
    "Command Skeleton Warrior",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_COMMAND_SKELETON_WARRIOR,
  },
  { "MAGIC_CORRUPTION", "Corruption Blast", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CORRUPTION_BLAST },
  { "RANGED_BINDING_SHOT", "Binding Shot", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_1 },
  { "STRENGTH_PULVERISE", "Pulverise", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11 },
  { "DEFENCE_PREPARATION", "Preparation", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_4 },
  { "MAGIC_DISRUPTION_SHIELD", "Disruption Shield", id.Sprite.AIF_MAGIC_LUNAR_ICONS_48 },
  { "NECROMANCY_DARKNESS", "Darkness", id.Sprite.SPELL_ICON_NECROMANCY_DARKNESS },
})

return presets
