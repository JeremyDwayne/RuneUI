-- Every ability, spell, prayer and curse a cooldown bar can hold, by its src/track/cooldowns key. They are read from
-- the game's own ability books and its lists of what an action bar holds, one a call, so one the game adds or removes
-- needs no update here. Until all have been read a list kept here stands in. Pure: client reads the books.
local ammo = require("src/track/ammo")
local id = require("src/data/gameids")
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local spells = require("src/data/spells")
local util = require("src/lib/util")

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
-- The client's enums of what else an action bar slot can hold, with the source of what starts names, the start of its
-- structs' names. They are read after the books and the spellbooks, and give only what those do not.
local SLOTS = {
  { enum = "COMBATV2_ABILITIES_PRAYER", source = "Prayers", starts = "COMBATV2_PRAYER_" },
  { enum = "COMBATV2_ABILITIES_PRAYER", source = "Curses", starts = "COMBATV2_CURSE_" },
  { enum = "COMBATV2_ABILITIES_MAGIC", source = "Other spells", starts = "" },
  { enum = "COMBATV2_SUMMONING_BUTTON_ID_TO_STRUCT", source = "Familiar", starts = "COMBATV2_SUMMONING_" },
}
-- The sources in the order the picker lists them.
abilitybook.SOURCES =
  { "Necromancy", "Magic", "Ranged", "Melee", "Defence", "Constitution", "Prayers", "Curses", "Weapons", "Items" }
for _, spellbook in ipairs(spells) do
  BOOKS[#BOOKS + 1] = spellbook
  abilitybook.SOURCES[#abilitybook.SOURCES + 1] = spellbook.source
end
for _, slots in ipairs(SLOTS) do
  BOOKS[#BOOKS + 1] = slots
  if util.indexOf(abilitybook.SOURCES, slots.source) == nil then
    abilitybook.SOURCES[#abilitybook.SOURCES + 1] = slots.source
  end
end
local SPELL = "MAGIC_"
-- The first words of the keys of what draws its larger picture: prayers and curses, as the game cuts every larger
-- picture to a circle, and only their icons are round already.
local ROUND = { PRAYER = true, CURSE = true }

local COOLDOWN_KEYS = ids.COOLDOWN_KEYS
local STRUCT = "COMBATV2_ABILITY_"
local ESSENCE = ids.ESSENCE_KEY
-- Abilities that no book read here holds, by source: { key, source, subtitle }. The basic attacks have no
-- cooldown, so their tiles show their keybind and stay ready.
local NAMED = {
  { "NECROMANCY_BASIC_ATTACK", "Necromancy", "Necromancy basic attack" },
  { "MAGIC_BASIC_ATTACK", "Magic", "Magic basic attack" },
  { "RANGED_BASIC_ATTACK", "Ranged", "Ranged basic attack" },
  { "MELEE_BASIC_ATTACK", "Melee", "Melee basic attack" },
  { "NECROMANCY_COMMAND_SKELETON_WARRIOR", "Necromancy" },
  { "NECROMANCY_COMMAND_PUTRID_ZOMBIE", "Necromancy" },
  { "NECROMANCY_COMMAND_VENGEFUL_GHOST", "Necromancy" },
  { "NECROMANCY_COMMAND_PHANTOM_GUARDIAN", "Necromancy" },
  { "CONSTITUTION_SPECIAL_ATTACK", "Constitution" },
  { ESSENCE, "Constitution" },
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
    STRENGTH_CHAOS_ROAR ATTACK_BLADED_DIVE ATTACK_DIVE STRENGTH_ASSAULT ATTACK_WHIRLWIND ATTACK_FLURRY
    STRENGTH_DISMEMBER ATTACK_OVERPOWER STRENGTH_PULVERISE STRENGTH_BERSERK ATTACK_METEOR_STRIKE]],
  Defence = [[FREEDOM BASH TAUNT ANTICIPATION RESONANCE DIVERT PREPARATION DEVOTION REVENGE REFLECT DEBILITATE HEROISM
    RESURGENCE BARRICADE NATURAL_INSTINCT STOP_ATTACKING UNSULLIED AGGRESSION]],
  Constitution = [[SACRIFICE SIPHON TUSKA_WRATH STORM_SHARDS SHATTER REPRISAL GUTHIX_BLESSING SURGING_ONSLAUGHT
    ICE_ASYLUM INGENUITY_OF_THE_HUMANS DEMON_SLAYER DRAGON_SLAYER UNDEAD_SLAYER LIMITLESS SLAYING FEROCIOUS]],
}

-- A struct's name without its start.
local function bare(struct)
  return (struct:gsub("^" .. STRUCT, ""))
end

-- Notes that the form of row's ability added last, named by struct, without its start, needs level, for
-- src/track/unlocks.
local function gate(row, struct, level)
  local form = row.forms and row.forms[#row.forms] or row
  row.structs = row.structs or {}
  row.structs[#row.structs + 1] = { struct = struct, level = level, name = form.name }
end

-- Adds an ability to list, or its name and icon to the forms of the one already there with its key.
local function add(list, keys, key, source, entry)
  -- Without the casting mode the game's books put in brackets.
  local name = entry.name:gsub(" %(Targeted%)$", "")
  local known = keys[key]
  if known ~= nil then
    known.forms = known.forms or { { name = known.name, icon = known.sprite, struct = bare(known.struct) } }
    known.forms[#known.forms + 1] = { name = name, icon = entry.icon, struct = bare(entry.struct) }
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
    untimed = entry.untimed,
  }
  keys[key] = row
  list[#list + 1] = row
end

local function byName(a, b)
  if a.name ~= b.name then
    return a.name < b.name
  end
  return a.key < b.key
end

-- client is the src/game/adapter reads the book needs, each giving nil for what the client lacks. book(enum) gives a
-- book's { struct, name, icon, level } entries, struct(name) one such entry, largeIcon(name) the larger picture of its
-- icon, and weapon(struct) a weapon special's, with its weapon's name. hasCooldown(key) says whether a key has a
-- cooldown var.
function abilitybook.create(client)
  -- The rows read so far with each key's row, the next book to read or nil with nothing to do, and whether every
  -- book has been read.
  local read, byKey = {}, {}
  local nextBook = 1
  local complete = false
  -- The stand-in rows, built when first asked for.
  local standIn = nil
  -- What book.names last gave, and the rows it was built from.
  local aliased, aliasedOf = nil, nil
  local version = 0
  local book = {}

  -- The larger picture of the icon of the prayer or curse with key, or nil for any other key.
  local function largeIcon(key)
    return ROUND[key:match("^%u+")] and client.largeIcon("COMBATV2_" .. key) or nil
  end

  local function addNamed(list, keys)
    for _, named in ipairs(NAMED) do
      local key, source = named[1], named[2]
      local preset = presets.INFO[key]
      local entry = preset and { struct = STRUCT .. key, name = preset.name, icon = preset.icon }
        or client.struct(STRUCT .. key)
      if keys[key] == nil and entry ~= nil then
        add(list, keys, key, source, entry)
        keys[key].subtitle = named[3]
        gate(keys[key], key, entry.level)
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
      local key = ids.named(ids.WEAPON_KEY, name)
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

  -- Adds the abilities with a cooldown of one of the game's own books. Returns whether it read and held any.
  local function readAbilities(source)
    local found = false
    for _, entry in ipairs(client.book(source.enum) or {}) do
      local struct = bare(entry.struct)
      local key = COOLDOWN_KEYS[struct] or struct
      if client.hasCooldown(key) then
        found = true
        add(read, byKey, key, source.source, entry)
        gate(byKey[key], struct, entry.level)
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
        entry.untimed = not client.hasCooldown(key) or nil
        add(read, byKey, key, spellbook.source, entry)
      end
    end
  end

  -- Adds what the action bar's list, one of SLOTS, holds that no book read before it does, each once, as two structs
  -- can share a name and an icon.
  local function readSlots(list)
    local listed = {}
    for _, entry in ipairs(client.book(list.enum) or {}) do
      local struct, look = entry.struct, entry.name .. entry.icon
      local key = struct:gsub("^COMBATV2_", "")
      local own = struct:sub(1, #list.starts) == list.starts and struct:sub(1, #STRUCT) ~= STRUCT
      if own and byKey[key] == nil and not listed[look] then
        listed[look] = true
        entry.untimed = not client.hasCooldown(key) or nil
        add(read, byKey, key, list.source, entry)
        gate(byKey[key], struct, entry.level)
        byKey[key].large = largeIcon(key)
      end
    end
  end

  -- Reads the next book, if any is left. An ability book that does not read, or holds no ability with a cooldown, as
  -- before the character's vars arrive, stops the reading until retry. Returns whether this call read the last one.
  function book.step()
    if nextBook == nil then
      return false
    end
    if BOOKS[nextBook].names ~= nil then
      readSpells(BOOKS[nextBook])
    elseif BOOKS[nextBook].starts ~= nil then
      readSlots(BOOKS[nextBook])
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
    version = version + 1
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
  -- cooldown var, and structs lists { struct, level, name } for each form of an ability that is no combat spell or
  -- weapon special. A stand-in that neither the client nor src/data/presets names is left out. Read only.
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

  -- book.rows() with a row for each name an ability goes by, for the pickers to search. Rows with one key are one
  -- ability: Dive has a row beside Bladed Dive, whose cooldown it shares, and a form only src/data/presets lists, such
  -- as Greater Fury, has a findOnly row. Read only.
  function book.names()
    local rows = book.rows()
    if aliasedOf == rows then
      return aliased
    end
    aliased, aliasedOf = {}, rows
    for _, row in ipairs(rows) do
      aliased[#aliased + 1] = row
      local listed = { [row.name] = true }
      local function also(forms, findOnly)
        for _, form in ipairs(forms or {}) do
          if not listed[form.name] then
            listed[form.name] = true
            local copy = util.copy(row)
            copy.name, copy.sprite, copy.findOnly = form.name, form.icon, findOnly
            copy.struct = form.struct and STRUCT .. form.struct or row.struct
            aliased[#aliased + 1] = copy
          end
        end
      end
      also(row.forms)
      also(presets.INFO[row.key] and presets.INFO[row.key].forms, true)
    end
    return aliased
  end

  -- { [key] = { name, icon, large, forms, weapon, struct } } of every ability read, for src/track/cooldowns' seed.
  function book.info()
    local out = {}
    for key, row in pairs(byKey) do
      local struct = row.structs and row.structs[1].struct
      out[key] = {
        name = row.name,
        icon = row.sprite,
        large = row.large,
        forms = row.forms,
        weapon = row.weapon,
        struct = struct,
      }
    end
    return out
  end

  -- { [key] = { large } } of the prayers and curses in known, a table by key, for src/track/cooldowns' seed. It reads
  -- the client for those alone, so it needs no book.
  function book.pictures(known)
    local out = {}
    for key in pairs(known) do
      out[key] = { large = largeIcon(key) }
    end
    return out
  end

  -- Whether the game still has the ability with key. Only a complete read says it has not, and never of a weapon
  -- special, an item or the cooldown every combat spell shares, which no book lists.
  function book.available(key)
    local unlisted = key == ids.SHARED_SPELL_KEY or ids.isWeapon(key) or ids.isItem(key)
    return not complete or byKey[key] ~= nil or unlisted
  end

  return book
end

return abilitybook
