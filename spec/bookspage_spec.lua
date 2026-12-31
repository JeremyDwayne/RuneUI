-- The Ability books page of the options window: what each book holds, and the ticks that filter it.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local util = require("src/lib/util")

local function entry(name, level, more)
  local struct = name:upper():gsub(" ", "_")
  local made = { struct = struct, hash = util.hash(struct), name = name, icon = 100, level = level }
  for key, value in pairs(more or {}) do
    made[key] = value
  end
  return made
end

local LISTS = {
  COMBATV2_ABILITIES_MAGIC = {
    entry("Surge", 5, { spellbook = 3, kind = 5 }),
    entry("Fire Bolt", 35, { spellbook = 0, kind = 0 }),
    entry("Paddewwa Teleport", 54, { spellbook = 1, kind = 1 }),
    entry("Ice Rush", 58, { spellbook = 1, kind = 0 }),
    entry("Ice Blitz", 82, { spellbook = 1, kind = 0 }),
  },
  COMBATV2_PRAYER_ORDER_BY_LEVEL = { entry("Steel Skin", nil, { tiers = "Thick Skin, Rock Skin" }) },
  COMBATV2_CURSE_ORDER_BY_LEVEL = { entry("Soul Split", 92) },
}

describe("ability books page", function()
  local r

  before_each(function()
    fake.reset()
    r = rig.create({
      bookEntries = function(enum)
        return LISTS[enum]
      end,
    })
    r.window.open("books")
    rig.frame()
  end)

  -- Picks the page or the spellbook called name.
  local function list(name)
    samples.pick(name)
    rig.frame()
  end

  -- The box beside label.
  local function box(label)
    return samples.onRow(label, function(c)
      return fake.hasHook(c, "ONBUTTONPRESSED")
    end)[1]
  end

  -- Ticks or unticks the box beside label.
  local function tick(label)
    fake.tick(box(label))
    rig.frame()
  end

  -- What takes a click on the row that label is on.
  local function rowUnder(label)
    return rig.all(function(c)
      return fake.parentOf(c) == fake.parentOf(label) and fake.hasHook(c, "ONCLICK")
    end)[1]
  end

  -- The names of the hidden spells, in their list's order.
  local function hidden()
    local names = {}
    for _, spell in ipairs(LISTS.COMBATV2_ABILITIES_MAGIC) do
      if r.saved.hiddenAbilities()[spell.hash] then
        names[#names + 1] = spell.name
      end
    end
    return names
  end

  it("lists what a page of a book holds, of one spellbook or all, and says when the game gives nothing", function()
    assert.is_true(rig.shows("Surge", "Level 5", "1 of 1 ticked"))
    list("Combat spells")
    assert.is_true(rig.shows("Ice Rush", "Ice Blitz", "Level 82", "2 of 2 ticked"))
    list("All spellbooks")
    assert.is_true(rig.shows("Fire Bolt", "Ice Rush", "Ice Blitz", "3 of 3 ticked"))
    list("Teleports")
    assert.is_true(rig.shows("Paddewwa Teleport", "1 of 1 ticked"))
    rig.press("Prayer")
    assert.is_true(rig.shows("Steel Skin", "Thick Skin, Rock Skin", "Level 1"))
    list("Curses")
    assert.are.same({ true, false }, { rig.shows("Soul Split"), rig.shows("Steel Skin") })
    rig.press("Melee")
    assert.is_true(rig.shows("The game did not give its list of abilities"))
    LISTS.COMBATV2_ABILITIES_MELEE = { entry("Fury", 24) }
    r.window.switched()
    rig.frame()
    LISTS.COMBATV2_ABILITIES_MELEE = nil
    assert.is_true(rig.shows("Fury", "1 of 1 ticked"))
  end)

  it("lists in as many columns as the page has", function()
    for count = 1, 4 do
      r.saved.setWindowSize(count, 13)
      r.window.open("books", "magic", "combat")
      rig.frame()
      list("All spellbooks")
      local across, columns = {}, 0
      for _, name in ipairs({ "Fire Bolt", "Ice Rush", "Ice Blitz" }) do
        local x = fake.place(samples.label(name)).x
        columns, across[x] = columns + (across[x] and 0 or 1), true
      end
      assert.are.equal(math.min(count, 3), columns)
      list("Ancient Magicks")
    end
  end)

  it("hides all but a few of what is listed, by a tick or a click beside it", function()
    list("Combat spells")
    list("All spellbooks")
    rig.press("Hide all")
    assert.are.same({ "Fire Bolt", "Ice Rush", "Ice Blitz" }, hidden())
    rig.type("Search combat spells", "magic")
    assert.is_true(rig.shows("Nothing by that name"))
    rig.type("magic", "ice")
    assert.are.same({ true, false }, { rig.shows("0 of 2 ticked"), rig.shows("Nothing by that name") })
    tick("Ice Rush")
    assert.are.same({ "Fire Bolt", "Ice Blitz" }, hidden())
    assert.are.same({ true, false }, { box("Ice Rush").value, box("Ice Blitz").value })
    local blitz = samples.label("Ice Blitz")
    fake.hook(rowUnder(blitz), "ONCLICK", blitz.x)
    rig.frame()
    assert.are.same({ "Fire Bolt" }, hidden())
    assert.is_true(rig.shows("2 of 2 ticked"))
    rig.type("ice", "")
    rig.press("Show all")
    assert.are.same({}, hidden())
  end)

  it("stays scrolled where it was as one is ticked", function()
    local spells = {}
    for i = 1, 200 do
      spells[i] = entry("Spell " .. i, i, { classification = 11 })
    end
    LISTS.COMBATV2_ABILITIES_NECROMANCY = spells
    rig.press("Necromancy")
    assert.is_true(rig.shows("Spell 1"))
    fake.hook(rowUnder(samples.label("Spell 1")), "ONSCROLLWHEEL", 5)
    rig.frame()
    assert.is_false(rig.shows("Spell 1"))
    tick("Spell 12")
    assert.are.same({ false, true }, { rig.shows("Spell 1"), rig.shows("Spell 12", "199 of 200 ticked") })
  end)

  it("finds a prayer by the name of a lower tier", function()
    rig.press("Prayer")
    rig.type("Search prayers", "soul")
    assert.is_false(rig.shows("Steel Skin"))
    rig.type("soul", "rock skin")
    assert.is_true(rig.shows("Steel Skin"))
  end)

  it("turns on the filter of its page of the book alone, with that of the whole options page", function()
    r.saved.setAppearance("filterBooks", false)
    r.window.open("books", "magic", "teleports")
    rig.frame()
    assert.is_true(rig.shows("The filter is off, so all teleports show"))
    fake.tick(fake.tickBeside("Filter this page"))
    rig.frame()
    assert.is_true(rig.shows("Ticked teleports show in the book"))
    local look = r.saved.appearance()
    assert.are.same({ true, true, false }, { look.filterBooks, look.filterMagicTeleports, look.filterMagicCombat })
    list("Combat spells")
    assert.is_true(rig.shows("The filter is off, so all combat spells show"))
    list("Teleports")
    assert.is_true(fake.tickBeside("Filter this page").value)
  end)
end)
