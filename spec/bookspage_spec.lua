-- The Ability books page of the options window: what each book holds, and the ticks that filter it.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

local function entry(name, level, more)
  local made = { struct = name:upper():gsub(" ", "_"), name = name, icon = 100, level = level }
  for key, value in pairs(more or {}) do
    made[key] = value
  end
  return made
end

local LISTS = {
  COMBATV2_ABILITIES_MAGIC = {
    entry("Surge", 5, { spellbook = 3, isAbility = true }),
    entry("Fire Bolt", 35, { spellbook = 0, isAbility = false }),
    entry("Ice Rush", 58, { spellbook = 1, isAbility = false }),
    entry("Ice Blitz", 82, { spellbook = 1, isAbility = false }),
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

  -- Lists the part of the book called name.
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

  local function hidden()
    local names = {}
    for name in pairs(r.saved.hiddenAbilities()) do
      names[#names + 1] = name
    end
    table.sort(names)
    return names
  end

  it("lists what a book holds, all of it or one part, and says when the game gives nothing", function()
    assert.is_true(rig.shows("Ice Rush", "Ice Blitz", "Level 82", "2 shown, 0 hidden"))
    assert.are.same({ false, false }, { rig.shows("Surge"), rig.shows("Fire Bolt") })
    list("All")
    assert.is_true(rig.shows("Surge", "Fire Bolt", "Ice Rush", "Ice Blitz", "4 shown, 0 hidden"))
    rig.press("Prayer")
    assert.is_true(rig.shows("Steel Skin", "Thick Skin, Rock Skin", "Level 1"))
    list("Curses")
    assert.are.same({ true, false }, { rig.shows("Soul Split"), rig.shows("Steel Skin") })
    rig.press("Melee")
    assert.is_true(rig.shows("The game did not give its list of abilities"))
  end)

  it("hides all but a few of what is listed, by a tick or a click beside it", function()
    list("All")
    rig.press("Hide all")
    assert.are.same({ "FIRE_BOLT", "ICE_BLITZ", "ICE_RUSH", "SURGE" }, hidden())
    rig.type("Search spells", "magic")
    assert.is_true(rig.shows("Nothing by that name"))
    rig.type("magic", "ice")
    assert.are.same({ true, false }, { rig.shows("0 shown, 2 hidden"), rig.shows("Nothing by that name") })
    tick("Ice Rush")
    assert.are.same({ "FIRE_BOLT", "ICE_BLITZ", "SURGE" }, hidden())
    assert.are.same({ true, false }, { box("Ice Rush").value, box("Ice Blitz").value })
    local blitz = samples.label("Ice Blitz")
    fake.hook(rowUnder(blitz), "ONCLICK", blitz.x)
    rig.frame()
    assert.are.same({ "FIRE_BOLT", "SURGE" }, hidden())
    assert.is_true(rig.shows("2 shown, 0 hidden"))
    rig.type("ice", "")
    rig.press("Show all")
    assert.are.same({}, hidden())
  end)

  it("finds a prayer by the name of a lower tier", function()
    rig.press("Prayer")
    list("All")
    rig.type("Search prayers", "rock skin")
    assert.are.same({ true, false }, { rig.shows("Steel Skin"), rig.shows("Soul Split") })
  end)

  it("turns on the filter of its book alone, with the page's own switch", function()
    r.saved.setAppearance("filterBooks", false)
    r.window.open("books")
    assert.is_true(rig.shows("The filter is off, so all spells show"))
    fake.tick(fake.tickBeside("Filter this book"))
    rig.frame()
    assert.is_true(rig.shows("Ticked spells show in the book"))
    local look = r.saved.appearance()
    assert.are.same({ true, true, false }, { look.filterBooks, look.filterMagic, look.filterPrayer })
    rig.press("Prayer")
    assert.is_true(rig.shows("The filter is off, so all prayers show"))
    rig.press("Magic")
    assert.is_true(fake.tickBeside("Filter this book").value)
  end)
end)
