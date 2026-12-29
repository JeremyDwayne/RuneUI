local abilitybook = require("src/track/abilitybook")
local presets = require("src/data/presets")

-- The names of the books src/track/abilitybook asks for, in order.
local MELEE = "COMBATV2_ABILITIES_MELEE_ABILITY_DISPLAY_LIST"
local MAGIC = "COMBATV2_ABILITIES_MAGIC_ABILITY_DISPLAY_LIST"
local BOOKS = 6 + 3 + 4 -- and a call for each spellbook and each list of what an action bar holds
local PRAYERS, SPELLS = "COMBATV2_ABILITIES_PRAYER", "COMBATV2_ABILITIES_MAGIC"
local FAMILIAR = "COMBATV2_SUMMONING_BUTTON_ID_TO_STRUCT"

local function entry(struct, name, icon, level)
  return { struct = "COMBATV2_ABILITY_" .. struct, name = name, icon = icon, level = level }
end

-- A client whose books hold books, { [enum] = entries }, and one filler ability each otherwise. reads counts them.
local function client(books)
  local c = { reads = 0, refuses = false, uncooled = {} }
  function c.book(enum)
    c.reads = c.reads + 1
    if c.refuses then
      return nil
    end
    return books[enum] or { entry("FILLER", "Filler", 1) }
  end
  function c.struct(name)
    local key = name:gsub("^COMBATV2_ABILITY_", "")
    return { struct = name, name = key, icon = 2 }
  end
  function c.hasCooldown(key)
    return not c.uncooled[key]
  end
  -- The game has a larger picture for each but quick prayers.
  function c.largeIcon(name)
    return not name:find("QUICKPRAYERS") and "large " .. name or nil
  end
  return c
end

local function readAll(book)
  for _ = 1, BOOKS do
    book.step()
  end
end

local function rowFor(book, key)
  for _, row in ipairs(book.rows()) do
    if row.key == key then
      return row
    end
  end
end

describe("abilitybook", function()
  it("reads one book a call, then no more", function()
    local c = client({})
    local book = abilitybook.create(c)
    for i = 1, BOOKS do
      assert.are.equal(i == BOOKS, book.step())
      assert.are.equal(i <= 6 and i or math.max(6, i - 3), c.reads)
    end
    assert.is_false(book.step())
    book.retry()
    book.step()
    assert.are.equal(BOOKS - 3, c.reads)
  end)

  it("lists the combat spells by spellbook, with or without a cooldown, leaving out one the client lacks", function()
    local c = client({})
    c.uncooled.MAGIC_SMOKE_CLOUD = true
    local struct = c.struct
    function c.struct(name)
      if name ~= "MAGIC_ICE_BARRAGE" then
        return struct(name)
      end
    end
    local book = abilitybook.create(c)
    readAll(book)
    local sources = {}
    for _, key in ipairs({ "VULNERABILITY", "SMOKE_CLOUD", "VENGEANCE" }) do
      sources[#sources + 1] = rowFor(book, "MAGIC_" .. key).source
    end
    assert.are.same({ "Standard spells", "Ancient spells", "Lunar spells" }, sources)
    assert.are.same({ true, nil }, {
      rowFor(book, "MAGIC_SMOKE_CLOUD").untimed,
      rowFor(book, "MAGIC_VENGEANCE").untimed,
    })
    assert.are.same({ "MAGIC_SMOKE_CLOUD", 2 }, {
      rowFor(book, "MAGIC_SMOKE_CLOUD").struct,
      book.info().MAGIC_SMOKE_CLOUD.icon,
    })
    assert.is_nil(rowFor(book, "MAGIC_ICE_BARRAGE"))
  end)

  it("lists the vulnerability bomb under Items", function()
    local book = abilitybook.create(client({}))
    readAll(book)
    local bomb = rowFor(book, "ITEM_VULNERABILITY_BOMB")
    assert.are.same({ "Vulnerability bomb", "Items", -id.Obj.HERB_VULNERABILITY_BOMB }, {
      bomb.name,
      bomb.source,
      bomb.sprite,
    })
  end)

  it(
    "lists the prayers, curses, spells and familiar buttons an action bar can hold that no book has, each once",
    function()
      local function bare(struct, name, icon, level)
        return { struct = struct, name = name, icon = icon, level = level }
      end
      local c = client({
        [PRAYERS] = {
          bare("COMBATV2_PRAYER_PIETY", "Piety", 20, 70),
          bare("COMBATV2_CURSE_SOULSPLIT", "Soul Split", 21, 92),
          bare("COMBATV2_PRAYER_QUICKPRAYERS_DUMMY_STRUCT", "Quick-prayers 1", 22),
          bare("COMBATV2_PRAYER_QUICKPRAYERS_PRESET_0", "Quick-prayers 1", 22),
        },
        [SPELLS] = {
          bare("MAGIC_ICE_BARRAGE", "Ice Barrage", 23),
          bare("MAGIC_VARROCK_TELEPORT", "Varrock Teleport", 24, 25),
          entry("MAGIC_CHAIN", "Chain", 25),
        },
        [FAMILIAR] = { bare("COMBATV2_SUMMONING_BUTTON_CALL", "Call Follower", 26) },
      })
      c.uncooled = { PRAYER_PIETY = true }
      local book = abilitybook.create(c)
      readAll(book)
      local listed = {}
      for _, row in ipairs(book.rows()) do
        if
          row.source == "Prayers"
          or row.source == "Curses"
          or row.source == "Other spells"
          or row.source == "Familiar"
        then
          listed[#listed + 1] = row.key .. " " .. row.source
        end
      end
      assert.are.same({
        "SUMMONING_BUTTON_CALL Familiar",
        "PRAYER_PIETY Prayers",
        "PRAYER_QUICKPRAYERS_DUMMY_STRUCT Prayers",
        "CURSE_SOULSPLIT Curses",
        "MAGIC_VARROCK_TELEPORT Other spells",
      }, listed)
      local piety = rowFor(book, "PRAYER_PIETY")
      assert.are.same({ true, 20, 70 }, { piety.untimed, piety.sprite, piety.structs[1].level })
      local info = book.info()
      -- The name that says what it does.
      assert.are.equal("COMBATV2_PRAYER_PIETY", info.PRAYER_PIETY.struct)
      -- Only the larger pictures of prayers and curses have the shape of their icons.
      assert.are.same({ "large COMBATV2_PRAYER_PIETY", "large COMBATV2_CURSE_SOULSPLIT", nil, nil }, {
        info.PRAYER_PIETY.large,
        info.CURSE_SOULSPLIT.large,
        info.PRAYER_QUICKPRAYERS_DUMMY_STRUCT.large,
        info.MAGIC_VARROCK_TELEPORT.large,
      })
      assert.are.equal("Ancient spells", rowFor(book, "MAGIC_ICE_BARRAGE").source)
    end
  )

  it("lists the books' abilities that have a cooldown under their cooldown's key and their book's source", function()
    local c = client({
      [MAGIC] = {
        entry("MAGIC_DRAGONBREATH", "Dragon Breath", 10),
        entry("MAGIC_NO_COOLDOWN", "No Cooldown", 11),
        entry("MAGIC_NEW_ONE", "New One", 12),
      },
      [MELEE] = { entry("ATTACK_BLADED_DIVE", "Bladed Dive", 13), entry("ATTACK_DIVE", "Dive (Targeted)", 14) },
    })
    c.uncooled.MAGIC_NO_COOLDOWN = true
    local book = abilitybook.create(c)
    readAll(book)
    local breath = rowFor(book, "MAGIC_DRAGON_BREATH")
    assert.are.same({ "Dragon Breath", 10, "Magic", "ability" }, {
      breath.name,
      breath.sprite,
      breath.source,
      breath.kind,
    })
    assert.is_not_nil(rowFor(book, "MAGIC_NEW_ONE"))
    assert.is_nil(rowFor(book, "MAGIC_NO_COOLDOWN"))
    local dive = {
      { name = "Bladed Dive", icon = 13, struct = "ATTACK_BLADED_DIVE" },
      { name = "Dive", icon = 14, struct = "ATTACK_DIVE" },
    }
    assert.are.same(dive, rowFor(book, "ATTACK_BLADED_DIVE").forms)
    assert.are.same(dive, book.info().ATTACK_BLADED_DIVE.forms)
  end)

  it("gives a row to each name of an ability, one the game's books leave out only found by typing it", function()
    local c = client({
      [MELEE] = {
        entry("ATTACK_BLADED_DIVE", "Bladed Dive", 13),
        entry("ATTACK_DIVE", "Dive (Targeted)", 14),
        entry("STRENGTH_FURY", "Fury", 15),
      },
    })
    local book = abilitybook.create(c)
    local function named(name)
      for _, row in ipairs(book.names()) do
        if row.name == name then
          return { row.key, row.sprite, row.struct, row.findOnly }
        end
      end
    end
    assert.are.same("ATTACK_BLADED_DIVE", (named("ATTACK_DIVE") or {})[1])
    readAll(book)
    assert.are.same({ "ATTACK_BLADED_DIVE", 13, "COMBATV2_ABILITY_ATTACK_BLADED_DIVE" }, named("Bladed Dive"))
    assert.are.same({ "ATTACK_BLADED_DIVE", 14, "COMBATV2_ABILITY_ATTACK_DIVE" }, named("Dive"))
    local greater = id.Sprite.COMBAT_ABILITY_ICON_MUTATED_FURY
    assert.are.same({ "STRENGTH_FURY", 15, "COMBATV2_ABILITY_STRENGTH_FURY" }, named("Fury"))
    assert.are.same(
      { "STRENGTH_FURY", greater, "COMBATV2_ABILITY_STRENGTH_FURY_OVERRIDE", true },
      named("Greater Fury")
    )
    assert.are.equal(book.names(), book.names())
  end)

  it("lists the weapon special, the Essence of Finality and the conjure commands no book holds", function()
    local book = abilitybook.create(client({}))
    readAll(book)
    assert.are.equal("Weapon Special Attack", rowFor(book, "CONSTITUTION_SPECIAL_ATTACK").name)
    assert.is_not_nil(rowFor(book, "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"))
    assert.is_not_nil(rowFor(book, "NECROMANCY_COMMAND_PUTRID_ZOMBIE"))
  end)

  it("lists each combat style's basic attack under its style, though none has a cooldown", function()
    local book = abilitybook.create(client({}))
    readAll(book)
    local magic = rowFor(book, "MAGIC_BASIC_ATTACK")
    assert.are.same({ "Magic", "Magic basic attack" }, { magic.source, magic.subtitle })
    for _, key in ipairs({ "NECROMANCY_BASIC_ATTACK", "RANGED_BASIC_ATTACK", "MELEE_BASIC_ATTACK" }) do
      assert.is_not_nil(rowFor(book, key), key)
    end
  end)

  it("lists the weapon specials with no cooldown by their weapon, each with its weapon's item icon", function()
    local c = client({})
    function c.weapon(struct)
      if struct == "COMBATV2_ABILITY_WEAPON_AIMED_SHOT" then
        return { struct = struct, name = "Aimed Shot", icon = -15241, weapon = "Hand cannon" }
      end
    end
    local book = abilitybook.create(c)
    readAll(book)
    local crossbow = rowFor(book, "WEAPON_SPLIT_SOUL")
    assert.are.same(
      { "Eldritch crossbow", "Split Soul", "Weapons", -id.Obj.DUNGEON_ULTHVEN_2H_RANGED },
      { crossbow.name, crossbow.subtitle, crossbow.source, crossbow.sprite }
    )
    assert.are.same(
      { "Hand cannon", -15241 },
      { rowFor(book, "WEAPON_AIMED_SHOT").name, rowFor(book, "WEAPON_AIMED_SHOT").sprite }
    )
    local keys = { "WEAPON_SHADOWFALL", "WEAPON_LOCATE", "WEAPON_ARMADYLS_JUDGEMENT", "WEAPON_GET_OVER_HERE" }
    for _, key in ipairs(keys) do
      assert.is_not_nil(rowFor(book, key), key)
    end
    local shadowfall = rowFor(book, "WEAPON_SHADOWFALL")
    assert.are.same({ "Gloomfire bow", -id.Obj.RANGED_DARKBOW_T90 }, { shadowfall.weapon, shadowfall.sprite })
  end)

  it("lists each weapon special under Weapons by its weapon, with the special's name below, or by its key", function()
    local c = client({})
    function c.weapon(struct)
      if struct == "COMBATV2_ABILITY_WEAPON_INSTABILITY_COOLDOWN" then
        return { struct = struct, name = "Instability", icon = -51856, weapon = "Fractured Staff of Armadyl" }
      end
    end
    local book = abilitybook.create(c)
    readAll(book)
    local staff = rowFor(book, "WEAPON_INSTABILITY")
    local shown = { staff.name, staff.subtitle, staff.sprite, staff.source }
    assert.are.same({ "Fractured Staff of Armadyl", "Instability", -51856, "Weapons" }, shown)
    assert.are.equal("Fractured Staff of Armadyl", book.info().WEAPON_INSTABILITY.weapon)
    assert.are.equal("Igneous showdown", rowFor(book, "WEAPON_IGNEOUS_SHOWDOWN").name)
    local bolg = rowFor(book, "WEAPON_BALANCE_BY_FORCE")
    assert.are.same(
      { "Bow of the Last Guardian", "Balance by Force", id.Sprite.BUFF_ICON_BALANCE_BY_FORCE, "Weapons" },
      { bolg.name, bolg.subtitle, bolg.sprite, bolg.source }
    )
  end)

  it("lists Ammo in use under Weapons with no struct, which stays available once every book has read", function()
    local book = abilitybook.create(client({}))
    local row = rowFor(book, "AMMO_IN_USE")
    assert.are.same({ "Ammo in use", "Weapons", nil }, { row.name, row.source, row.struct })
    readAll(book)
    assert.is_not_nil(rowFor(book, "AMMO_IN_USE"))
    assert.is_true(book.available("AMMO_IN_USE"))
    assert.are.equal("Ammo in use", book.info().AMMO_IN_USE.name)
  end)

  it("stands a list of its own in until every book has read, and again when one does not", function()
    local c = client({})
    c.refuses = true
    local book = abilitybook.create(c)
    readAll(book)
    assert.are.equal(1, c.reads)
    for _, lists in pairs(presets.STYLES) do
      for _, keys in pairs(lists) do
        for _, key in ipairs(keys) do
          assert.is_not_nil(rowFor(book, key), key)
        end
      end
    end
    assert.is_true(book.available("MAGIC_GONE"))
    c.refuses = false
    book.retry()
    readAll(book)
    assert.is_false(book.available("MAGIC_GONE"))
  end)

  it("calls an ability gone only once every book has read, and weapon specials and items never", function()
    local book = abilitybook.create(client({ [MAGIC] = { entry("MAGIC_CHAIN", "Chain", 3) } }))
    local version = book.version()
    assert.is_true(book.available("MAGIC_GONE"))
    readAll(book)
    assert.are_not.equal(version, book.version())
    assert.is_false(book.available("MAGIC_GONE"))
    assert.is_true(book.available("MAGIC_CHAIN"))
    assert.is_true(book.available("WEAPON_ANYTHING"))
    assert.is_true(book.available("ITEM_ANYTHING"))
    assert.is_true(book.available("MAGIC_COMBAT_SPELL_SHARED"))
  end)

  it("takes a book none of whose abilities has a cooldown yet as unread, and reads again on retry", function()
    local c = client({ [MAGIC] = { entry("MAGIC_CHAIN", "Chain", 3) } })
    local uncooled = c.uncooled
    c.uncooled = setmetatable({}, {
      __index = function()
        return true
      end,
    })
    local book = abilitybook.create(c)
    readAll(book)
    assert.is_true(book.available("MAGIC_GONE"))
    c.uncooled = uncooled
    book.retry()
    readAll(book)
    assert.is_false(book.available("MAGIC_GONE"))
  end)

  it("lists what each form of an ability needs for src/track/unlocks, and nothing for a spell or a weapon", function()
    local book = abilitybook.create(client({
      [MELEE] = { entry("ATTACK_BLADED_DIVE", "Bladed Dive", 7, 65), entry("ATTACK_DIVE", "Dive", 8, 30) },
    }))
    readAll(book)
    assert.are.same({
      { struct = "ATTACK_BLADED_DIVE", level = 65, name = "Bladed Dive" },
      { struct = "ATTACK_DIVE", level = 30, name = "Dive" },
    }, rowFor(book, "ATTACK_BLADED_DIVE").structs)
    assert.is_nil(rowFor(book, "MAGIC_SMOKE_CLOUD").structs)
    assert.is_nil(rowFor(book, "WEAPON_INSTABILITY").structs)
  end)
end)
