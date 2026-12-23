local abilitybook = require("src/track/abilitybook")
local presets = require("src/data/presets")

-- The names of the books src/track/abilitybook asks for, in order.
local MELEE = "COMBATV2_ABILITIES_MELEE_ABILITY_DISPLAY_LIST"
local MAGIC = "COMBATV2_ABILITIES_MAGIC_ABILITY_DISPLAY_LIST"
local BOOKS = 6 + 3 -- and a call for each spellbook

local function entry(struct, name, icon, level)
  return { struct = "COMBATV2_ABILITY_" .. struct, name = name, icon = icon, level = level }
end

-- A client whose books hold books, { [enum] = entries }, and one filler ability each otherwise. reads counts them.
-- levels holds the level in each skill, varbits the base var of each unlock varbit, vars each var's value.
local function client(books)
  local c = { reads = 0, refuses = false, uncooled = {}, levels = {}, varbits = {}, vars = {} }
  function c.level(skill)
    return c.levels[skill]
  end
  function c.varbit(name)
    return c.varbits[name] and { base = c.varbits[name], mask = 1 }
  end
  function c.var(name)
    return c.vars[name]
  end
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
      assert.are.equal(math.min(i, 6), c.reads)
    end
    assert.is_false(book.step())
    book.retry()
    book.step()
    assert.are.equal(6, c.reads)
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
    local dive = { { name = "Bladed Dive", icon = 13 }, { name = "Dive", icon = 14 } }
    assert.are.same(dive, rowFor(book, "ATTACK_BLADED_DIVE").forms)
    assert.are.same(dive, book.info().ATTACK_BLADED_DIVE.forms)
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

  it("calls an ability gone only once every book has read, and weapon specials never", function()
    local book = abilitybook.create(client({ [MAGIC] = { entry("MAGIC_CHAIN", "Chain", 3) } }))
    local version = book.version()
    assert.is_true(book.available("MAGIC_GONE"))
    readAll(book)
    assert.are_not.equal(version, book.version())
    assert.is_false(book.available("MAGIC_GONE"))
    assert.is_true(book.available("MAGIC_CHAIN"))
    assert.is_true(book.available("WEAPON_ANYTHING"))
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

  it(
    "leaves out an ability below its level until the skill reaches it, keeping one whose level does not read",
    function()
      local c = client({
        [MAGIC] = { entry("MAGIC_SUNSHINE", "Sunshine", 3, 80), entry("MAGIC_CHAIN", "Chain", 4) },
        [MELEE] = {
          entry("STRENGTH_BERSERK", "Berserk", 5, 80),
          entry("ATTACK_FLURRY", "Flurry", 6, 30),
          entry("ATTACK_BLADED_DIVE", "Bladed Dive", 7, 60),
          entry("ATTACK_DIVE", "Dive", 8, 15),
        },
      })
      c.levels = { MAGIC = 79, ATTACK = 20 }
      local book = abilitybook.create(c)
      assert.is_true(book.unlocked("MAGIC_SUNSHINE"))
      readAll(book)
      -- Dive and Bladed Dive share a tile, which the lower of their levels unlocks.
      assert.are.same({ false, true, true, false, true }, {
        book.unlocked("MAGIC_SUNSHINE"),
        book.unlocked("MAGIC_CHAIN"),
        book.unlocked("STRENGTH_BERSERK"),
        book.unlocked("ATTACK_FLURRY"),
        book.unlocked("ATTACK_BLADED_DIVE"),
      })
      local version = book.lockVersion()
      assert.is_false(book.relock())
      c.levels.MAGIC = 80
      assert.is_true(book.relock())
      assert.are.same({ true, false }, { book.unlocked("MAGIC_SUNSHINE"), version == book.lockVersion() })
    end
  )

  it("leaves out an ability whose unlock var reads 0, named by its struct or its key, and watches its base", function()
    local c = client({
      [MAGIC] = { entry("MAGIC_MAGMA_TEMPEST_REVOLUTION", "Magma Tempest", 3), entry("MAGIC_SUNSHINE", "Sunshine", 4) },
      [MELEE] = { entry("STRENGTH_CHAOS_ROAR", "Chaos Roar", 5) },
    })
    c.varbits = {
      COMBATV2_ABILITY_MAGIC_MAGMA_TEMPEST_UNLOCKED = "COMBATV2_ABILITY_UNLOCKED",
      COMBATV2_ABILITY_STRENGTH_CHAOS_ROAR_UNLOCKED = "COMBATV2_ABILITY_UNLOCKED",
      COMBATV2_ABILITY_MAGIC_GREATER_SUNSHINE_UNLOCKED = "COMBATV2_ABILITY_UNLOCKED",
    }
    c.vars = { COMBATV2_ABILITY_MAGIC_MAGMA_TEMPEST_UNLOCKED = 0, COMBATV2_ABILITY_MAGIC_GREATER_SUNSHINE_UNLOCKED = 0 }
    local book = abilitybook.create(c)
    readAll(book)
    assert.are.same(
      { false, true, true },
      { book.unlocked("MAGIC_MAGMA_TEMPEST"), book.unlocked("STRENGTH_CHAOS_ROAR"), book.unlocked("MAGIC_SUNSHINE") }
    )
    assert.are.same({ true, false }, { book.watches("COMBATV2_ABILITY_UNLOCKED"), book.watches("LIFEPOINTS") })
    c.vars.COMBATV2_ABILITY_MAGIC_MAGMA_TEMPEST_UNLOCKED = 1
    book.relock()
    assert.is_true(book.unlocked("MAGIC_MAGMA_TEMPEST"))
    assert.is_true(book.unlocked("WEAPON_INSTABILITY"))
    assert.is_true(book.unlocked("MAGIC_COMBAT_SPELL_SHARED"))
  end)

  it("gives Surge or Escape one charge while its codex's var reads 0, and watches the var's base", function()
    local c = client({})
    c.varbits = {
      DINO_AGILITY_DOUBLE_SURGE_UNLOCKED = "DINO_AGILITY_VARP",
      DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = "DINO_AGILITY_VARP",
    }
    c.vars = { DINO_AGILITY_DOUBLE_SURGE_UNLOCKED = 1, DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = 0 }
    local book = abilitybook.create(c)
    assert.is_false(book.oneCharge("RANGED_ESCAPE"))
    readAll(book)
    assert.are.same({ false, true }, { book.oneCharge("MAGIC_SURGE"), book.oneCharge("RANGED_ESCAPE") })
    assert.is_true(book.watches("DINO_AGILITY_VARP"))
    c.vars.DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED = 1
    book.relock()
    assert.is_false(book.oneCharge("RANGED_ESCAPE"))
  end)
end)
