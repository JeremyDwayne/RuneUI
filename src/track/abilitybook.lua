-- Every ability a cooldown bar can hold, by its src/track/cooldowns key, and whether the player has unlocked it. They
-- are read from the game's own ability books, one a call, so an ability the game adds or removes needs no update
-- here. Until all have been read a list kept here stands in. Pure: client reads the books, levels and vars.
local ammo = require("src/track/ammo")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local spells = require("src/data/spells")

local abilitybook = {}

-- The client's enum of each book and the source its abilities are listed under.
local BOOKS = {
  { enum = "COMBATV2_ABILITIES_NECROMANCY", source = "Necromancy" },
  { enum = "COMBATV2_ABILITIES_MAGIC_ABILITY_DISPLAY_LIST", source = "Magic" },
  { enum = "COMBATV2_ABILITIES_RANGED_ABILITY_DISPLAY_LIST", source = "Ranged" },
  { enum = "COMBATV2_ABILITIES_MELEE_ABILITY_DISPLAY_LIST", source = "Melee" },
  { enum = "COMBATV2_ABILITIES_DEFENCE_ABILITY_DISPLAY_LIST", source = "Defence" },
  { enum = "COMBATV2_ABILITIES_CONSTITUTION_ABILITY_DISPLAY_LIST", source = "Constitution" },
}
-- The sources in the order the picker lists them, ending with the spellbooks, which are read like books.
abilitybook.SOURCES = { "Necromancy", "Magic", "Ranged", "Melee", "Defence", "Constitution", "Weapons", "Items" }
for _, spellbook in ipairs(spells) do
  BOOKS[#BOOKS + 1] = spellbook
  abilitybook.SOURCES[#abilitybook.SOURCES + 1] = spellbook.source
end
local SPELL = "MAGIC_"

-- Book entries whose cooldown has another name than their struct. Dive and Bladed Dive share one.
local COOLDOWN_KEYS = {
  MAGIC_DRAGONBREATH = "MAGIC_DRAGON_BREATH",
  MAGIC_MAGMA_TEMPEST_REVOLUTION = "MAGIC_MAGMA_TEMPEST",
  STRENGTH_DISMEMBER = "MELEE_DISMEMBER",
  ATTACK_DIVE = "ATTACK_BLADED_DIVE",
}
local STRUCT = "COMBATV2_ABILITY_"
local ESSENCE = ids.ESSENCE_KEY
-- Abilities that no book read here holds, by source: { key, struct, source, subtitle }. The basic attacks have no
-- cooldown, so their tiles show their keybind and stay ready.
local NAMED = {
  { "NECROMANCY_BASIC_ATTACK", STRUCT .. "NECROMANCY_BASIC_ATTACK", "Necromancy", "Necromancy basic attack" },
  { "MAGIC_BASIC_ATTACK", STRUCT .. "MAGIC_BASIC_ATTACK", "Magic", "Magic basic attack" },
  { "RANGED_BASIC_ATTACK", STRUCT .. "RANGED_BASIC_ATTACK", "Ranged", "Ranged basic attack" },
  { "MELEE_BASIC_ATTACK", STRUCT .. "MELEE_BASIC_ATTACK", "Melee", "Melee basic attack" },
  { "NECROMANCY_COMMAND_SKELETON_WARRIOR", STRUCT .. "NECROMANCY_COMMAND_SKELETON_WARRIOR", "Necromancy" },
  { "NECROMANCY_COMMAND_PUTRID_ZOMBIE", STRUCT .. "NECROMANCY_COMMAND_PUTRID_ZOMBIE", "Necromancy" },
  { "NECROMANCY_COMMAND_VENGEFUL_GHOST", STRUCT .. "NECROMANCY_COMMAND_VENGEFUL_GHOST", "Necromancy" },
  { "NECROMANCY_COMMAND_PHANTOM_GUARDIAN", STRUCT .. "NECROMANCY_COMMAND_PHANTOM_GUARDIAN", "Necromancy" },
  { "CONSTITUTION_SPECIAL_ATTACK", STRUCT .. "CONSTITUTION_SPECIAL_ATTACK", "Constitution" },
  { ESSENCE, STRUCT .. ESSENCE, "Constitution" },
}
-- Each weapon special with a cooldown or a buff of its own, by key, the struct naming it and its weapon, and the row
-- it takes when that struct does not read. Their rows are listed under Weapons by the weapon's name, as players know
-- weapons better than their specials, with the special's name below and found by search.
local WEAPONS = {
  { "WEAPON_BLACK_HOLE", "COMBATV2_ABILITY_WEAPON_BLACK_HOLE_COOLDOWN" },
  { "WEAPON_CRYSTAL_RAIN", "COMBATV2_ABILITY_WEAPON_CRYSTAL_RAIN_COOLDOWN" },
  { "WEAPON_FISHSTABBER", "COMBATV2_ABILITY_WEAPON_FISHSTABBER_COOLDOWN" },
  { "WEAPON_ICY_TEMPEST", "COMBATV2_ABILITY_WEAPON_ICY_TEMPEST_COOLDOWN" },
  { "WEAPON_IGNEOUS_SHOWDOWN", "COMBATV2_ABILITY_WEAPON_IGNEOUS_SHOWDOWN_COOLDOWN" },
  { "WEAPON_INSTABILITY", "COMBATV2_ABILITY_WEAPON_INSTABILITY_COOLDOWN" },
  { "WEAPON_POWER_OF_DARKNESS", "COMBATV2_ABILITY_WEAPON_POWER_OF_DARKNESS_COOLDOWN" },
  { "WEAPON_SOULFIRE", "COMBATV2_ABILITY_WEAPON_SOULFIRE_COOLDOWN" },
  { "WEAPON_SUNFALL_SLAM", "COMBATV2_ABILITY_WEAPON_SUNFALL_SLAM_COOLDOWN" },
  { "WEAPON_VINE_CALL", "COMBATV2_ABILITY_WEAPON_VINE_CALL_COOLDOWN" },
  { "WEAPON_NECRO_DEVOURER_ARMGUARD_T95", "COMBATV2_DEBUFF_NECRO_DEVOURER_ARMGUARD_T95_WEAPON_COOLDOWN" },
  { "WEAPON_NECRO_RASIAL_ARMGUARD_T95", "COMBATV2_DEBUFF_NECRO_RASIAL_ARMGUARD_T95_WEAPON_COOLDOWN" },
  { "WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70", "COMBATV2_DEBUFF_NECRO_UNDERWORLD_ARMGUARD_T70_WEAPON_COOLDOWN" },
  -- Balance by Force has no cooldown, so its tile shows only its buff while it runs.
  {
    "WEAPON_BALANCE_BY_FORCE",
    "COMBATV2_ABILITY_WEAPON_BALANCE_BY_FORCE",
    { weapon = "Bow of the Last Guardian", name = "Balance by Force", icon = id.Sprite.BUFF_ICON_BALANCE_BY_FORCE },
  },
}
-- The weapon specials with no cooldown var, by the text every kind of their weapon's name holds, the special's name
-- and the weapon's item. Their tiles show the keybind that fires them and any buff they give. Each is keyed WEAPON_
-- and its name in capitals, and takes the item icon of the struct of that name where the game has one, else its own
-- item's.
local SPECIALS = {
  { "Armadyl godsword", "Armadyl's Judgement", id.Obj.GODWARS_ARMADYL_COMPLETED_GODSWORD },
  { "Bone dagger", "Backstab", id.Obj.DTTD_BONE_DAGGER },
  { "Dragon hatchet", "Clobber", id.Obj.DRAGON_AXE },
  { "Korasi's sword", "Disrupt", id.Obj.VKQ3_KORASI_SWORD_REWARD },
  { "Dragon mace", "Draconic Blow", id.Obj.DRAGON_MACE },
  { "Dragon longsword", "Draconic Cleave", id.Obj.DRAGON_LONGSWORD },
  { "Dragon dagger", "Draconic Puncture", id.Obj.DRAGON_DAGGER },
  { "Dragon scimitar", "Draconic Slash", id.Obj.DRAGON_SCIMITAR },
  { "Abyssal whip", "Energy Drain", id.Obj.ABYSSAL_WHIP },
  { "Ancient mace", "Favour of the War God", id.Obj.ANCIENT_GOBLIN_MACE },
  { "Vesta's longsword", "Feint", id.Obj.PVPW_LONGSWORD },
  { "Lava whip", "Get Over Here!", id.Obj.SLAYER_CORRUPT_WHIP_CHARGED },
  { "Annihilation", "Gravitate", id.Obj.DMBH_WEAPON_MELEE_NEW },
  { "Saradomin godsword", "Healing Blade", id.Obj.GODWARS_SARADOMIN_COMPLETED_GODSWORD },
  { "Zamorak godsword", "Ice Cleave", id.Obj.GODWARS_ZAMORAK_COMPLETED_GODSWORD },
  { "Rune claws", "Impale", id.Obj.RUNE_CLAWS },
  { "Brackish blade", "Liquefy", id.Obj.ACS_BRACKISH_BLADE },
  { "Noxious", "Mirrorback", id.Obj.SB_MELEE_WEAPON_NEW },
  { "Statius's warhammer", "Obliterate", id.Obj.PVPW_WARHAMMER },
  { "Dragon 2h sword", "Powerstab", id.Obj.DRAGON_2H_SWORD },
  { "Granite maul", "Quick Smash", id.Obj.GRANITE_MAUL },
  { "Dragon battleaxe", "Rampage", id.Obj.DRAGON_BATTLEAXE },
  { "Saradomin sword", "Saradomin's Lightning", id.Obj.GODWARS_SARADOMIN_SWORD },
  { "Dragon spear", "Shove", id.Obj.DRAGON_SPEAR },
  { "Dragon claw", "Slice & Dice", id.Obj.LUC2_DRAGON_CLAWS },
  { "Vesta's spear", "Spear Wall", id.Obj.PVPW_SPEAR },
  { "Barrelchest anchor", "Sunder", id.Obj.BRAIN_ANCHOR },
  { "Dragon halberd", "Sweep", id.Obj.DRAGON_HALBERD },
  { "Varanus's Mercy", "The Final Flurry", id.Obj.MELEE_DRAGONKIN_DAGGER_T90 },
  { "Bandos godsword", "Warstrike", id.Obj.GODWARS_BANDOS_COMPLETED_GODSWORD },
  { "Darklight", "Weaken", id.Obj.DARKLIGHT },
  { "Hand cannon", "Aimed Shot", id.Obj.RA3_ARQUEBUS },
  { "Guthix bow", "Balanced Shot", id.Obj.TRAIL_GUTHIX_GODBOW },
  { "Rune throwing axe", "Chain Hit", id.Obj.RUNE_THROWNAXE },
  { "Strykebow", "Deep Burn", id.Obj.SLAYER_CORRUPT_SHIELDBOW },
  { "Zanik's crossbow", "Defiance", id.Obj.CHOSEN_GODSLAYER_CROSSBOW },
  { "Dark bow", "Descent of Darkness", id.Obj.DARKBOW },
  { "Zamorak bow", "Destructive Shot", id.Obj.TRAIL_ZAMORAK_GODBOW },
  { "Decimation", "Locate", id.Obj.DMBH_WEAPON_RANGED_NEW },
  { "Morrigan's throwing axe", "Hamstring", id.Obj.PVPW_THROWNAXE },
  { "Morrigan's javelin", "Phantom Strike", id.Obj.PVPW_JAVELIN },
  { "Magic longbow", "Powershot", id.Obj.MAGIC_LONGBOW },
  { "Saradomin bow", "Restorative Shot", id.Obj.TRAIL_SARADOMIN_GODBOW },
  { "Malachi's tooth", "Sanguine Volley" },
  { "Gloomfire bow", "Shadowfall", id.Obj.RANGED_DARKBOW_T90 },
  { "Seercull", "Soulshot", id.Obj.DAGANOTH_CAVE_MAGIC_SHORTBOW },
  { "Eldritch crossbow", "Split Soul", id.Obj.DUNGEON_ULTHVEN_2H_RANGED },
  { "Magic shortbow", "Twin Fang", id.Obj.MAGIC_SHORTBOW },
  { "Guthix staff", "Claws of Guthix", id.Obj.GUTHIX_STAFF },
  { "Obliteration", "Devour", id.Obj.DMBH_WEAPON_MAGIC_NEW },
  { "Zamorak staff", "Flames of Zamorak", id.Obj.ZAMORAK_STAFF },
  { "Staff of Sliske", "From the Shadows", id.Obj.GWD2_SOLO_MAGIC_WEAPON_NEW },
  { "Iban's staff", "Iban Blast", id.Obj.IBANSTAFF },
  { "Zuriel's staff", "Miasmic Barrage", id.Obj.PVPW_STAFF },
  { "Staff of light", "Power of Light", id.Obj.STAFF_OF_LIGHT },
  { "Penance trident", "Reap", id.Obj.TRIDENT },
  { "Saradomin staff", "Saradomin Strike", id.Obj.SARADOMIN_STAFF },
  { "Armadyl battlestaff", "Tempest of Armadyl", id.Obj.MAH5_ARMADYL_BATTLESTAFF },
  { "Legatus's emberstaff", "The Last Command", id.Obj.MAGIC_ZAMORAK_STAFF_T90 },
}
-- The icon a weapon special's tile shows when its weapon's does not read: the action bar's special attack icon.
local SPECIAL_ICON = id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7
-- The Ammo in use tile's row: the ammo or spell in use, which has no struct or cooldown, under the quiver's icon.
local AMMO_ENTRY = {
  name = ammo.NAME,
  subtitle = "The ammo or spell in use",
  icon = id.Sprite.COMBAT_ABILITY_ICON_RANGED_AMMO_SLOT_1_2,
  untimed = true,
}
-- The items a bar can hold for their action bar slot's keybind, by key. src/data/presets names each.
local ITEMS = { "ITEM_VULNERABILITY_BOMB" }
-- The start of a weapon special's key.
local WEAPON = ids.WEAPON_KEY
-- The skill an ability's level is in, by the first word of its struct's name.
local SKILLS = {
  NECROMANCY = "NECROMANCY",
  MAGIC = "MAGIC",
  RANGED = "RANGED",
  ATTACK = "ATTACK",
  STRENGTH = "STRENGTH",
  DEFENCE = "DEFENCE",
  CONSTITUTION = "HITPOINTS",
}
-- The end of an ability's unlock var's name, after its struct's name or its key's.
local UNLOCKED = "_UNLOCKED"
-- The unlock var of each ability's second charge, which reads 1 once the player has read its Double codex.
local SECOND_CHARGES = {
  MAGIC_SURGE = "DINO_AGILITY_DOUBLE_SURGE_UNLOCKED",
  RANGED_ESCAPE = "DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED",
}

-- The books' abilities by source and cooldown key, for when they cannot be read.
local STAND_IN = {
  Necromancy = [[DEATH_TOUCH SOUL_SAP FINGER_OF_DEATH CONJURE_SKELETON_WARRIOR BLOOD_SIPHON CONJURE_PUTRID_ZOMBIE
    CONJURE_VENGEFUL_GHOST BLOAT SOUL_STRIKE SPECTRAL_SCYTHE VOLLEY_OF_SOULS CONJURE_PHANTOM_GUARDIAN
    CONJURE_UNDEAD_ARMY DEATH_SKULLS LIVING_DEATH LIFE_TRANSFER THREADS_OF_FATE INVOKE_DEATH DARKNESS SPLIT_SOUL
    INVOKE_LORD_OF_BONES]],
  Magic = [[SONIC_BOOM DRAGONBREATH IMPACT COMBUST CHAIN CONCENTRATED_BLAST WILD_MAGIC CHOKE SMOKE_TENDRILS
    MAGMA_TEMPEST CORRUPTION OVERLOAD SUNSHINE TSUNAMI SURGE CHASTISE GOLDEN_TOUCH]],
  Ranged = [[PIERCING_SHOT BINDING_SHOT GALESHOT RICOCHET SNAP_SHOT SNIPE BOMBARDMENT RAPID_FIRE SHADOW_TENDRILS
    CORRUPTION IMBUE_SHADOWS HEADSHOT DEATHS_SWIFTNESS ESCAPE]],
  Melee = [[ATTACK_SEVER ATTACK_ADAPTIVE_SWEEP STRENGTH_FURY ATTACK_BACKHAND STRENGTH_PUNISH ATTACK_CHARGE
    STRENGTH_CHAOS_ROAR ATTACK_BLADED_DIVE STRENGTH_ASSAULT ATTACK_WHIRLWIND ATTACK_FLURRY STRENGTH_DISMEMBER
    ATTACK_OVERPOWER STRENGTH_PULVERISE STRENGTH_BERSERK ATTACK_METEOR_STRIKE]],
  Defence = [[FREEDOM BASH TAUNT ANTICIPATION RESONANCE DIVERT PREPARATION DEVOTION REVENGE REFLECT DEBILITATE HEROISM
    RESURGENCE BARRICADE NATURAL_INSTINCT STOP_ATTACKING UNSULLIED AGGRESSION]],
  Constitution = [[SACRIFICE SIPHON TUSKA_WRATH STORM_SHARDS SHATTER REPRISAL GUTHIX_BLESSING SURGING_ONSLAUGHT
    ICE_ASYLUM INGENUITY_OF_THE_HUMANS DEMON_SLAYER DRAGON_SLAYER UNDEAD_SLAYER LIMITLESS SLAYING FEROCIOUS]],
}

-- client is the src/game/adapter reads the book needs, each giving nil for what the client lacks. book(enum) gives a
-- book's { struct, name, icon, level } entries, struct(name) one such entry, and weapon(struct) a weapon special's,
-- with its weapon's name. hasCooldown(key) says whether a key has a cooldown var. level(skill), varbit(name) and
-- var(name) say what the player has unlocked, and with none of the three every ability counts as unlocked.
function abilitybook.create(client)
  -- The rows read so far with each key's row, the next book to read or nil with nothing to do, and whether every
  -- book has been read.
  local read, byKey = {}, {}
  local nextBook = 1
  local complete = false
  -- The stand-in rows, built when first asked for.
  local standIn = nil
  local version = 0
  -- The keys the player has not unlocked, the version of that set, and the base vars of the unlock vars found.
  local locked, lockVersion, bases = {}, 0, {}
  -- The keys of SECOND_CHARGES the player has one charge of.
  local single = {}
  local book = {}

  -- Notes the base var of the unlock var called name, for book.watches. Returns whether the client has it.
  local function watch(name)
    local varbit = client.varbit and client.varbit(name)
    if varbit ~= nil then
      bases[varbit.base] = true
    end
    return varbit ~= nil
  end

  -- Gives row the skill its level is in and the unlock var the client has for it, named by its struct or its key, so
  -- an unlock var of an upgraded form, such as Greater Sunshine's, never stands for its base ability.
  local function findUnlock(row, struct)
    row.skill = SKILLS[struct:match("^[^_]+")]
    for _, name in ipairs({ struct, row.key }) do
      if watch(STRUCT .. name .. UNLOCKED) then
        row.unlock = STRUCT .. name .. UNLOCKED
        return
      end
    end
  end

  -- Adds an ability to list, or its name and icon to the forms of the one already there with its key, which the
  -- lowest level among its forms unlocks.
  local function add(list, keys, key, source, entry)
    -- Without the casting mode the game's books put in brackets.
    local name = entry.name:gsub(" %(Targeted%)$", "")
    local known = keys[key]
    if known ~= nil then
      known.forms = known.forms or { { name = known.name, icon = known.sprite } }
      known.forms[#known.forms + 1] = { name = name, icon = entry.icon }
      known.level = known.level and entry.level and math.min(known.level, entry.level)
      return
    end
    local row = {
      key = key,
      struct = entry.struct,
      name = name,
      sprite = entry.icon,
      source = source,
      kind = "ability",
      weapon = entry.weapon,
      subtitle = entry.subtitle,
      level = entry.level,
      untimed = entry.untimed,
    }
    keys[key] = row
    list[#list + 1] = row
  end

  local function addNamed(list, keys)
    for _, named in ipairs(NAMED) do
      local key, struct, source = named[1], named[2], named[3]
      local preset = presets.INFO[key]
      local entry = preset and { struct = struct, name = preset.name, icon = preset.icon } or client.struct(struct)
      if keys[key] == nil and entry ~= nil then
        add(list, keys, key, source, entry)
        keys[key].subtitle = named[4]
        findUnlock(keys[key], (struct:gsub("^" .. STRUCT, "")))
      end
    end
    for _, weapon in ipairs(WEAPONS) do
      local key, struct = weapon[1], weapon[2]
      local found = client.weapon and client.weapon(struct)
      if found == nil or found.name == nil or found.weapon == nil then
        found = weapon[3]
      end
      local entry
      if found ~= nil then
        entry =
          { struct = struct, name = found.weapon, subtitle = found.name, icon = found.icon, weapon = found.weapon }
      else
        local words = key:sub(#WEAPON + 1):lower():gsub("_", " ")
        entry = { struct = struct, name = words:sub(1, 1):upper() .. words:sub(2), icon = SPECIAL_ICON }
      end
      if keys[key] == nil then
        add(list, keys, key, "Weapons", entry)
      end
    end
    for _, special in ipairs(SPECIALS) do
      local weapon, name = special[1], special[2]
      local key = WEAPON .. name:upper():gsub("'", ""):gsub("[^%w]+", "_"):gsub("_$", "")
      local found = client.weapon and client.weapon(STRUCT .. key)
      local entry = { name = weapon, subtitle = name, icon = ids.item(special[3]) or SPECIAL_ICON, weapon = weapon }
      if found ~= nil and found.icon ~= nil then
        entry.struct, entry.icon = found.struct, found.icon
      end
      if keys[key] == nil then
        add(list, keys, key, "Weapons", entry)
      end
    end
    add(list, keys, ammo.KEY, "Weapons", AMMO_ENTRY)
    for key in pairs(presets.BY_HANDS) do
      local preset = presets.INFO[key]
      local entry = { name = preset.name, subtitle = "The one your weapon can use", icon = preset.icon, untimed = true }
      add(list, keys, key, "Melee", entry)
    end
    for _, key in ipairs(ITEMS) do
      local preset = presets.INFO[key]
      if preset.icon ~= nil then
        add(list, keys, key, "Items", { name = preset.name, icon = preset.icon, untimed = true })
      end
    end
  end

  local function byName(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.key < b.key
  end

  -- Adds the abilities with a cooldown of one of the game's own books. Returns whether it read and held any.
  local function readAbilities(source)
    local found = false
    for _, entry in ipairs(client.book(source.enum) or {}) do
      local struct = entry.struct:gsub("^" .. STRUCT, "")
      local key = COOLDOWN_KEYS[struct] or struct
      if client.hasCooldown(key) then
        found = true
        local new = byKey[key] == nil
        add(read, byKey, key, source.source, entry)
        if new then
          findUnlock(byKey[key], struct)
        end
      end
    end
    return found
  end

  -- Drops what was read and waits for retry.
  local function stop()
    read, byKey, nextBook = {}, {}, nil
    return false
  end

  -- Adds the spells of spellbook, an entry of src/data/spells, that the client has, marking each with no cooldown
  -- untimed.
  local function readSpells(spellbook)
    for word in spellbook.names:gmatch("%S+") do
      local key = SPELL .. word
      local entry = client.struct(key)
      if entry ~= nil and byKey[key] == nil then
        entry.level = nil
        entry.untimed = not client.hasCooldown(key) or nil
        add(read, byKey, key, spellbook.source, entry)
      end
    end
  end

  -- Reads the next book, if any is left. One that does not read, or holds no ability with a cooldown, as before the
  -- character's vars arrive, stops the reading until retry. Returns whether this call read the last one.
  function book.step()
    if nextBook == nil then
      return false
    end
    if BOOKS[nextBook].names ~= nil then
      readSpells(BOOKS[nextBook])
    elseif not readAbilities(BOOKS[nextBook]) then
      return stop()
    end
    nextBook = nextBook + 1
    if BOOKS[nextBook] ~= nil then
      return false
    end
    nextBook = nil
    complete = true
    addNamed(read, byKey)
    table.sort(read, byName)
    for _, name in pairs(SECOND_CHARGES) do
      watch(name)
    end
    version = version + 1
    book.relock()
    return true
  end

  -- Reads the books from the first again, unless they have all been read or are being read.
  function book.retry()
    if not complete and nextBook == nil then
      nextBook = 1
    end
  end

  -- A number that changes when the list does.
  function book.version()
    return version
  end

  -- Every ability as a src/options/search row { key, struct, name, sprite, source, kind, forms, untimed }, by name:
  -- the books', or the stand-in's, which holds no spells, while they have not been read. untimed marks one with no
  -- cooldown var. A stand-in that neither the client nor src/data/presets names is left out. Read only.
  function book.rows()
    if complete then
      return read
    end
    if standIn == nil then
      standIn = {}
      local keys = {}
      for _, source in ipairs(abilitybook.SOURCES) do
        for word in (STAND_IN[source] or ""):gmatch("%S+") do
          local struct = source == "Melee" and word or source:upper() .. "_" .. word
          local key = COOLDOWN_KEYS[struct] or struct
          local preset = presets.INFO[key]
          local entry = client.struct(STRUCT .. struct)
            or preset and { struct = STRUCT .. struct, name = preset.name, icon = preset.icon }
          if entry and entry.name ~= nil and entry.icon ~= nil then
            add(standIn, keys, key, source, entry)
          end
        end
      end
      addNamed(standIn, keys)
      table.sort(standIn, byName)
    end
    return standIn
  end

  -- { [key] = { name, icon, forms } } of every ability read, for src/track/cooldowns' seed.
  function book.info()
    local out = {}
    for key, row in pairs(byKey) do
      out[key] = { name = row.name, icon = row.sprite, forms = row.forms, weapon = row.weapon }
    end
    return out
  end

  -- Whether the game still has the ability with key. Only a complete read says it has not, and never of a weapon
  -- special or the cooldown every combat spell shares, which no book lists.
  function book.available(key)
    return not complete or byKey[key] ~= nil or key == ids.SHARED_SPELL_KEY or ids.isWeapon(key)
  end

  -- Whether the player has unlocked the ability with key, as of the last relock. True until the books are read.
  function book.unlocked(key)
    return not locked[key]
  end

  -- Whether the player has one charge of the ability with key, as of the last relock, where its codex would give two.
  -- False until the books are read.
  function book.oneCharge(key)
    return single[key] == true
  end

  -- Whether row is locked: below its level, or its unlock var reads 0.
  local function isLocked(row, levels)
    if row.level ~= nil and row.skill ~= nil then
      if levels[row.skill] == nil then
        levels[row.skill] = client.level and client.level(row.skill) or false
      end
      local level = levels[row.skill]
      if level and level > 0 and level < row.level then
        return true
      end
    end
    return row.unlock ~= nil and client.var ~= nil and client.var(row.unlock) == 0
  end

  -- Reads the player's levels and unlock vars again, once the books are read, as after a level up or an unlock.
  -- Returns whether an ability was locked or unlocked.
  function book.relock()
    if not complete then
      return false
    end
    local now, levels, changed = {}, {}, false
    for key, row in pairs(byKey) do
      now[key] = isLocked(row, levels) or nil
      changed = changed or now[key] ~= locked[key]
    end
    for key in pairs(locked) do
      changed = changed or now[key] == nil
    end
    locked = now
    for key, name in pairs(SECOND_CHARGES) do
      single[key] = client.var ~= nil and client.var(name) == 0
    end
    if changed then
      lockVersion = lockVersion + 1
    end
    return changed
  end

  -- A number that changes when an ability is locked or unlocked.
  function book.lockVersion()
    return lockVersion
  end

  -- Whether a change to the var name, an Event.VarTransmit name, can unlock an ability.
  function book.watches(name)
    return bases[name] == true
  end

  return book
end

return abilitybook
