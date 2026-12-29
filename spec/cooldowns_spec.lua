local bufftimes = require("src/track/bufftimes")
local cooldowns = require("src/track/cooldowns")
local frames = require("src/track/frames")
local ids = require("src/data/ids")
local prayers = require("src/track/prayers")
local presets = require("src/data/presets")
local unlocks = require("src/track/unlocks")

local CB = "COMBATV2_COOLDOWN_MAGIC_CONCENTRATED_BLAST"
local DB = "COMBATV2_COOLDOWN_MAGIC_DRAGON_BREATH"
local BLAST = { key = "MAGIC_GREATER_CONCENTRATED_BLAST", name = "Concentrated Blast", icon = 13309 }

local function noAbility()
  return nil
end
local function blast()
  return BLAST
end

-- Fires an ability whose cooldown runs from tick start for length ticks.
local function fire(tracker, varStem, start, length)
  tracker.onVar(varStem .. "_START", start - 50, start)
  tracker.onVar(varStem .. "_END", start - 40, start + length)
end

local function justUsedChanged(tracker)
  tracker.onVar("COMBATV2_JUST_USED_ABILITY", 14730, 45450)
end

describe("cooldowns.loadVars", function()
  it("lists each ability's vars, a second charge's, a weapon special's under its prefix, none for ammo", function()
    local rows = { { key = "MAGIC_SURGE" }, { key = "WEAPON_INSTABILITY" } }
    rows[3], rows[4] = { key = "WEAPON_NECRO_RASIAL_ARMGUARD_T95" }, { key = "AMMO_IN_USE", untimed = true }
    assert.are.same({
      "COMBATV2_COOLDOWN_MAGIC_SURGE_START",
      "COMBATV2_COOLDOWN_MAGIC_SURGE_END",
      "COMBATV2_COOLDOWN_MAGIC_SURGE_CHARGE2_START",
      "COMBATV2_COOLDOWN_MAGIC_SURGE_CHARGE2_END",
      "COMBATV2_ABILITY_WEAPON_COOLDOWN_INSTABILITY_START",
      "COMBATV2_ABILITY_WEAPON_COOLDOWN_INSTABILITY_END",
      "COMBATV2_COOLDOWN_WEAPON_NECRO_RASIAL_ARMGUARD_T95_START",
      "COMBATV2_COOLDOWN_WEAPON_NECRO_RASIAL_ARMGUARD_T95_END",
    }, cooldowns.loadVars(rows))
  end)
end)

describe("cooldowns.tracker", function()
  it("gives the seconds left at each server tick and turns ready at the end", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    tracker.onTick(noAbility)
    local tile = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1]
    assert.is_false(tile.ready)
    assert.are.equal(4.8, tile.remaining)
    for _ = 1, 8 do
      tracker.onTick(noAbility)
    end
    assert.is_true(tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].ready)
  end)

  it("keeps its clock when another ability shortens a running cooldown, moving its start back", function()
    local SNIPE = "COMBATV2_COOLDOWN_RANGED_SNIPE"
    local tracker = cooldowns.tracker()
    fire(tracker, SNIPE, 1000, 100)
    for _ = 1, 10 do
      tracker.onTick(noAbility)
    end
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 1000, 1010)
    fire(tracker, "COMBATV2_COOLDOWN_RANGED_PIERCING_SHOT", 1010, 5)
    tracker.onVar(SNIPE .. "_START", 1000, 992)
    tracker.onVar(SNIPE .. "_END", 1100, 1092)
    justUsedChanged(tracker)
    local learned = tracker.onTick(function()
      return { key = "RANGED_PIERCING", name = "Piercing Shot", icon = 23727 }
    end)
    local tiles = tracker.tiles({ "RANGED_SNIPE", "RANGED_PIERCING_SHOT" }, {})
    assert.are.same({ 48.6, 60, 2.4 }, { tiles[1].remaining, tiles[1].cooldown, tiles[2].remaining })
    assert.are.equal("RANGED_PIERCING_SHOT", learned.key)
  end)

  it("takes the clock of a world whose ticks run behind from the next global cooldown", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 5000, 9)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 5000, 1000)
    fire(tracker, DB, 1000, 12)
    assert.are.equal(7.2, tracker.tiles({ "MAGIC_DRAGON_BREATH" }, {})[1].remaining)
  end)

  it("reports a change once after a cooldown or weapon style var changes, and not after other vars", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    assert.is_true(tracker.changed())
    assert.is_false(tracker.changed())
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 1, 8)
    assert.is_true(tracker.changed())
    tracker.onVar("SA_ENERGY", 0, 100)
    assert.is_false(tracker.changed())
  end)

  it("follows the combat style of the latest started cooldown, skipping style-free ones", function()
    local tracker = cooldowns.tracker()
    assert.is_nil(tracker.style())
    fire(tracker, CB, 1000, 9)
    assert.are.equal("magic", tracker.style())
    fire(tracker, "COMBATV2_COOLDOWN_STRENGTH_DESTROY", 1001, 25)
    assert.are.equal("melee", tracker.style())
    fire(tracker, "COMBATV2_COOLDOWN_DEFENCE_RESONANCE", 1002, 50)
    assert.are.equal("melee", tracker.style())
  end)

  it("readies an ability a reset sets to 0 and keeps the clock through the global cooldown going to 0", function()
    local TSUNAMI = "COMBATV2_COOLDOWN_MAGIC_TSUNAMI"
    local tracker = cooldowns.tracker()
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
    fire(tracker, CB, 1000, 100)
    fire(tracker, TSUNAMI, 1000, 100)
    tracker.onTick(noAbility)
    tracker.onVar(TSUNAMI .. "_START", 1000, 0)
    tracker.onVar(TSUNAMI .. "_END", 1100, 0)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 1000, 0)
    tracker.onTick(noAbility)
    local tiles = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST", "MAGIC_TSUNAMI" }, {})
    assert.are.same({ 58.8, true }, { tiles[1].remaining, tiles[2].ready })
    assert.is_nil(tiles[2].cooldown)
    assert.is_nil(tracker.globalCooldown())
  end)

  it("gives each tile its cooldown length in seconds once the ability has fired", function()
    local tracker = cooldowns.tracker()
    assert.is_nil(tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].cooldown)
    fire(tracker, CB, 1000, 25)
    tracker.onTick(noAbility)
    assert.are.equal(15, tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].cooldown)
  end)

  it("tracks each weapon special's cooldown on its own tile", function()
    local tracker = cooldowns.tracker()
    fire(tracker, "COMBATV2_ABILITY_WEAPON_COOLDOWN_INSTABILITY", 1000, 100)
    fire(tracker, "COMBATV2_COOLDOWN_WEAPON_NECRO_RASIAL_ARMGUARD_T95", 1000, 50)
    tracker.onTick(noAbility)
    local tiles = tracker.tiles({ "WEAPON_INSTABILITY", "WEAPON_NECRO_RASIAL_ARMGUARD_T95" }, {})
    assert.are.same({ 59.4, 29.4 }, { tiles[1].remaining, tiles[2].remaining })
  end)

  it("marks the weapon special and special attack tiles as items, and no ability's", function()
    local tiles = cooldowns.tracker().tiles({ "WEAPON_INSTABILITY", "CONSTITUTION_SPECIAL_ATTACK", "MAGIC_SURGE" }, {})
    assert.are.same({ true, true, false }, { tiles[1].item, tiles[2].item, tiles[3].item })
    assert.are.equal("Spec", tiles[2].short)
  end)

  it("shows Balance by Force's buff on its tile, which has no cooldown", function()
    local running = { sprite = id.Sprite.BUFF_ICON_BALANCE_BY_FORCE, text = "25" }
    local function buffs(sprite)
      return sprite == running.sprite and running or nil
    end
    local tile = cooldowns.tracker().tiles({ "WEAPON_BALANCE_BY_FORCE" }, {}, nil, nil, nil, buffs)[1]
    assert.are.same({ true, "25" }, { tile.ready, tile.buff and tile.buff.text })
  end)

  it("shows the Omni guard's Death Essence, which the buff bar shows as the guard, on its tile", function()
    local running = { sprite = -id.Obj.NECRO_RASIAL_ARMGUARD_T95, text = "30" }
    local function buffs(sprite)
      return sprite == running.sprite and running or nil
    end
    local tile = cooldowns.tracker().tiles({ "WEAPON_NECRO_RASIAL_ARMGUARD_T95" }, {}, nil, nil, nil, buffs)[1]
    assert.are.equal(running, tile.buff)
  end)

  it("carries the time Bloat has left on the target on its tile", function()
    local bloated = { sprite = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED, text = "18" }
    local function debuffs(sprite)
      return sprite == bloated.sprite and bloated or nil
    end
    local keys = { "NECROMANCY_BLOAT", "NECROMANCY_SOUL_SAP" }
    local tiles = cooldowns.tracker().tiles(keys, {}, nil, nil, nil, nil, debuffs)
    assert.are.same({ bloated, nil }, { tiles[1].debuff, tiles[2].debuff })
  end)

  it("says whether an effect kept up is on, ending or missing, and a debuff's only with a target to have it", function()
    local tracker = cooldowns.tracker()
    local on = {}
    local function found(sprite)
      return on[sprite]
    end
    local function upkeep(key, buffs, debuffs)
      return tracker.tiles({ key }, {}, nil, nil, nil, buffs, debuffs)[1].upkeep
    end
    for key, sprite in pairs({
      NECROMANCY_BLOAT = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED,
      MAGIC_COMBUST = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST,
      ITEM_VULNERABILITY_BOMB = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63,
    }) do
      on[sprite] = nil
      assert.are.same({ nil, "missing" }, { upkeep(key), upkeep(key, nil, found) }, key)
      on[sprite] = { sprite = sprite, text = "18", highlight = false }
      assert.are.equal("on", upkeep(key, nil, found))
      on[sprite].highlight = true
      assert.are.equal("ending", upkeep(key, nil, found))
    end
    tracker.seed(presets.INFO)
    local ARMY, KEY = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP, "NECROMANCY_CONJURE_UNDEAD_ARMY"
    assert.are.same({ nil, "missing" }, { upkeep(KEY), upkeep(KEY, found) })
    on[ARMY] = { sprite = ARMY, text = "52", stacks = "3/4", partial = true, highlight = false }
    assert.are.equal("missing", upkeep(KEY, found))
    on[ARMY].partial = false
    assert.are.equal("on", upkeep(KEY, found))
    -- An ability with nothing to keep up says nothing.
    assert.is_nil(upkeep("NECROMANCY_SOUL_SAP", found, found))
  end)

  it("shows the Eldritch crossbow's Split Soul buff on its tile", function()
    local running = { sprite = id.Sprite.BUFF_ICON_NECROMANCY_SPLIT_SOUL, text = "12" }
    local function buffs(sprite)
      return sprite == running.sprite and running or nil
    end
    assert.are.equal(running, cooldowns.tracker().tiles({ "WEAPON_SPLIT_SOUL" }, {}, nil, nil, nil, buffs)[1].buff)
  end)

  it("shows a potion's buff on its tile in any dose, flask or salve, and one with no value as on", function()
    local running = {}
    local function tile(key, icon)
      local tracker = cooldowns.tracker()
      return tracker.tiles({ key }, { [key] = icon, [icon] = {} }, nil, nil, nil, function(sprite)
        return running[sprite]
      end)[1]
    end
    local elder, overloaded = -id.Obj._6DOSECOMBOELDEROVERLOAD, id.Sprite.COMBAT_ICON_BUFF_0
    running[elder], running[overloaded] = { sprite = elder, text = "5m" }, { sprite = overloaded, text = "3m" }
    for key, text in pairs({
      ITEM_ELDER_OVERLOAD_POTION = "5m",
      ITEM_ELDER_OVERLOAD_SALVE = "5m",
      ITEM_OVERLOAD = "3m",
      ITEM_OVERLOAD_FLASK = "3m",
    }) do
      local shown = tile(key, -7)
      assert.are.same({ text, -7 }, { shown.buff.text, shown.icon }, key)
      assert.is_nil(shown.on)
    end
    assert.is_nil(tile("ITEM_SHARK", -7).on)
    running[-7] = { sprite = -7 }
    local book = tile("ITEM_SCRIPTURE_OF_JAS", -7)
    assert.are.same({ true, nil }, { book.on, book.buff })
  end)

  it("gives a tile the larger picture of its icon, and none while its slot shows another", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ CURSE_SOULSPLIT = { name = "Soul Split", icon = 26033, large = 3719 } })
    -- A name saved from an earlier session has no picture, and keeps this one.
    tracker.seed({ CURSE_SOULSPLIT = { name = "Soul Split", icon = 26033 } })
    local function large(slots)
      return tracker.tiles({ "CURSE_SOULSPLIT" }, slots)[1].large
    end
    assert.are.equal(3719, large({}))
    assert.is_nil(large({ CURSE_SOULSPLIT = 26021 }))
  end)

  it("says which prayers are on, and that the tiles changed as one goes on or off", function()
    local vars = { CURSE_SOULSPLIT = 0 }
    local tracker = cooldowns.tracker(
      nil,
      nil,
      prayers.create({
        varbit = function(name)
          return vars[name] and { base = "CURSES_ON", mask = 1 }
        end,
        var = function(name)
          return vars[name]
        end,
      })
    )
    local function on()
      local tiles = tracker.tiles({ "CURSE_SOULSPLIT", "MAGIC_SURGE" }, {})
      return { split = tiles[1].on, surge = tiles[2].on }
    end
    assert.are.same({ split = false }, on())
    assert.is_false(tracker.changed())
    vars.CURSE_SOULSPLIT = 1
    tracker.onVar("CURSES_ON", 0, 1)
    assert.is_true(tracker.changed())
    assert.are.same({ split = true }, on())
    tracker.onVar("LASTCASTSPELL", 0, 1)
    assert.is_false(tracker.changed())
  end)

  describe("the special attack tile", function()
    local SPECIAL = "CONSTITUTION_SPECIAL_ATTACK"
    local EZK = { id = 1, name = "Augmented Ek-ZekKil", lower = "augmented ek-zekkil" }
    local STAFF = { id = 2, lower = "augmented fractured staff of armadyl" }
    local BOW = { id = 3, lower = "augmented bow of the last guardian" }
    local function special()
      return { key = SPECIAL, name = "Weapon Special Attack", icon = 26105 }
    end
    local function use(tracker, stem, start)
      if stem ~= nil then
        fire(tracker, stem, start, 100)
      end
      justUsedChanged(tracker)
      return tracker.onTick(special)
    end
    local function tile(tracker)
      return tracker.tiles({ SPECIAL }, {})[1]
    end

    it("counts the special of the weapon worn now", function()
      local tracker = cooldowns.tracker()
      tracker.wear({ EZK })
      assert.is_nil(use(tracker, "COMBATV2_ABILITY_WEAPON_COOLDOWN_IGNEOUS_SHOWDOWN", 1000))
      assert.are.equal(59.4, tile(tracker).remaining)
      tracker.wear({ STAFF })
      assert.is_true(tile(tracker).ready)
      tracker.wear({ EZK })
      assert.are.equal(59.4, tile(tracker).remaining)
    end)

    it("shows ready for a weapon whose special starts no cooldown", function()
      local tracker = cooldowns.tracker()
      tracker.wear({ EZK })
      use(tracker, "COMBATV2_ABILITY_WEAPON_COOLDOWN_IGNEOUS_SHOWDOWN", 1000)
      tracker.wear({ BOW })
      use(tracker, nil)
      assert.is_true(tile(tracker).ready)
    end)

    it("shows the running buff of the worn weapon's special, and no other weapon's", function()
      local tracker = cooldowns.tracker()
      tracker.seed({
        WEAPON_BALANCE_BY_FORCE = { name = "Balance by Force", weapon = "Bow of the Last Guardian" },
        WEAPON_INSTABILITY = { name = "Instability", weapon = "Fractured Staff of Armadyl" },
      })
      local running = { sprite = id.Sprite.BUFF_ICON_BALANCE_BY_FORCE, text = "25" }
      local function buffs(sprite)
        return sprite == running.sprite and running or nil
      end
      local function shown()
        return tracker.tiles({ SPECIAL }, {}, nil, nil, nil, buffs)[1].buff
      end
      assert.is_nil(shown())
      tracker.wear({ BOW })
      use(tracker, nil)
      assert.are.equal(running, shown())
      assert.are.equal(running, tracker.buff(SPECIAL, buffs))
      tracker.wear({ STAFF })
      assert.is_nil(shown())
    end)

    it("redraws only when the worn weapons change", function()
      local tracker = cooldowns.tracker()
      local worn = { EZK }
      tracker.wear(worn)
      assert.is_true(tracker.changed())
      tracker.wear(worn)
      assert.is_false(tracker.changed())
      tracker.wear({ STAFF })
      assert.is_true(tracker.changed())
    end)

    it("finds the worn weapon's special by its name before its first use", function()
      local tracker = cooldowns.tracker()
      tracker.seed({ WEAPON_INSTABILITY = { name = "Instability", weapon = "Fractured Staff of Armadyl" } })
      tracker.seedVar("COMBATV2_ABILITY_WEAPON_COOLDOWN_INSTABILITY_START", 980)
      tracker.seedVar("COMBATV2_ABILITY_WEAPON_COOLDOWN_INSTABILITY_END", 1080)
      tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
      tracker.wear({ STAFF })
      assert.are.equal(48, tile(tracker).remaining)
      tracker.wear({ BOW })
      assert.is_true(tile(tracker).ready)
    end)
  end)

  it("keeps a cooldown running at load ready when another resets before the clock starts", function()
    local tracker = cooldowns.tracker()
    tracker.seedVar(CB .. "_START", 990)
    tracker.seedVar(CB .. "_END", 1010)
    tracker.onVar("COMBATV2_COOLDOWN_MAGIC_TSUNAMI_START", 980, 0)
    tracker.onVar("COMBATV2_COOLDOWN_MAGIC_TSUNAMI_END", 1080, 0)
    assert.is_true(tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].ready)
  end)

  it("counts cooldowns already running at load from the next global cooldown, without moving the clock", function()
    local tracker = cooldowns.tracker()
    tracker.seedVar(CB .. "_START", 990)
    tracker.seedVar(CB .. "_END", 1010)
    assert.is_true(tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].ready)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
    assert.are.equal(6, tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].remaining)
    justUsedChanged(tracker)
    assert.is_nil(tracker.onTick(blast))
  end)

  it(
    "counts an Essence of Finality special's cooldown on its own tile, leaving the stored special's unnamed",
    function()
      local tracker = cooldowns.tracker()
      fire(tracker, "COMBATV2_COOLDOWN_WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70", 1000, 50)
      justUsedChanged(tracker)
      local learned = tracker.onTick(function()
        return { key = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET", name = "Essence of Finality", icon = 10231 }
      end)
      local essence = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
      assert.are.same({ key = essence, name = "Essence of Finality", icon = 10231 }, learned)
      local tiles = tracker.tiles({ essence, "WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70" }, {})
      assert.are.same({ "Essence of Finality", 29.4, 30 }, { tiles[1].name, tiles[1].remaining, tiles[1].cooldown })
      assert.are.equal("Necro Underworld Armguard T70", tiles[2].name)
    end
  )

  it("keeps an Essence of Finality cooldown to the weapon style it was used in", function()
    local essence = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
    local function used()
      return { key = essence, name = "Essence of Finality", icon = 10231 }
    end
    local function ready(tracker)
      return tracker.tiles({ essence }, {})[1].ready
    end
    local tracker = cooldowns.tracker()
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 7, 37)
    fire(tracker, "COMBATV2_COOLDOWN_WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70", 1000, 50)
    justUsedChanged(tracker)
    tracker.onTick(used)
    assert.is_false(ready(tracker))
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 37, 1)
    assert.is_true(ready(tracker))
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 1, 37)
    assert.is_false(ready(tracker))
    -- A use that starts no cooldown shows the amulet worn now has none.
    justUsedChanged(tracker)
    tracker.onTick(used)
    assert.is_true(ready(tracker))
  end)

  it("keeps an Essence of Finality cooldown that started before the weapon style was known", function()
    local essence = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
    local tracker = cooldowns.tracker()
    fire(tracker, "COMBATV2_COOLDOWN_WEAPON_NECRO_UNDERWORLD_ARMGUARD_T70", 1000, 50)
    justUsedChanged(tracker)
    tracker.onTick(function()
      return { key = essence, name = "Essence of Finality", icon = 10231 }
    end)
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 7, 37)
    assert.is_false(tracker.tiles({ essence }, {})[1].ready)
  end)

  describe("the Essence of Finality tile", function()
    local ESSENCE = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
    local RAIN = "COMBATV2_ABILITY_WEAPON_COOLDOWN_CRYSTAL_RAIN"
    local RED, BLUE = { item = 51051 }, { item = 51053 }
    -- Uses the worn amulet's special at tick start, which starts the cooldown var stem, or none for nil.
    local function use(tracker, stem, start)
      if stem ~= nil then
        fire(tracker, stem, start, 50)
      end
      tracker.onVar("COMBATV2_JUST_USED_ABILITY", 11748, 11748)
      tracker.onTick(function()
        return { key = ESSENCE, name = "Essence of Finality", icon = 10231 }
      end)
    end
    local function ready(tracker)
      return tracker.tiles({ ESSENCE }, {})[1].ready
    end

    it("takes a second use in a row, which the client sends with the same value, as a new special", function()
      local tracker = cooldowns.tracker()
      tracker.wear(nil, RED)
      use(tracker, RAIN, 1000)
      assert.is_false(ready(tracker))
      use(tracker, nil)
      assert.is_true(ready(tracker))
    end)

    it("keeps each amulet's cooldown to itself", function()
      local tracker = cooldowns.tracker()
      tracker.onVar("COMBATV2_MAINHAND_STYLE", 7, 8)
      tracker.wear(nil, RED)
      use(tracker, RAIN, 1000)
      tracker.wear(nil, BLUE)
      assert.is_true(ready(tracker))
      tracker.wear(nil, RED)
      assert.is_false(ready(tracker))
    end)

    it(
      "files a special used on the tick of a swap under the amulet known to hold it, or else the one put on",
      function()
        local STORM = "COMBATV2_ABILITY_WEAPON_COOLDOWN_BALANCED_STRIKE"
        local tracker = cooldowns.tracker()
        tracker.wear(nil, RED)
        tracker.onTick(function() end)
        tracker.wear(nil, BLUE)
        use(tracker, RAIN, 1000)
        assert.is_false(ready(tracker))
        tracker.wear(nil, RED)
        use(tracker, STORM, 1010)
        assert.is_false(ready(tracker))
        -- Red's special again, with Blue put on before the tick ends.
        tracker.wear(nil, BLUE)
        use(tracker, STORM, 1100)
        assert.is_true(ready(tracker))
        tracker.wear(nil, RED)
        assert.is_false(ready(tracker))
      end
    )

    it("takes two amulets of one colour as swapped once one uses the other's special", function()
      local first, second = { item = 50467 }, { item = 50467 }
      local tracker = cooldowns.tracker()
      tracker.wear(nil, first)
      use(tracker, RAIN, 1000)
      tracker.wear(nil, second)
      use(tracker, nil)
      -- The first is on again, though the second was still followed.
      use(tracker, RAIN, 1060)
      assert.is_false(ready(tracker))
      tracker.wear(nil, first)
      assert.is_true(ready(tracker))
    end)

    it("counts only a weapon special's cooldown when another ability's starts on the same tick", function()
      local SURGE = "COMBATV2_COOLDOWN_MAGIC_SURGE"
      local tracker = cooldowns.tracker()
      fire(tracker, SURGE, 1000, 17)
      use(tracker, nil)
      assert.is_true(ready(tracker))
      fire(tracker, SURGE, 1020, 17)
      use(tracker, RAIN, 1020)
      assert.are.equal(29.4, tracker.tiles({ ESSENCE }, {})[1].remaining)
    end)
  end)

  it("shows the action bar slot an item sits in, as an item tile with a short name", function()
    local BOMB = -id.Obj.HERB_VULNERABILITY_BOMB
    local tracker = cooldowns.tracker()
    tracker.seed(presets.INFO)
    local tile = tracker.tiles({ "ITEM_VULNERABILITY_BOMB" }, { [BOMB] = { keybind = "c-V", usable = true } })[1]
    assert.are.same({ BOMB, "c-V", true, "Vuln", true }, {
      tile.icon,
      tile.keybind,
      tile.item,
      tile.short,
      tile.ready,
    })
  end)

  it("follows an item from one dose to the next, and shows it only while an action bar holds it", function()
    local FULL, HALF, KEY = -2434, -139, "ITEM_PRAYER_POTION"
    local tracker = cooldowns.tracker()
    tracker.seed({ [KEY] = { name = "Prayer potion", icon = FULL } })
    local slots = { [HALF] = { keybind = "s-1", usable = true }, [KEY] = HALF }
    local tile = tracker.tiles({ KEY }, slots)[1]
    assert.are.same({ "Prayer potion", HALF, "s-1", true }, { tile.name, tile.icon, tile.keybind, tile.item })
    assert.are.same({ true, true }, { tracker.onBar(KEY, slots), tracker.held(KEY, slots) })
    assert.are.same({ false, false }, { tracker.onBar(KEY, {}), tracker.held(KEY, {}) })
    assert.are.equal(FULL, tracker.tiles({ KEY }, {})[1].icon)
  end)

  it("ignores unchanged values and the global cooldown", function()
    local tracker = cooldowns.tracker()
    tracker.onVar(CB .. "_START", 1000, 1000)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
    justUsedChanged(tracker)
    assert.is_nil(tracker.onTick(blast))
  end)

  it("takes name and icon from the just-used ability on the tick a single cooldown starts", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    justUsedChanged(tracker)
    tracker.onTick(blast)
    local tile = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1]
    assert.are.equal("Concentrated Blast", tile.name)
    assert.are.equal(13309, tile.icon)
  end)

  it("leaves both unnamed when two cooldowns start on the same tick", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    fire(tracker, DB, 1000, 12)
    justUsedChanged(tracker)
    tracker.onTick(blast)
    local tiles = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST", "MAGIC_DRAGON_BREATH" }, {})
    assert.is_nil(tiles[1].icon)
    assert.is_nil(tiles[2].icon)
  end)

  it("names the cooldown matching the struct when several start on one tick", function()
    local tracker = cooldowns.tracker()
    fire(tracker, "COMBATV2_COOLDOWN_NECROMANCY_CONJURE_VENGEFUL_GHOST", 1000, 50)
    fire(tracker, "COMBATV2_COOLDOWN_NECROMANCY_COMMAND_VENGEFUL_GHOST", 1000, 25)
    justUsedChanged(tracker)
    tracker.onTick(function()
      return { key = "NECROMANCY_CONJURE_VENGEFUL_GHOST", name = "Conjure Vengeful Ghost", icon = 30080 }
    end)
    local tiles = tracker.tiles({ "NECROMANCY_CONJURE_VENGEFUL_GHOST", "NECROMANCY_COMMAND_VENGEFUL_GHOST" }, {})
    assert.are.equal(30080, tiles[1].icon)
    assert.is_nil(tiles[2].icon)
  end)

  it("reports the ability it learned on a tick", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    justUsedChanged(tracker)
    assert.are.same(
      { key = "MAGIC_CONCENTRATED_BLAST", name = "Concentrated Blast", icon = 13309 },
      tracker.onTick(blast)
    )
    assert.is_nil(tracker.onTick(blast))
  end)

  it("shows saved names and icons before an ability fires this session", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ MAGIC_CONCENTRATED_BLAST = { name = "Concentrated Blast", icon = 13309 } })
    local tile = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1]
    assert.are.equal(13309, tile.icon)
    assert.is_true(tile.ready)
  end)

  it(
    "shows the special attack's key and queue on a worn weapon's special, an Essence of Finality's on one set to it",
    function()
      local stored = {}
      local tracker = cooldowns.tracker(function(key)
        return stored[key] == true
      end)
      tracker.seed({
        WEAPON_INSTABILITY = { name = "Instability", weapon = "Fractured Staff of Armadyl" },
        WEAPON_POWER_OF_DARKNESS = { name = "Power of Darkness", weapon = "Roar of Awakening" },
      })
      tracker.wear({ { id = 51856, lower = "augmented fractured staff of armadyl" } })
      local slots = {
        [id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7] = { keybind = "3", usable = true },
        [id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX] = { keybind = "4", usable = true },
      }
      local keys = {
        "CONSTITUTION_SPECIAL_ATTACK",
        "WEAPON_INSTABILITY",
        "WEAPON_POWER_OF_DARKNESS",
        "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET",
      }
      local function keybinds()
        local out = {}
        for i, tile in ipairs(tracker.tiles(keys, slots)) do
          out[i] = tile.keybind or "none"
        end
        return out
      end
      -- Whether each is marked as queued while the slot showing icon is.
      local function queued(icon)
        local out = {}
        for i, tile in ipairs(tracker.tiles(keys, slots, nil, icon)) do
          out[i] = tile.queued
        end
        return out
      end
      -- A special whose weapon is not worn has no key until the weapon is equipped.
      assert.are.same({ "3", "3", "none", "4" }, keybinds())
      assert.are.same({ true, true, false, false }, queued(id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7))
      assert.are.same({ false, false, false, true }, queued(id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX))
      local function usable(key)
        return tracker.tiles({ key }, slots)[1].usable
      end
      assert.are.same({ true, false }, { usable("WEAPON_INSTABILITY"), usable("WEAPON_POWER_OF_DARKNESS") })
      stored.WEAPON_INSTABILITY, stored.WEAPON_POWER_OF_DARKNESS = true, true
      assert.are.same({ "3", "4", "4", "4" }, keybinds())
      assert.are.same({ false, true, true, true }, queued(id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX))
      -- With no Essence of Finality on the bars, one set to it has no key that uses it.
      slots[id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_HYDRIX] = nil
      assert.are.same({ "3", "none", "none", "none" }, keybinds())
    end
  )

  it("gives a weapon special with no icon of its own its weapon's item once that weapon is worn", function()
    local tracker = cooldowns.tracker()
    local SPECIAL_ICON = id.Sprite.AIF_ATTRIB_CONSTITUTION_ICONS_1_7
    tracker.seed({
      WEAPON_SANGUINE_VOLLEY = { name = "Malachi's tooth", icon = SPECIAL_ICON, weapon = "Malachi's tooth" },
    })
    local function icon()
      return tracker.tiles({ "WEAPON_SANGUINE_VOLLEY" }, {})[1].icon
    end
    assert.are.equal(SPECIAL_ICON, icon())
    -- Worn or not, the Weapon Special Attack slot holds it.
    local function held()
      return {
        tracker.held("WEAPON_SANGUINE_VOLLEY", {}),
        tracker.held("WEAPON_SANGUINE_VOLLEY", { [SPECIAL_ICON] = {} }),
      }
    end
    assert.are.same({ false, true }, held())
    tracker.wear({ { id = 64191, lower = "malachi's tooth" } })
    assert.are.equal(-64191, icon())
    assert.are.same({ false, true }, held())
    tracker.wear({})
    assert.are.equal(-64191, icon())
  end)

  it("ignores a just-used ability that did not change on that tick", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    tracker.onTick(blast)
    assert.is_nil(tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, {})[1].icon)
  end)

  it("names an ability from its var with initials when no struct is known", function()
    local tracker = cooldowns.tracker()
    fire(tracker, DB, 1000, 12)
    local tile = tracker.tiles({ "MAGIC_DRAGON_BREATH" }, {})[1]
    assert.are.equal("Dragon Breath", tile.name)
    assert.are.equal("DB", tile.initials)
  end)

  it("shows the keybind of the bar slot whose icon matches", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    justUsedChanged(tracker)
    tracker.onTick(blast)
    local slots = { [13309] = { keybind = "Q", usable = true } }
    assert.are.equal("Q", tracker.tiles({ "MAGIC_CONCENTRATED_BLAST" }, slots)[1].keybind)
  end)

  it("marks a tile not usable while its bar slot shows the ability can't be cast", function()
    local tracker = cooldowns.tracker()
    tracker.seed({
      MAGIC_CONCENTRATED_BLAST = { name = "Concentrated Blast", icon = 13309 },
      MAGIC_DRAGON_BREATH = { name = "Dragon Breath", icon = 13310 },
    })
    local tiles = tracker.tiles({ "MAGIC_CONCENTRATED_BLAST", "MAGIC_DRAGON_BREATH" }, { [13309] = { usable = false } })
    assert.are.same({ false, true }, { tiles[1].usable, tiles[2].usable })
  end)

  it("builds tiles in the given order", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    fire(tracker, DB, 1001, 12)
    local tiles = tracker.tiles({ "MAGIC_DRAGON_BREATH", "MAGIC_CONCENTRATED_BLAST" }, {})
    assert.are.equal("MAGIC_DRAGON_BREATH", tiles[1].key)
    assert.are.equal("MAGIC_CONCENTRATED_BLAST", tiles[2].key)
  end)

  it("counts Dismember's MELEE_ cooldown as melee and defensives as no style", function()
    assert.are.same({ "melee", "melee" }, { cooldowns.styleOf("MELEE_DISMEMBER"), cooldowns.styleOf("ATTACK_FLURRY") })
    assert.is_nil(cooldowns.styleOf("DEFENCE_FREEDOM"))
  end)

  it("takes the name, icon and keybind of an upgraded form the action bar shows instead", function()
    local tracker = cooldowns.tracker()
    tracker.seed({
      MAGIC_SUNSHINE = {
        name = "Sunshine",
        icon = 20183,
        forms = {
          { name = "Sunshine", icon = 20183 },
          { name = "Greater Sunshine", icon = 20184 },
        },
      },
    })
    local tile = tracker.tiles({ "MAGIC_SUNSHINE" }, { [20184] = { keybind = "1", usable = true } })[1]
    assert.are.same({ "Greater Sunshine", 20184, "1" }, { tile.name, tile.icon, tile.keybind })
    tile = tracker.tiles({ "MAGIC_SUNSHINE" }, {})[1]
    assert.are.same({ "Sunshine", 20183 }, { tile.name, tile.icon })
  end)

  it("shows a conjure and its command as the one the action bar's slot holds, with its key and cooldown", function()
    local unlocked, locked = unlocks.create({}), {}
    function unlocked.unlocked(key)
      return not locked[key]
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    tracker.seed({
      NECROMANCY_CONJURE_PUTRID_ZOMBIE = { name = "Conjure Putrid Zombie", icon = 34173 },
      NECROMANCY_COMMAND_PUTRID_ZOMBIE = { name = "Command Putrid Zombie", icon = 34167 },
    })
    fire(tracker, "COMBATV2_COOLDOWN_NECROMANCY_CONJURE_PUTRID_ZOMBIE", 1000, 50)
    fire(tracker, "COMBATV2_COOLDOWN_NECROMANCY_COMMAND_PUTRID_ZOMBIE", 1000, 6)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", nil, 1000)
    local running = nil
    local function shown(slots)
      local out = {}
      for i, key in ipairs({ "NECROMANCY_COMMAND_PUTRID_ZOMBIE", "NECROMANCY_CONJURE_PUTRID_ZOMBIE" }) do
        local tile = tracker.tiles({ key }, slots, nil, nil, nil, function(sprite)
          return sprite == id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_PUTRID_ZOMBIE and running or nil
        end)[1]
        assert.are.equal(key, tile.key)
        out[i] = { tile.name, tile.icon, tile.keybind, tile.cooldown }
      end
      assert.are.same(out[1], out[2])
      return out[1]
    end
    local conjure = { "Conjure Putrid Zombie", 34173, "R", 30 }
    local command = { "Command Putrid Zombie", 34167, "R", 4 }
    assert.are.same(conjure, shown({ [34173] = { keybind = "R", usable = true } }))
    assert.are.same(command, shown({ [34167] = { keybind = "R", usable = true } }))
    -- The command keeps its own cooldown in sight while the spirit is up, whose time the spirits' tracker shows.
    local spirit = { sprite = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_PUTRID_ZOMBIE, text = "50" }
    local up = tracker.tiles({ "NECROMANCY_CONJURE_PUTRID_ZOMBIE" }, { [34167] = {} }, nil, nil, nil, function(sprite)
      return sprite == spirit.sprite and spirit or nil
    end)
    assert.is_nil(up[1].buff)
    -- With neither on a bar, the spirit's buff says which.
    assert.are.equal(conjure[1], shown({})[1])
    running = { sprite = 1, text = "50" }
    assert.are.equal(command[1], shown({})[1])
    locked.NECROMANCY_COMMAND_PUTRID_ZOMBIE = true
    assert.are.equal(conjure[1], shown({})[1])
    assert.are.equal(command[1], shown({ [34167] = {} })[1])
  end)

  it("keeps a seeded name when a later seed gives only an icon", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ MAGIC_SUNSHINE = { name = "Sunshine", icon = 20183 } })
    tracker.seed({ MAGIC_SUNSHINE = { icon = 20184 } })
    local tile = tracker.tiles({ "MAGIC_SUNSHINE" }, {})[1]
    assert.are.same({ "Sunshine", 20184 }, { tile.name, tile.icon })
  end)

  it("takes the style from the main-hand weapon, keeping it through an empty hand", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 8)
    assert.are.equal("ranged", tracker.style())
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 8, 7)
    assert.are.equal("ranged", tracker.style())
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 7, 6)
    assert.are.equal("melee", tracker.style())
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 6, 37)
    assert.are.equal("necromancy", tracker.style())
  end)

  it("falls back to the latest ability's style for an unknown weapon value", function()
    local tracker = cooldowns.tracker()
    tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 1)
    fire(tracker, "COMBATV2_COOLDOWN_STRENGTH_DESTROY", 1000, 9)
    assert.are.equal("magic", tracker.style())
    tracker.onVar("COMBATV2_MAINHAND_STYLE", 1, 99)
    assert.are.equal("melee", tracker.style())
  end)
end)

describe("cooldowns.baseKey", function()
  it("strips a second charge or recast stage and keeps other keys", function()
    assert.are.same({ "MAGIC_SURGE", "MELEE_DISMEMBER", "MAGIC_DRAGON_BREATH" }, {
      cooldowns.baseKey("MAGIC_SURGE_CHARGE2"),
      cooldowns.baseKey("MELEE_DISMEMBER_RECAST_2"),
      cooldowns.baseKey("MAGIC_DRAGON_BREATH"),
    })
  end)
end)

describe("cooldowns.tracker charges and recast stages", function()
  local SURGE = "COMBATV2_COOLDOWN_MAGIC_SURGE"
  local SCYTHE = "NECROMANCY_SPECTRAL_SCYTHE"

  local function ticks(tracker, n)
    for _ = 1, n do
      tracker.onTick(noAbility)
    end
  end

  local function surge(tracker)
    return tracker.tiles({ "MAGIC_SURGE" }, {})[1]
  end

  -- What a tile of tracker's says of its charges: { ready, seconds left, count, then the seconds left and the length
  -- of each }.
  local function chargeState(tile)
    local out = { tile.ready, tile.remaining or false, tile.count or false }
    for _, charge in ipairs(tile.charges) do
      out[#out + 1] = charge.remaining
      out[#out + 1] = charge.length
    end
    return out
  end

  it("stays ready with one charge left while the second recharges", function()
    local tracker = cooldowns.tracker()
    fire(tracker, SURGE .. "_CHARGE2", 43418, 17)
    tracker.onTick(noAbility)
    assert.are.same({ true, false, "1", 0, 10.2, 9.6, 10.2 }, chargeState(surge(tracker)))
    ticks(tracker, 16)
    assert.are.same({ true, false, "2", 0, 10.2, 0, 10.2 }, chargeState(surge(tracker)))
  end)

  it("cools down with no count to the first charge's return after both are used, as each recharges", function()
    local tracker = cooldowns.tracker()
    fire(tracker, SURGE .. "_CHARGE2", 43466, 17)
    tracker.onTick(noAbility)
    ticks(tracker, 4)
    fire(tracker, SURGE, 43471, 12)
    tracker.onVar(SURGE .. "_CHARGE2_END", 43483, 43488)
    tracker.onTick(noAbility)
    assert.are.same({ false, 6.6, false, 6.6, 10.2, 9.6, 10.2 }, chargeState(surge(tracker)))
    ticks(tracker, 11)
    assert.are.same({ true, false, "1", 0, 10.2, 3.0, 10.2 }, chargeState(surge(tracker)))
  end)

  it("times a recharge by its vars, as it takes twice as long without the Mobile perk or Shadow's Grace", function()
    local tracker = cooldowns.tracker()
    assert.is_nil(surge(tracker).cooldown)
    fire(tracker, SURGE .. "_CHARGE2", 43466, 34)
    tracker.onTick(noAbility)
    ticks(tracker, 4)
    assert.are.same({ true, false, "1", 0, 20.4, 17.4, 20.4 }, chargeState(surge(tracker)))
    assert.are.equal(21, surge(tracker).cooldown)
    -- The second charge used too: the first is back 34 ticks after its own use, and the second 34 after this one.
    fire(tracker, SURGE, 43471, 29)
    tracker.onVar(SURGE .. "_CHARGE2_END", 43500, 43505)
    tracker.onTick(noAbility)
    assert.are.same({ false, 16.8, false, 16.8, 20.4, 19.8, 20.4 }, chargeState(surge(tracker)))
    ticks(tracker, 28)
    assert.are.same({ true, false, "1", 0, 20.4, 3.0, 20.4 }, chargeState(surge(tracker)))
    ticks(tracker, 5)
    assert.are.same({ "2", 21 }, { surge(tracker).count, surge(tracker).cooldown })
  end)

  it("shows a player with one charge its cooldown as that charge's recharge, with no count", function()
    local unlocked = unlocks.create({})
    function unlocked.oneCharge(key)
      return key == "MAGIC_SURGE"
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    local ready = surge(tracker)
    assert.are.same({ true, nil, 1, 0 }, { ready.ready, ready.count, #ready.charges, ready.charges[1].remaining })
    fire(tracker, SURGE, 43418, 17)
    tracker.onTick(noAbility)
    assert.are.same({ false, 9.6, false, 9.6, 10.2 }, chargeState(surge(tracker)))
    assert.are.equal(11, surge(tracker).cooldown)
    local escape = tracker.tiles({ "RANGED_ESCAPE" }, {})[1]
    assert.are.same({ 2, "2" }, { #escape.charges, escape.count })
    assert.is_nil(tracker.tiles({ "MAGIC_BLAST" }, {})[1].charges)
  end)

  it("shows a locked ability only while an action bar holds it, in any form, as the player then has it", function()
    local unlocked = unlocks.create({})
    function unlocked.unlocked(key)
      return key ~= "MAGIC_SUNSHINE"
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    tracker.seed({ MAGIC_SUNSHINE = { name = "Sunshine", icon = 1, forms = { { name = "Greater", icon = 2 } } } })
    assert.are.same({ false, true, true, true }, {
      tracker.onBar("MAGIC_SUNSHINE", {}),
      tracker.onBar("MAGIC_SUNSHINE", { [1] = { keybind = "Q" } }),
      tracker.onBar("MAGIC_SUNSHINE", { [2] = { keybind = "Q" } }),
      tracker.onBar("MAGIC_CHAIN", {}),
    })
  end)

  it("says whether an action bar holds what a tile shows, in any form, as a conjure or as its command", function()
    local tracker = cooldowns.tracker(nil, unlocks.create({}))
    tracker.seed({
      MAGIC_SUNSHINE = { name = "Sunshine", icon = 1, forms = { { name = "Greater", icon = 2 } } },
      NECROMANCY_CONJURE_SKELETON_WARRIOR = { name = "Conjure", icon = 3 },
      NECROMANCY_COMMAND_SKELETON_WARRIOR = { name = "Command", icon = 4 },
    })
    local slot = { keybind = "Q" }
    local function held(key, slots)
      return tracker.held(key, slots)
    end
    assert.are.same({ false, true, true }, {
      held("MAGIC_SUNSHINE", { [3] = slot }),
      held("MAGIC_SUNSHINE", { [1] = slot }),
      held("MAGIC_SUNSHINE", { [2] = slot }),
    })
    assert.are.same({ false, true, true }, {
      held("NECROMANCY_CONJURE_SKELETON_WARRIOR", {}),
      held("NECROMANCY_CONJURE_SKELETON_WARRIOR", { [4] = slot }),
      held("NECROMANCY_COMMAND_SKELETON_WARRIOR", { [3] = slot }),
    })
    -- Ammo in use is no ability.
    assert.is_true(held(ids.AMMO_KEY, {}))
  end)

  it("takes the form the player has off the action bars, and the one a bar shows on them", function()
    local unlocked, greater = unlocks.create({}), nil
    function unlocked.greater()
      return greater
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    tracker.seed(presets.INFO)
    local base, great = table.unpack(presets.INFO.MAGIC_SUNSHINE.forms)
    local function shown(slots)
      local tile = tracker.tiles({ "MAGIC_SUNSHINE" }, slots or {})[1]
      return { tile.name, tile.icon }
    end
    assert.are.same({ "Sunshine", base.icon }, shown())
    greater = true
    assert.are.same({ "Greater Sunshine", great.icon }, shown())
    assert.are.same({ "Sunshine", base.icon }, shown({ [base.icon] = { keybind = "Q" } }))
    tracker.seed({ MAGIC_SUNSHINE = { struct = "MAGIC_SUNSHINE" } })
    assert.are.equal("MAGIC_SUNSHINE", tracker.structOf("MAGIC_SUNSHINE", base.icon))
    -- Learned from one character, for another without the codex.
    tracker.seed({ MAGIC_SUNSHINE = { name = "Greater Sunshine", icon = great.icon } })
    greater = false
    assert.are.same({ "Sunshine", base.icon }, shown())
    -- A cosmetic override keeps the look it was used with.
    tracker.seed({ MAGIC_SUNSHINE = { name = "Azure Sunshine", icon = 999 } })
    assert.are.same({ "Azure Sunshine", 999 }, shown())
  end)

  it("names the struct that describes the form a tile shows", function()
    local tracker = cooldowns.tracker()
    tracker.seed(presets.INFO)
    tracker.seed({ MELEE_DISMEMBER = { struct = "STRENGTH_DISMEMBER" } })
    local function described(key, form)
      return tracker.structOf(key, presets.INFO[key].forms[form].icon)
    end
    assert.are.same({
      "MAGIC_SUNSHINE",
      "MAGIC_SOLAR_CHARGE",
      "ATTACK_CHARGE_OVERRIDE",
      "STRENGTH_DISMEMBER",
      "MELEE_DISMEMBER_RECAST_1",
    }, {
      described("MAGIC_SUNSHINE", 1),
      described("MAGIC_SUNSHINE", 2),
      described("ATTACK_CHARGE", 2),
      described("MELEE_DISMEMBER", 1),
      described("MELEE_DISMEMBER", 2),
    })
    assert.are.equal("WEAPON_INSTABILITY", tracker.structOf("WEAPON_INSTABILITY", 5))
  end)

  it("describes a cosmetic override as the form the player has", function()
    local unlocked, greater = unlocks.create({}), true
    function unlocked.greater()
      return greater
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    tracker.seed(presets.INFO)
    assert.are.equal("MAGIC_GREATER_CHAIN", tracker.structOf("MAGIC_CHAIN", 999))
    greater = false
    assert.are.equal("MAGIC_CHAIN", tracker.structOf("MAGIC_CHAIN", 999))
  end)

  it("counts the stages of an ability up to the casts the player has unlocked", function()
    local unlocked = unlocks.create({})
    function unlocked.casts()
      return 2
    end
    local tracker = cooldowns.tracker(nil, unlocked)
    fire(tracker, "COMBATV2_COOLDOWN_" .. SCYTHE, 2000, 25)
    fire(tracker, "COMBATV2_COOLDOWN_" .. SCYTHE .. "_RECAST_1", 2000, 3)
    tracker.onVar("COMBATV2_ABILITY_" .. SCYTHE .. "_RECAST_1_ACTIVE", 0, 1)
    tracker.onTick(noAbility)
    assert.are.equal("2/2", tracker.tiles({ SCYTHE }, {})[1].count)
  end)

  it("counts each recast lockout down, then shows the open stage, then the main cooldown", function()
    local tracker = cooldowns.tracker()
    local function scythe()
      return tracker.tiles({ SCYTHE }, {})[1]
    end
    fire(tracker, "COMBATV2_COOLDOWN_" .. SCYTHE, 2000, 25)
    fire(tracker, "COMBATV2_COOLDOWN_" .. SCYTHE .. "_RECAST_1", 2000, 3)
    tracker.onVar("COMBATV2_ABILITY_" .. SCYTHE .. "_RECAST_1_ACTIVE", 0, 1)
    tracker.onTick(noAbility)
    local tile = scythe()
    assert.are.same({ false, 1.2, "2/3" }, { tile.ready, tile.remaining, tile.count })
    ticks(tracker, 2)
    tile = scythe()
    assert.are.same({ true, nil, "2/3" }, { tile.ready, tile.remaining, tile.count })
    fire(tracker, "COMBATV2_COOLDOWN_" .. SCYTHE .. "_RECAST_2", 2003, 3)
    tracker.onVar("COMBATV2_ABILITY_" .. SCYTHE .. "_RECAST_2_ACTIVE", 0, 1)
    tracker.onVar("COMBATV2_ABILITY_" .. SCYTHE .. "_RECAST_1_ACTIVE", 1, 0)
    ticks(tracker, 3)
    tile = scythe()
    assert.are.same({ true, "3/3" }, { tile.ready, tile.count })
    tracker.onVar("COMBATV2_ABILITY_" .. SCYTHE .. "_RECAST_2_ACTIVE", 1, 0)
    tracker.onTick(noAbility)
    tile = scythe()
    assert.are.same({ false, 10.8, nil, 15 }, { tile.ready, tile.remaining, tile.count, tile.cooldown })
  end)

  it("keeps Dismember's name when its cooldown starts beside a basic attack, which has none", function()
    local tracker = cooldowns.tracker()
    tracker.seed(presets.INFO)
    fire(tracker, "COMBATV2_COOLDOWN_MELEE_DISMEMBER", 3000, 40)
    justUsedChanged(tracker)
    local learned = tracker.onTick(function()
      return { key = "MELEE_BASIC_ATTACK", name = "Basic Attack", icon = 21235 }
    end)
    assert.is_nil(learned)
    local slots = { [21235] = { keybind = "1", usable = true }, [21239] = { keybind = "E", usable = true } }
    local tile = tracker.tiles({ "MELEE_DISMEMBER" }, slots)[1]
    assert.are.same({ "Dismember", 21239, "E" }, { tile.name, tile.icon, tile.keybind })
  end)

  it("names the cooldown every spell shares by the spell cast, one with a tile of its own too", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ MAGIC_SMOKE_CLOUD = { name = "Smoke Cloud", icon = 14771 } })
    fire(tracker, "COMBATV2_COOLDOWN_MAGIC_COMBAT_SPELL_SHARED", 3000, 5)
    justUsedChanged(tracker)
    local learned = tracker.onTick(function()
      return { key = "MAGIC_SMOKE_CLOUD", name = "Smoke Cloud", icon = 14771 }
    end)
    assert.are.same({ key = "MAGIC_COMBAT_SPELL_SHARED", name = "Smoke Cloud", icon = 14771 }, learned)
  end)

  it(
    "never names another ability's cooldown by a recast, a basic attack override or an ability with another key",
    function()
      for _, used in ipairs({ "MELEE_DISMEMBER_RECAST_1", "OVERRIDE_NECROMANCY_BASIC_ATTACK_WARPED", "ATTACK_DIVE" }) do
        local tracker = cooldowns.tracker()
        tracker.seed({ MELEE_DISMEMBER = { name = "Dismember" }, ATTACK_BLADED_DIVE = { name = "Bladed Dive" } })
        fire(tracker, SURGE, 3000, 17)
        justUsedChanged(tracker)
        assert.is_nil(tracker.onTick(function()
          return { key = used, name = "Other", icon = 1 }
        end))
      end
    end
  )

  it("names Dive's cooldown, which has Bladed Dive's key, when another starts on its tick", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ ATTACK_BLADED_DIVE = { name = "Bladed Dive" } })
    fire(tracker, SURGE, 3000, 17)
    fire(tracker, "COMBATV2_COOLDOWN_ATTACK_BLADED_DIVE", 3000, 30)
    justUsedChanged(tracker)
    local learned = tracker.onTick(function()
      return { key = "ATTACK_DIVE", name = "Dive", icon = 23714 }
    end)
    assert.are.same({ key = "ATTACK_BLADED_DIVE", name = "Dive", icon = 23714 }, learned)
  end)

  it("never names the cooldown every spell shares by a basic attack made on the tick it starts", function()
    local tracker = cooldowns.tracker()
    fire(tracker, "COMBATV2_COOLDOWN_MAGIC_COMBAT_SPELL_SHARED", 3000, 5)
    justUsedChanged(tracker)
    assert.is_nil(tracker.onTick(function()
      return { key = "MAGIC_BASIC_ATTACK", name = "Basic Attack", icon = 14700 }
    end))
  end)

  it("names Dismember from its first cast and keeps the name through its stages", function()
    local tracker = cooldowns.tracker()
    fire(tracker, "COMBATV2_COOLDOWN_MELEE_DISMEMBER", 3000, 40)
    fire(tracker, "COMBATV2_COOLDOWN_MELEE_DISMEMBER_RECAST_1", 3000, 3)
    justUsedChanged(tracker)
    tracker.onTick(function()
      return { key = "STRENGTH_DISMEMBER", name = "Dismember", icon = 21239 }
    end)
    ticks(tracker, 2)
    fire(tracker, "COMBATV2_COOLDOWN_MELEE_DISMEMBER_RECAST_2", 3003, 3)
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 44244, 52788)
    local learned = tracker.onTick(function()
      return { key = "MELEE_DISMEMBER_RECAST_1", name = "Slaughter", icon = 21362 }
    end)
    assert.is_nil(learned)
    local tile = tracker.tiles({ "MELEE_DISMEMBER" }, {})[1]
    assert.are.same({ "Dismember", 21239 }, { tile.name, tile.icon })
  end)
end)

describe("cooldowns.tracker spender tiles", function()
  local SOULS = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS"
  local NECROSIS = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS"
  local KEYS = { "NECROMANCY_VOLLEY_OF_SOULS", "NECROMANCY_FINGER_OF_DEATH" }

  local function tiles(spenders, lantern)
    local reads = { adrenaline = 0, spenders = spenders, lantern = lantern }
    local stacks = frames.resources(reads, { threshold = 50, ultimate = 100 }).byAbility
    return cooldowns.tracker().tiles(KEYS, {}, stacks)
  end

  it("counts souls on Volley of Souls and necrosis on Finger of Death, with their spender rows", function()
    local shown = tiles({ [SOULS] = 2, [NECROSIS] = 8 })
    assert.are.same({ "2", "8" }, { shown[1].count, shown[2].count })
    assert.are.same({ 3, 0 }, { shown[1].stacks.max, shown[1].stacks.gold })
    assert.are.same({ 12, 6, 6 }, { shown[2].stacks.max, shown[2].stacks.gold, shown[2].stacks.notch })
  end)

  it("caps souls at 5 with a Soulbound lantern and shows a count of 0", function()
    local shown = tiles({ [SOULS] = 5 }, true)
    assert.are.same({ "5", 5, 5 }, { shown[1].count, shown[1].stacks.max, shown[1].stacks.gold })
    assert.are.same({ "0", 0 }, { shown[2].count, shown[2].stacks.count })
    assert.are.equal(3, tiles({ [SOULS] = 5 })[1].stacks.max)
  end)

  it("reports the global cooldown's seconds left from its start until it ends", function()
    local tracker = cooldowns.tracker()
    fire(tracker, CB, 1000, 9)
    assert.is_nil(tracker.globalCooldown())
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
    assert.is_true(tracker.changed())
    assert.are.same({ 1.8, 1.8, 1000 }, { tracker.globalCooldown() })
    tracker.onTick(noAbility)
    assert.are.same({ 1.2, 1.8, 1000 }, { tracker.globalCooldown() })
    tracker.onTick(noAbility)
    tracker.onTick(noAbility)
    assert.is_nil(tracker.globalCooldown())
  end)

  it("runs the global cooldown to its END tick when the game sends a later one", function()
    local tracker = cooldowns.tracker()
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_START", 990, 1000)
    tracker.onVar("COMBATV2_GLOBAL_COOLDOWN_END", 993, 1004)
    assert.are.same({ 2.4, 2.4, 1000 }, { tracker.globalCooldown() })
  end)

  it("reports the queued ability's bar and slot until the queue clears, as a change each time", function()
    local tracker = cooldowns.tracker()
    assert.is_nil(tracker.queued())
    tracker.onVar("COMBATV2_QUEUED_BAR", 0, 1003)
    tracker.onVar("COMBATV2_QUEUED_SLOT", 0, 6)
    assert.is_true(tracker.changed())
    assert.are.same({ 1003, 6 }, { tracker.queued() })
    tracker.onVar("COMBATV2_QUEUED_BAR", 1003, 0)
    tracker.onVar("COMBATV2_QUEUED_SLOT", 6, 0)
    assert.is_true(tracker.changed())
    assert.is_nil(tracker.queued())
  end)

  it("marks the tile showing the queued slot's icon, by the form its bar slot shows", function()
    local tracker = cooldowns.tracker()
    tracker.seed({
      MAGIC_SUNSHINE = { name = "Sunshine", icon = 21796, forms = { { name = "Greater Sunshine", icon = 52690 } } },
    })
    local keys = { "MAGIC_CONCENTRATED_BLAST", "MAGIC_SUNSHINE" }
    local shown = tracker.tiles(keys, { [52690] = { keybind = "G", usable = true } }, nil, 52690)
    assert.are.same({ false, true }, { shown[1].queued, shown[2].queued })
    assert.is_false(tracker.tiles(keys, {})[2].queued)
  end)

  it("gives bars that share an ability the one model built for it", function()
    local tracker = cooldowns.tracker()
    local built = {}
    local first = tracker.tiles({ "MAGIC_SURGE", "MAGIC_COMBUST" }, {}, nil, nil, built)
    local second = tracker.tiles({ "MAGIC_COMBUST" }, {}, nil, nil, built)
    assert.are.equal(first[2], second[1])
  end)

  it("carries a running buff's model to its ability's tile, Sunshine's under Solar Charge", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ MAGIC_SUNSHINE = { name = "Sunshine", icon = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SUNSHINE } })
    local running = {
      [id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE] = { sprite = 20184, text = "37", left = 37, full = 37 },
    }
    local shown = tracker.tiles({ "MAGIC_SUNSHINE", "MAGIC_SURGE" }, {}, nil, nil, nil, function(sprite)
      return running[sprite]
    end)
    assert.are.equal("37", shown[1].buff.text)
    assert.is_nil(shown[2].buff)
  end)

  it("finds an ability's running buff by its key, with or without a time, for an added buff row", function()
    local tracker = cooldowns.tracker()
    tracker.seed(presets.INFO)
    local sprites = id.Sprite
    local running = {
      [sprites.BUFF_ICON_NECROMANCY_DARKNESS] = { sprite = 30096 },
      [sprites.AIF_MAGIC_LUNAR_ICONS_48] = { sprite = 4711, text = "8", left = 8 },
      [sprites.BUFF_ICON_MAGIC_ASPHYXIATE] = { sprite = 17606, text = "4", left = 4 },
    }
    local function buffs(sprite)
      return running[sprite]
    end
    assert.are.same(
      { 30096, 4711 },
      { tracker.buff("NECROMANCY_DARKNESS", buffs).sprite, tracker.buff("MAGIC_DISRUPTION_SHIELD", buffs).sprite }
    )
    assert.are.equal(17606, tracker.buff("MAGIC_CHOKE", buffs).sprite)
    assert.is_nil(tracker.buff("DEFENCE_RESONANCE", buffs))
  end)

  it("finds the buff of an ability the bar shows under another sprite than the tile's form", function()
    local tracker = cooldowns.tracker()
    tracker.seed(presets.INFO)
    tracker.seed({ RANGED_DEATHS_SWIFTNESS = { name = "Greater Death's Swiftness", icon = 20186 } })
    local sprites = id.Sprite
    local running = {
      [sprites.COMBAT_ABILITY_ICON_RANGED_DEATHS_SWIFTNESS] = { sprite = 20185, text = "37", left = 37 },
      [sprites.BUFF_ICON_RANGED_IMBUED_SHADOWS] = { sprite = 31925, text = "20", left = 20 },
      [sprites.BUFF_ICON_NECROMANCY_SPLIT_SOUL] = { sprite = 30126, text = "15", left = 15 },
      [sprites.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP] = { sprite = 30085, text = "50", left = 50 },
    }
    local keys = {
      "RANGED_DEATHS_SWIFTNESS",
      "RANGED_IMBUE_SHADOWS",
      "NECROMANCY_SPLIT_SOUL",
      "NECROMANCY_CONJURE_UNDEAD_ARMY",
    }
    local shown = tracker.tiles(keys, {}, nil, nil, nil, function(sprite)
      return running[sprite]
    end)
    assert.are.same({ "37", "20", "15", "50" }, {
      shown[1].buff and shown[1].buff.text,
      shown[2].buff and shown[2].buff.text,
      shown[3].buff and shown[3].buff.text,
      shown[4].buff and shown[4].buff.text,
    })
    assert.are.equal(20186, shown[1].icon)
    tracker.seed({
      MAGIC_SONIC_BOOM = {
        name = "Sonic Wave",
        icon = sprites.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE,
        forms = { { name = "Greater Sonic Wave", icon = sprites.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE_GREATER } },
      },
    })
    local greater = { sprite = 27432, text = "6", left = 6 }
    local sonic = tracker.tiles({ "MAGIC_SONIC_BOOM" }, {}, nil, nil, nil, function(sprite)
      return sprite == sprites.COMBAT_ABILITY_ICON_MAGIC_SONIC_WAVE_GREATER and greater or nil
    end)
    assert.are.equal(greater, sonic[1].buff)
  end)

  it("shows on Tsunami's tile the time its critical hits give more adrenaline", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ MAGIC_TSUNAMI = { name = "Tsunami", icon = id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_9 } })
    local crit = { sprite = 33962, text = "28", left = 28 }
    local shown = tracker.tiles({ "MAGIC_TSUNAMI" }, {}, nil, nil, nil, function(sprite)
      return sprite == id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT and crit or nil
    end)
    assert.are.equal(crit, shown[1].buff)
  end)

  it("shows Galeshot's count of abilities left from Searing Winds, while the label counts or holds", function()
    local tracker = cooldowns.tracker()
    tracker.seed({ RANGED_GALESHOT = { name = "Galeshot", icon = id.Sprite.COMBAT_ABILITY_ICON_RANGED_GALESHOT } })
    local winds = id.Sprite.BUFF_ICON_RANGED_SEARING_WINDS
    local bar = bufftimes.tracker()
    local function tick(label)
      bar.onTick({ buffs = { { sprite = winds, label = label } }, debuffs = {} })
      return tracker.tiles({ "RANGED_GALESHOT" }, {}, nil, nil, nil, bar.buff)[1].buff
    end
    assert.are.equal("6", tick("6").text)
    for _ = 1, 9 do
      assert.are.equal("5", tick("5").text)
    end
    bar.onTick({ buffs = {}, debuffs = {} })
    assert.is_nil(tracker.tiles({ "RANGED_GALESHOT" }, {}, nil, nil, nil, bar.buff)[1].buff)
  end)
end)
