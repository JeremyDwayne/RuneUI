-- Preset cooldown group lists: what each style's Major and Rotation groups, the shared Utility group and a new
-- install's Defensives group start with, and each preset ability's name and icon so its tile draws before the
-- ability first fires. Pure data.
local presets = {}

-- { [key] = { name, icon, forms } } for every preset key. The icon is the ability struct's sprite, which the
-- action bars also show, so a preset tile picks up its keybind before the ability fires. forms, when present,
-- lists { name, icon } for each form the ability's bar slot can show, its own first: upgrades such as Greater
-- Sunshine and recast stages, which share the ability's cooldown.
presets.INFO = {}

-- Keys from { key, name, icon, { { name, icon } } } entries, the last listing other forms, recording each
-- entry in INFO.
local function list(entries)
  local keys = {}
  for _, entry in ipairs(entries) do
    local info = { name = entry[2], icon = entry[3] }
    if entry[4] ~= nil then
      info.forms = { { name = entry[2], icon = entry[3] } }
      for _, form in ipairs(entry[4]) do
        info.forms[#info.forms + 1] = { name = form[1], icon = form[2] }
      end
    end
    keys[#keys + 1] = entry[1]
    presets.INFO[entry[1]] = info
  end
  return keys
end

-- Major and Rotation keys by combat style, in display order. Weapon specials depend on the weapon, so none.
presets.STYLES = {
  necromancy = {
    major = list({
      { "NECROMANCY_LIVING_DEATH", "Living Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH },
      { "NECROMANCY_DEATH_SKULLS", "Death Skulls", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_SKULLS },
    }),
    rotation = list({
      { "NECROMANCY_SOUL_SAP", "Soul Sap", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_SAP },
      { "NECROMANCY_DEATH_TOUCH", "Touch of Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_TOUCH },
      { "NECROMANCY_FINGER_OF_DEATH", "Finger of Death", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH },
      { "NECROMANCY_VOLLEY_OF_SOULS", "Volley of Souls", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_VOLLEY },
      { "NECROMANCY_BLOAT", "Bloat", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_BLOAT },
      {
        "NECROMANCY_COMMAND_VENGEFUL_GHOST",
        "Command Vengeful Ghost",
        id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_COMMAND_VENGEFUL_GHOST,
      },
    }),
  },
  magic = {
    major = list({
      {
        "MAGIC_SUNSHINE",
        "Sunshine",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SUNSHINE,
        { { "Greater Sunshine", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE } },
      },
      { "MAGIC_TSUNAMI", "Tsunami", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_9 },
      { "MAGIC_OVERLOAD", "Omnipower", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_11 },
      { "MAGIC_METAMORPHOSIS", "Metamorphosis", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_10 },
    }),
    rotation = list({
      {
        "MAGIC_CONCENTRATED_BLAST",
        "Concentrated Blast",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CONCENTRATED,
        { { "Greater Concentrated Blast", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CONCENTRATED_GREATER } },
      },
      {
        "MAGIC_SONIC_BOOM",
        "Sonic Wave",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE,
        { { "Greater Sonic Wave", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE_GREATER } },
      },
      { "MAGIC_DRAGON_BREATH", "Dragon Breath", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_5 },
      {
        "MAGIC_MAGMA_TEMPEST",
        "Magma Tempest",
        id.Sprite.COMBAT_ABILITY_ICON_MAGIC_MAGMA_TEMPEST,
        { { "Magma Tempest", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_MAGMA_TEMPEST_REVOLUTION } },
      },
      { "MAGIC_WILD_MAGIC", "Wild Magic", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_8 },
      { "MAGIC_CHOKE", "Asphyxiate", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_6 },
    }),
  },
  ranged = {
    major = list({
      {
        "RANGED_DEATHS_SWIFTNESS",
        "Death's Swiftness",
        id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEATHS_SWIFTNESS,
        { { "Greater Death's Swiftness", id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEATHS_SHROUD } },
      },
      { "RANGED_HEADSHOT", "Deadshot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEADSHOT },
      { "RANGED_UNLOAD", "Unload", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_10 },
      { "RANGED_SHADOW_TENDRILS", "Shadow Tendrils", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_15 },
    }),
    rotation = list({
      { "RANGED_RAPID_FIRE", "Rapid Fire", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_7 },
      { "RANGED_SNAP_SHOT", "Snap Shot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_SNAP_SHOT },
      { "RANGED_RICOCHET", "Greater Ricochet", id.Sprite.COMBAT_ABILITY_ICON_RANGED_RICOCHET_GREATER },
      { "RANGED_BOMBARDMENT", "Bombardment", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_8 },
      { "RANGED_CORRUPTION", "Corruption Shot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT },
      { "RANGED_GALESHOT", "Galeshot", id.Sprite.COMBAT_ABILITY_ICON_RANGED_GALESHOT },
    }),
  },
  melee = {
    major = list({
      { "STRENGTH_BERSERK", "Berserk", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_9 },
      { "ATTACK_METEOR_STRIKE", "Meteor Strike", id.Sprite.COMBAT_ABILITY_ICON_MELEE_METEOR_STRIKE },
      { "ATTACK_OVERPOWER", "Overpower", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_9 },
      { "ATTACK_EVISCERATE", "Massacre", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_10 },
    }),
    rotation = list({
      { "STRENGTH_ASSAULT", "Assault", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_6 },
      { "ATTACK_WHIRLWIND", "Hurricane", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_8 },
      { "STRENGTH_DESTROY", "Destroy", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_8 },
      {
        "MELEE_DISMEMBER",
        "Dismember",
        id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER,
        {
          { "Dismember", id.Sprite.COMBAT_ABILITY_ICON_MELEE_SLAUGHTER },
          { "Dismember", id.Sprite.COMBAT_ABILITY_ICON_MELEE_MASSACRE },
        },
      },
      {
        "ATTACK_CHARGE",
        "Barge",
        id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_1,
        { { "Greater Barge", id.Sprite.COMBAT_ABILITY_ICON_MUTATED_BARGE } },
      },
      {
        "ATTACK_FLURRY",
        "Flurry",
        id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_7,
        { { "Greater Flurry", id.Sprite.COMBAT_ABILITY_ICON_MUTATED_FLURRY } },
      },
    }),
  },
}

-- The shared Utility group's keys: movement, the weapon special and the Essence of Finality, the same for
-- every style.
presets.UTILITY = list({
  { "ATTACK_BLADED_DIVE", "Dive", id.Sprite.COMBAT_ABILITY_ICON_ATTACK_DIVE },
  { "MAGIC_SURGE", "Surge", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_2 },
  { "RANGED_ESCAPE", "Escape", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_2 },
  { "WEAPON_INSTABILITY", "Weapon Special Attack", id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7 },
  { "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET", "Essence of Finality", id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX },
})

-- The Defensives group's keys, which a new install's first custom group starts with.
presets.DEFENSIVES = list({
  { "DEFENCE_FREEDOM", "Freedom", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_1 },
  { "DEFENCE_ANTICIPATION", "Anticipation", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_0 },
  { "DEFENCE_RESONANCE", "Resonance", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_3 },
  { "DEFENCE_DEVOTION", "Devotion", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_14 },
  { "DEFENCE_BARRICADE", "Barricade", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_9 },
  { "DEFENCE_REFLECT", "Reflect", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_6 },
  { "DEFENCE_DEBILITATE", "Debilitate", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_7 },
  { "DEFENCE_HEROISM", "Immortality", id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_11 },
})

-- Abilities no group starts with, listed so the ability picker offers them before they are first used.
list({
  { "NECROMANCY_SPLIT_SOUL", "Split Soul", id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL },
  { "NECROMANCY_CONJURE_UNDEAD_ARMY", "Conjure Undead Army", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP },
  { "NECROMANCY_INVOKE_DEATH", "Invoke Death", id.Sprite.SPELL_ICON_NECROMANCY_INVOKE_DEATH },
  { "NECROMANCY_THREADS_OF_FATE", "Threads of Fate", id.Sprite.SPELL_ICON_NECROMANCY_THREADS_OF_FATE },
  {
    "NECROMANCY_COMMAND_SKELETON_WARRIOR",
    "Command Skeleton Warrior",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_COMMAND_SKELETON_WARRIOR,
  },
  {
    "NECROMANCY_SPECTRAL_SCYTHE",
    "Spectral Scythe",
    id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SCYTHE,
    {
      { "Spectral Scythe", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SPIN },
      { "Spectral Scythe", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SPECTRAL_SMASH },
    },
  },
  { "NECROMANCY_BLOOD_SIPHON", "Blood Siphon", id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_BLOOD_SIPHON },
  { "MAGIC_SMOKE_TENDRILS", "Smoke Tendrils", id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_15 },
  { "MAGIC_COMBUST", "Combust", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST },
  { "MAGIC_CORRUPTION", "Corruption Blast", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CORRUPTION_BLAST },
  { "MAGIC_IMPACT2", "Deep Impact", id.Sprite.COMBAT_ABILITY_ICON_MAGIC_DEEP_IMPACT },
  { "RANGED_EXPLOSIVE_SHOT", "Incendiary Shot", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_9 },
  { "RANGED_BINDING_SHOT", "Binding Shot", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_1 },
  { "RANGED_FRAGMENTATION_SHOT", "Fragmentation Shot", id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_4 },
  { "RANGED_PUNCTURE_ARROW", "Salt the Wound", id.Sprite.COMBAT_ABILITY_ICON_RANGED_PUNCTURING_ARROW },
  { "STRENGTH_PULVERISE", "Pulverise", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11 },
  { "ATTACK_HAEMORRHAGE", "Slaughter", id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_6 },
  { "STRENGTH_QUAKE", "Quake", id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_7 },
})

return presets
