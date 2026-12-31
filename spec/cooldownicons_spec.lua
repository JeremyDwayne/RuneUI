-- The icons of the cooldown bars in the options window: src/options/cooldownicons, with magic in hand.
local fake = require("spec/support/fake_ui")
local form = require("src/ui/form")
local ids = require("src/data/ids")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local util = require("src/lib/util")

describe("cooldown icons", function()
  local r, saved, needs, room, actionBars

  before_each(function()
    fake.reset()
    needs, room, actionBars = {}, true, {}
    r = rig.create({
      unlocks = {
        needsFor = function(key)
          return needs[key]
        end,
        version = function()
          return 0
        end,
      },
      room = function()
        return room
      end,
      actionBars = function()
        return actionBars
      end,
    })
    saved = r.saved
    r.deps.tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, 1)
    r.window.open("cooldowns")
    rig.frame()
  end)

  -- Opens the popup the "+" does and lists what reads name.
  local function find(name)
    rig.press("+")
    rig.type("Find by name", name)
  end

  it(
    "shows the list of the style in hand, and keeps one for each style and for a weapon type once it has one",
    function()
      local any = #saved.barAbilities("major", "magic")
      assert.are.equal(any, #rig.icons())
      samples.pick("Dual wield")
      rig.frame()
      assert.are.equal(0, #rig.icons())
      assert.is_truthy(fake.find(function(_, d)
        return d.content and d.content:find("^Empty, so the bar shows the list for any weapon")
      end))
      find("wild magic")
      rig.press("Add")
      rig.escape()
      assert.are.same({ "MAGIC_WILD_MAGIC" }, saved.barAbilities("major", "magic.dual"))
      assert.are.equal(any, #saved.barAbilities("major", "magic"))
      samples.pick("Every style")
      rig.frame()
      assert.is_true(saved.cooldownBar("major").shared)
      samples.pick("Melee")
      rig.frame()
      assert.is_false(saved.cooldownBar("major").shared)
    end
  )

  it("opens the lists over its icons in front of what the preview says under them", function()
    local made = {}
    for i, c in ipairs(fake.created) do
      made[c] = i
    end
    -- When each layer that c is on was made, from the outermost in: of two, the later draws in front.
    local function layers(c)
      local at = {}
      while c ~= nil do
        table.insert(at, 1, ("%06d"):format(made[c]))
        c = fake.parentOf(c)
      end
      return table.concat(at, " ")
    end
    local list = fake.find(function(c)
      return c.entries ~= nil
    end)
    assert.is_true(layers(list) > layers(samples.label("Showing")))
  end)

  it("clears the list that shows once that is confirmed", function()
    rig.press("Clear")
    fake.press("Cancel")
    assert.is_true(#saved.barAbilities("major", "magic") > 0)
    rig.press("Clear")
    fake.press("Clear", 2)
    rig.frame()
    assert.are.same({ 0, 0 }, { #saved.barAbilities("major", "magic"), #rig.icons() })
    assert.is_true(#saved.barAbilities("major", "ranged") > 0)
  end)

  it("says which bars have an ability it finds, and what the player still needs for it", function()
    find("wild magic")
    assert.is_true(rig.shows("60s, in Rotation"))
    rig.press("Add")
    assert.is_true(rig.shows("60s, in Major and Rotation", "Added"))
    rig.press("Added")
    assert.is_true(rig.shows("60s, in Rotation"))
    rig.escape()
    needs.MAGIC_WILD_MAGIC = "level 85 Magic"
    find("wild magic")
    assert.is_true(rig.shows("Needs level 85 Magic"))
  end)

  it("says why it adds nothing while the game has no room", function()
    room = false
    find("wild magic")
    rig.press("Add")
    assert.is_true(rig.shows("The game has no room for more icons"))
    assert.is_nil(table.concat(saved.barAbilities("major", "magic"), " "):find("WILD_MAGIC"))
  end)

  describe("with action bars", function()
    local POTION = { key = "ITEM_PRAYER_POTION", name = "Prayer potion" }

    before_each(function()
      actionBars = {
        {
          { icon = presets.INFO.MAGIC_WILD_MAGIC.icon, keybind = "1" },
          { icon = -2434, keybind = "2", item = POTION },
          { icon = 99999 },
          { icon = presets.INFO.MAGIC_SUNSHINE.icon, keybind = "3" },
        },
        { { icon = presets.INFO.DEFENCE_DEVOTION.icon } },
      }
    end)

    it("lists what is on them first as it adds, in slot order with the key of each", function()
      rig.press("+")
      local tops = {}
      for i, name in ipairs({ "Wild Magic", "Prayer potion", "Sunshine", "Devotion" }) do
        tops[i] = fake.place(samples.label(name)).y
      end
      for i = 2, #tops do
        assert.is_true(tops[i - 1] < tops[i])
      end
      assert.is_true(
        rig.shows("Main bar, Key 1, 60s, in Rotation", "Main bar, Key 2", "Action bar 2, 60s, in Defensives")
      )
      fake.press("Prayer potion")
      assert.is_not_nil(util.indexOf(saved.barAbilities("major", "magic"), POTION.key))
      assert.are.same({ name = "Prayer potion", icon = -2434 }, saved.known()[POTION.key])
    end)

    it("puts one in place of the list that shows once that is confirmed, in slot order", function()
      local before = util.copy(saved.barAbilities("major", "magic"))
      rig.press("Copy action bar")
      assert.is_true(rig.shows("Copy 3 of 4", "Key 1, 60s, in Rotation"))
      rig.press("Replace list")
      assert.are.same({ true, before }, { rig.shows("Replace Major?"), saved.barAbilities("major", "magic") })
      rig.press("Replace")
      assert.are.same({ "MAGIC_WILD_MAGIC", POTION.key, "MAGIC_SUNSHINE" }, saved.barAbilities("major", "magic"))
      assert.are.equal(3, #rig.icons())
      -- An empty list has nothing to lose, so it is not asked about.
      samples.pick("Dual wield")
      rig.frame()
      rig.press("Copy action bar")
      rig.press("Action bar 2")
      rig.press("Replace list")
      assert.are.same({ "DEFENCE_DEVOTION" }, saved.barAbilities("major", "magic.dual"))
    end)

    it("leaves the list, and says why, when the game has no room for all of one", function()
      room = false
      samples.pick("Dual wield")
      rig.frame()
      rig.press("Copy action bar")
      rig.press("Replace list")
      assert.are.same({}, saved.barAbilities("major", "magic.dual"))
      assert.is_true(rig.shows("The game has no room for more icons"))
    end)
  end)

  it("moves an ability to any other bar from its Bar list, one of the player's own too", function()
    local own = saved.addCooldownBar()
    saved.setCooldownBar(own, "title", "Bossing")
    r.window.open("cooldowns")
    local key = saved.barAbilities("major", "magic")[2]
    local function has(name, list)
      return util.indexOf(saved.barAbilities(name, list), key) ~= nil
    end
    rig.drag(rig.icons()[2], 0, 0)
    local list = samples.onRow("Bar", function(c)
      return c.entries ~= nil
    end)[1]
    local names, titles = {}, {}
    for i, name in ipairs(saved.cooldownBarNames()) do
      names[i], titles[i] = list.entries[i].label, saved.cooldownBar(name).title
    end
    assert.are.same({ titles, #titles, "Major" }, { names, #list.entries, fake.chosen(list) })
    rig.pick("Bar", "Bossing")
    assert.are.same({ false, true }, { has("major", "magic"), has(own, "magic") })
    -- A weapon type with no list on the bar it goes to shows the one for any, so that is the one it joins.
    saved.addAbility("major", "magic.dual", key)
    samples.pick("Dual wield")
    rig.frame()
    rig.drag(rig.icons()[1], 0, 0)
    rig.pick("Bar", "Rotation")
    assert.are.same(
      { {}, {} },
      { saved.barAbilities("major", "magic.dual"), saved.barAbilities("rotation", "magic.dual") }
    )
    assert.is_true(has("rotation", "magic"))
  end)

  it("leaves an ability on its bar, and says why, when the game has no room for it on another", function()
    local key = saved.barAbilities("major", "magic")[2]
    room = false
    rig.drag(rig.icons()[2], 0, 0)
    rig.pick("Bar", "Defensives")
    assert.are.equal(key, saved.barAbilities("major", "magic")[2])
    assert.is_true(rig.shows("The game has no room for more icons"))
  end)

  it("keeps the name and picture of an ability RuneUI does not name itself", function()
    find("impact")
    rig.press("Add")
    assert.are.same({ name = "Impact", icon = 100 }, saved.known().MAGIC_IMPACT)
  end)

  it("names the ability the player has not unlocked as why its icon is hidden", function()
    needs.MAGIC_SUNSHINE = "The World Wakes"
    rig.press("All icons")
    rig.press("Sunshine")
    assert.is_true(rig.shows("Hidden: needs The World Wakes"))
  end)

  it("sets up each ability of an icon that shows either of two by the weapon held", function()
    local two = presets.BY_HANDS[ids.FLURRY_HURRICANE_KEY]
    saved.addAbility("major", "magic", ids.FLURRY_HURRICANE_KEY)
    r.window.open("cooldowns")
    rig.drag(rig.icons()[#rig.icons()], 0, 0)
    rig.type(presets.INFO[two.two].name, "Spin")
    rig.pick("Settings for", "Dual wield")
    rig.type(presets.INFO[two.dual].name, "Cut")
    assert.are.same({ "Spin", "Cut" }, { saved.tileIcon(two.two).text, saved.tileIcon(two.dual).text })
  end)

  it("leaves whether an icon's text shows to its bar until it is turned on or off for the icon", function()
    saved.setCooldownBarTimer("major", "show", "bars")
    local key, major = saved.barAbilities("major", "magic")[2], nil
    for _, at in ipairs(rig.open(r)) do
      major = at.part.id == "major" and at.part or major
    end
    -- The rows about the name of that ability's icon that the page lists, by label.
    local function rows()
      local listed = {}
      for _, row in ipairs(form.live(major.sections(key).text)) do
        listed[row.label] = row
      end
      return listed["Ability name"], listed["Custom name"]
    end
    rows().gear()[2][1].set(20)
    local own = saved.tileIcon(key).labels.name
    assert.are.same({ 20, "bar", "bar" }, { own.size, own.on, rows().get() })
    -- One that does not show has nothing behind its gear.
    for choice, geared in pairs({ off = false, on = true }) do
      rows().set(choice)
      assert.are.same({ choice, geared }, { rows().get(), #form.live(rows().gear()) > 0 })
    end
    rows().set("bar")
    assert.is_nil(saved.tileIcon(key))
    saved.setCooldownBarTimer("major", "show", "icons")
    assert.are.same({ "bar", 0 }, { rows().get(), #form.live(rows().gear()) })
    saved.setCooldownBarTimer("major", "show", "bars")
    -- Timer bars with no names have nothing to set for one icon's.
    saved.setCooldownBarTimer("major", "name", false)
    assert.are.same({}, { rows() })
  end)

  it("sets how one icon marks what it keeps up running out, for an ability that keeps something up", function()
    local major = nil
    for _, at in ipairs(rig.open(r)) do
      major = at.part.id == "major" and at.part or major
    end
    local function marks(key)
      return form.live(major.sections(key).glows)
    end
    assert.are.same({}, marks("MAGIC_WILD_MAGIC"))
    assert.are.equal(2, #marks("NECROMANCY_CONJURE_UNDEAD_ARMY"))
    local combust = marks("MAGIC_COMBUST")
    combust[2].set(0x3a8dde)
    assert.are.equal(0x3a8dde, saved.tileIcon("MAGIC_COMBUST").alertFlash)
    combust[2].set(combust[2].choices[1].id)
    assert.is_nil(saved.tileIcon("MAGIC_COMBUST"))
    -- Neither shows while the bar leaves out what they mark.
    saved.setCooldownBar("major", "targetTime", false)
    assert.are.same({ 0, 2 }, { #marks("MAGIC_COMBUST"), #marks("NECROMANCY_CONJURE_UNDEAD_ARMY") })
    saved.setCooldownBar("major", "buffStyle", "off")
    assert.are.same({}, marks("NECROMANCY_CONJURE_UNDEAD_ARMY"))
  end)

  it("turns an icon's name on as one is typed, and has it follow the bar again once that is cleared", function()
    local key = saved.barAbilities("major", "magic")[2]
    rig.drag(rig.icons()[2], 0, 0)
    rig.type(presets.INFO[key].name, "Sun")
    assert.are.same({ "Sun", true }, { saved.tileIcon(key).text, saved.tileIcon(key).labels.name.on })
    rig.type("Sun", "")
    assert.is_nil(saved.tileIcon(key))
    -- What else the name has of its own stays.
    saved.setTileLabel(key, "name", labels.with(saved.cooldownBar("major").labels.name, "size", 20))
    rig.type(presets.INFO[key].name, "Sun")
    rig.type("Sun", "")
    local own = saved.tileIcon(key).labels.name
    assert.are.same({ 20, "bar" }, { own.size, own.on })
  end)
end)
