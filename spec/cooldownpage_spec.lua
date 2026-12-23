local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local cooldownpage = require("src/options/cooldownpage")
local cooldowns = require("src/track/cooldowns")
local draw = require("src/ui/draw")
local ids = require("src/data/ids")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local samples = require("spec/support/samples")
local savedgroups = require("src/settings/savedgroups")
local settings = require("src/settings/settings")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")
local onRow, place = samples.onRow, samples.place

local MAJOR = presets.STYLES.magic.major

-- The page on a necromancer's, or mainhand's, weapon over a new install's bars, opened. Returns { page, saved, book,
-- root, room, icons, reading }: room false refuses new icons, icons(query) gives the icon search's rows and reading
-- says whether the items are still being read.
local function openPage(mainhand)
  local root = fake.component()
  local h = { saved = settings.load(fakeStore()), book = samples.book(), room = true, root = root, reading = false }
  -- What the player still needs for each ability, by key, and how often that was read.
  h.needs, h.unlocksRead = {}, 0
  h.icons = function()
    return { { sprite = 501, name = "Fractured stabilisation gem", kind = "Item" } }
  end
  local tracker = cooldowns.tracker()
  tracker.seed(presets.INFO)
  tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, mainhand or 1)
  h.page = cooldownpage.create(root, 896, 596, {
    saved = h.saved,
    tracker = tracker,
    book = h.book,
    view = view,
    tooltip = view.tooltip(root),
    toScreen = function(x, y)
      return 200 + x, 30 + y
    end,
    describe = function()
      return "What it does."
    end,
    cooldown = function()
      return 10.2
    end,
    unlocks = {
      missing = function(key)
        return h.needs[key]
      end,
      version = function()
        return h.unlocksRead
      end,
    },
    findIcons = function(query)
      return h.icons(query)
    end,
    readingItems = function()
      return h.reading
    end,
    room = function()
      return h.room
    end,
    refresh = function() end,
  }, {})
  h.page.open()
  return h
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

local pick = samples.pick

-- The shown ability tiles' hit areas.
local function tiles()
  local out = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.hasHook(c, "ONRELEASE") and c.width == 36 then
      out[#out + 1] = c
    end
  end
  return out
end

-- Drags tile c by dx, dy from a press near its corner.
local function drag(h, c, dx, dy)
  fake.mouse.x, fake.mouse.y = 500, 300
  fake.hook(c, "ONCLICK", 5, 5)
  fake.mouse.x, fake.mouse.y = 500 + dx, 300 + dy
  h.page.follow()
end

-- The shown check box right of label on its row.
local function checkOn(label)
  local row = fake.find(function(_, d)
    return d.content == label
  end)
  local y = row.y
  return fake.find(function(c, d)
    return d.check and c.parent == row.parent and d.x > row.x and d.y >= y and d.y < y + 38
  end)
end

-- Clicks the nth ability tile, which shows its settings.
local function choose(n)
  fake.hook(tiles()[n], "ONCLICK", 5, 5)
  fake.hook(tiles()[n], "ONRELEASE")
end

-- The first field on label's row, or nil.
local function rowField(label)
  return onRow(label, function(c)
    return fake.hasHook(c, "ONCONTENTCHANGED")
  end)[1]
end

-- The colour box on label's row.
local function swatch(label)
  return onRow(label, function(c)
    return c.width == 26 and fake.hasHook(c, "ONCLICK")
  end)[1]
end

-- Types contents in field, and leaves it.
local function type_(field, contents)
  field.content = contents
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, contents)
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, contents)
end

-- Picks name from the select list on label's row.
local function labelShows(label, name)
  local list = onRow(label, function(c)
    return c.entries ~= nil
  end)[1]
  for _, entry in ipairs(list.entries) do
    if entry.label == name then
      fake.hook(list, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
    end
  end
end

local function with(list, key)
  local out = { table.unpack(list) }
  out[#out + 1] = key
  return out
end

describe("cooldownpage", function()
  before_each(fake.reset)

  it("opens on the wielded style and edits another style's list picked from the dropdown", function()
    local h = openPage(37)
    assert.are.equal(#presets.STYLES.necromancy.major, #tiles())
    pick("Magic")
    assert.are.equal(#MAJOR, #tiles())
    fake.press("+")
    fake.press("Add")
    assert.are.equal(#MAJOR + 1, #h.saved.keys("major", "magic"))
    assert.are.same(presets.STYLES.necromancy.major, h.saved.keys("major", "necromancy"))
  end)

  it("adds an ability other bars hold, naming the bars it is on, and takes it off this bar alone", function()
    local h = openPage()
    fake.press("+")
    local search = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    fake.hook(search, "ONCONTENTCHANGED", 0, "wild magic")
    assert.is_true(shows("In Rotation"))
    assert.is_true(shows("10.2s"))
    fake.press("Add")
    assert.are.same(with(MAJOR, "MAGIC_WILD_MAGIC"), h.saved.keys("major", "magic"))
    assert.are.same(presets.STYLES.magic.rotation, h.saved.keys("rotation", "magic"))
    assert.is_true(shows("In Major and Rotation"))
    assert.is_true(shows("1 of 1 in Major"))
    fake.press("Added")
    assert.are.same(MAJOR, h.saved.keys("major", "magic"))
    fake.hook(search, "ONCONTENTCHANGED", 0, "zzz")
    assert.is_true(shows("No ability matches"))
  end)

  it("finds an ability by each of its names, all added and taken off as one", function()
    local h = openPage()
    fake.press("+")
    local search = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    for _, query in ipairs({ "greater conc", "gconc" }) do
      fake.hook(search, "ONCONTENTCHANGED", 0, query)
      assert.is_true(shows("Greater Concentrated Blast"), query)
    end
    fake.press("Add")
    assert.are.same(with(MAJOR, "MAGIC_CONCENTRATED_BLAST"), h.saved.keys("major", "magic"))
    fake.hook(search, "ONCONTENTCHANGED", 0, "concentrated blast")
    assert.is_true(shows("2 of 2 in Major"))
  end)

  it("lists every ability of every source, and scrolls to the last", function()
    local h = openPage()
    fake.press("+")
    for _, source in ipairs({ "All", "Necromancy", "Magic", "Ranged", "Melee", "Defence", "Constitution" }) do
      assert.is_true(shows(source), source)
    end
    local rows = h.book.rows()
    fake.press("All")
    assert.is_false(shows(rows[#rows].name))
    local list = nil
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and fake.hasHook(c, "ONSCROLLWHEEL") and c.width > 500 and c.height > 300 then
        list = c
      end
    end
    fake.hook(list, "ONSCROLLWHEEL", 1000)
    assert.is_true(shows(rows[#rows].name))
  end)

  it("edits a style's own list for dual wield from Hands, showing Any's until it holds one", function()
    local h = openPage()
    fake.press("Dual wield")
    assert.are.same({ 0, true }, { #tiles(), shows("Empty, so Any's list shows") })
    fake.press("+")
    fake.press("Add")
    h.page.closePopups()
    local dual = h.saved.keys("major", savedgroups.listId("magic", "dual"))
    assert.are.same({ 1, MAJOR, true }, { #dual, h.saved.keys("major", "magic"), shows("Own list of 1") })
    fake.press("Clear this list")
    fake.press("Click to clear")
    assert.are.same({}, dual)
    fake.press("Every style")
    assert.is_false(shows("Hands"))
  end)

  it("clears a list on a second click, and forgets the first on leaving the hands, the tab or the bar", function()
    local h = openPage()
    for _, hands in ipairs({ "Two-handed", "Dual wield" }) do
      fake.press(hands)
      fake.press("+")
      fake.press("Add")
      h.page.closePopups()
    end
    for _, leave in ipairs({ { "Two-handed", "Dual wield" }, { "Look", "Abilities" }, { "Utility", "Major" } }) do
      fake.press("Clear this list")
      assert.is_true(shows("Click to clear"))
      fake.press(leave[1])
      assert.is_false(shows("Click to clear"))
      fake.press(leave[2])
      assert.are.same({ true, true }, { shows("Clear this list"), shows("Own list of 1") })
    end
  end)

  it("drags a bar by its grip to another place in the list, with Ammo kept last and no grip of its own", function()
    local h = openPage()
    local names = h.saved.groupNames()
    local grips = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and fake.hasHook(c, "ONRELEASE") and c.width == 20 and c.x == 4 then
        grips[#grips + 1] = c
      end
    end
    assert.are.equal(#names, #grips)
    fake.mouse.x, fake.mouse.y = 10, 400
    fake.hook(grips[3], "ONCLICK", 10, 10)
    fake.mouse.y = 400 - 2 * 44 - 10
    h.page.follow()
    fake.hook(grips[3], "ONRELEASE")
    assert.are.same({ names[3], names[1], names[2] }, { table.unpack(h.saved.groupNames(), 1, 3) })
  end)

  it("refuses an ability and a copy of a bar while the game has no room, and says so", function()
    local h = openPage()
    h.room = false
    fake.press("+")
    fake.press("Add")
    assert.are.same(MAJOR, h.saved.keys("major", "magic"))
    assert.is_true(shows("The game has no room for more icons"))
    h.page.closePopups()
    local bars = #h.saved.groupNames()
    fake.press("Duplicate")
    assert.are.equal(bars, #h.saved.groupNames())
    assert.is_true(shows("The game has no room for more icons"))
  end)

  it("keeps the name and icon of an ability RuneUI does not name itself", function()
    local h = openPage()
    fake.press("+")
    fake.hook(
      fake.find(function(_, d)
        return d.emptyText == "Find an ability"
      end),
      "ONCONTENTCHANGED",
      0,
      "impact"
    )
    fake.press("Add")
    assert.are.same({ name = "Impact", icon = 100 }, h.saved.known().MAGIC_IMPACT)
  end)

  -- What marks the abilities not unlocked: the padlocks shown on tiles, on the panel's picture and on search rows, and
  -- the icons faded.
  local function marks()
    local kinds, out = { [13] = "tiles", [19] = "picture", [11] = "rows" }, { 0, 0, 0, 0 }
    fake.find(function(_, d)
      local kind = d.rects ~= nil and kinds[d.width]
      for i, name in ipairs({ "tiles", "picture", "rows" }) do
        out[i] = out[i] + (kind == name and 1 or 0)
      end
      out[4] = out[4] + (d.sprite ~= nil and d.alpha == draw.LOCKED_ALPHA and 1 or 0)
    end)
    return out
  end

  local function nameOf(key)
    return presets.INFO[key].name
  end

  -- How many times key's icon is drawn, on its tile, in the preview and as the panel's picture.
  local function drawn(key)
    local count = 0
    fake.find(function(_, d)
      count = count + (d.sprite == presets.INFO[key].icon and 1 or 0)
    end)
    return count
  end

  -- Types query in the search.
  local function find(query)
    local field = fake.find(function(_, d)
      return d.emptyText == "Find an ability"
    end)
    fake.hook(field, "ONCONTENTCHANGED", 0, query)
  end

  it("marks an ability the player has not unlocked and says what it needs, on its tile and in the search", function()
    local h = openPage()
    local first, second, third, fourth = table.unpack(MAJOR, 2)
    assert.are.same({ 0, 0, 0, 0 }, marks())
    h.needs = { [first] = "level 76 Magic", [second] = "the Codex Ultimatus" }
    h.page.open()
    assert.are.same({ 2, 0, 0, 2 }, marks())
    assert.is_true(shows(nameOf(first) .. " needs level 76 Magic"))
    assert.is_true(shows(nameOf(second) .. " needs the Codex Ultimatus"))
    assert.is_false(shows("Not unlocked, so not on your HUD"))
    choose(3)
    assert.are.same({ 2, 1, 0, 3 }, marks())
    assert.is_true(shows("Not unlocked, so not on your HUD"))
    -- With more than three, the one chosen comes first and the last line counts the rest.
    h.needs[third], h.needs[fourth] = "level 92 Magic", "level 93 Magic"
    choose(5)
    assert.are.same({ true, true, true, false }, {
      shows(nameOf(fourth) .. " needs level 93 Magic"),
      shows(nameOf(first) .. " needs level 76 Magic"),
      shows("2 more are not unlocked"),
      shows(nameOf(second) .. " needs the Codex Ultimatus"),
    })
    fake.press("+")
    -- Sunshine and Greater Sunshine, one ability under two names.
    find(nameOf(second))
    assert.are.same({ 4, 1, 2, 7 }, marks())
    assert.is_true(shows("Needs the Codex Ultimatus"))
    -- The same row then shows an ability the player has.
    find(nameOf(MAJOR[6]))
    assert.are.same({ 4, 1, 0, 5 }, marks())
  end)

  it("takes the marks away as the player unlocks what is shown, and does nothing on a tick without a change", function()
    local h = openPage()
    h.needs = { [MAJOR[2]] = "level 76 Magic" }
    h.page.open()
    choose(2)
    fake.press("+")
    find(nameOf(MAJOR[2]))
    assert.are.same({ 1, 1, 1, 3 }, marks())
    h.needs, h.unlocksRead = {}, 1
    h.page.tick()
    assert.are.same({ 0, 0, 0, 0 }, marks())
    assert.is_false(shows(nameOf(MAJOR[2]) .. " needs level 76 Magic"))
    assert.is_false(shows("Needs level 76 Magic"))
    local asked = 0
    h.needs = setmetatable({}, {
      __index = function()
        asked = asked + 1
      end,
    })
    fake.writes = 0
    h.page.tick()
    assert.are.same({ 0, 0 }, { fake.writes, asked })
  end)

  it("names a command by its own name, and goes by the hands shown for an icon that shows either ability", function()
    local h = openPage()
    local COMMAND, by = "NECROMANCY_COMMAND_VENGEFUL_GHOST", presets.BY_HANDS[ids.FLURRY_HURRICANE_KEY]
    h.saved.add("major", "magic", COMMAND)
    h.saved.add("major", "magic", ids.FLURRY_HURRICANE_KEY)
    h.needs = { [COMMAND] = "its Well of Souls talent", [by.dual] = "level 60 Attack" }
    h.page.open()
    assert.is_true(shows("Command Vengeful Ghost needs its Well of Souls talent"))
    assert.are.same({ 1, 0, 0, 1 }, marks())
    choose(#MAJOR + 2)
    fake.press("Dual wield")
    assert.is_true(shows(nameOf(by.dual) .. " needs level 60 Attack"))
    assert.are.same({ 2, 1, 0, 3 }, marks())
    -- With another icon chosen, only its tile draws it.
    choose(1)
    assert.are.equal(1, drawn(by.dual))
    fake.press("+")
    find("Flurry or Hurricane")
    assert.is_true(shows("Needs level 60 Attack"))
  end)

  it("leaves an ability the player has not unlocked out of the preview, but for the one chosen", function()
    local h = openPage()
    -- How far right of the keybind on the preview's second icon the samples of the one chosen are.
    local function sampleFromSecond()
      local at = {}
      for i, content in ipairs({ "W", "22" }) do
        at[i] = place(fake.find(function(_, d)
          return d.content == content
        end)).x
      end
      return at[2] - at[1]
    end
    choose(2)
    local onSecond, chosen = sampleFromSecond(), drawn(MAJOR[2])
    choose(3)
    local both = drawn(MAJOR[2])
    assert.is_true(sampleFromSecond() > onSecond)
    h.needs = { [MAJOR[2]] = "level 76 Magic" }
    h.page.open()
    assert.are.equal(both - 1, drawn(MAJOR[2]))
    assert.are.equal(onSecond, sampleFromSecond())
    choose(2)
    assert.are.equal(chosen, drawn(MAJOR[2]))
  end)

  it("swaps a tile with the one it is dropped on, and inserts it between two", function()
    local h = openPage()
    local first, second, third = table.unpack(MAJOR)
    local tile = tiles()[1]
    drag(h, tile, 39 + 13, 13)
    fake.hook(tile, "ONRELEASE")
    assert.are.same({ second, first }, { table.unpack(h.saved.keys("major", "magic"), 1, 2) })
    tile = tiles()[1]
    drag(h, tile, 3 * 39 - 5, 13)
    fake.hook(tile, "ONRELEASE")
    assert.are.same({ first, third, second }, { table.unpack(h.saved.keys("major", "magic"), 1, 3) })
  end)

  it("keeps the pressed tile under the cursor during a drag, and puts it back on a cancel", function()
    local h = openPage()
    local tile = tiles()[1]
    local x, y = tile.x, tile.y
    drag(h, tile, 40, 10)
    assert.is_true(tile.x <= x + 45 - 60 and tile.x + tile.width >= x + 45 + 60)
    fake.writes = 0
    h.page.follow()
    assert.are.equal(0, fake.writes)
    h.page.close()
    assert.are.same({ x, y, 1 }, { tile.x, tile.y, tile.alpha })
  end)

  it("waits for the drop to redraw for a new combat style or unlock, leaving a dragged tile or bar alone", function()
    local h = openPage()
    local tile = tiles()[1]
    drag(h, tile, 40, 10)
    local x, y = tile.x, tile.y
    h.unlocksRead = 1
    h.page.restyle()
    fake.writes = 0
    h.page.tick()
    assert.are.same({ x, y, 0 }, { tile.x, tile.y, fake.writes })
    fake.hook(tile, "ONRELEASE")
    h.needs = { [MAJOR[4]] = "level 76 Magic" }
    h.unlocksRead = 2
    h.page.tick()
    assert.is_true(shows(presets.INFO[MAJOR[4]].name .. " needs level 76 Magic"))
    -- A new combat style alone redraws too, once.
    h.needs = {}
    h.page.restyle()
    h.page.tick()
    assert.is_false(shows(presets.INFO[MAJOR[4]].name .. " needs level 76 Magic"))
    fake.writes = 0
    h.page.tick()
    assert.are.equal(0, fake.writes)
  end)

  it("reaches an ability past the rows shown by the wheel, and drops it where it lands in the whole list", function()
    local h = openPage()
    for i = 1, 40 do
      h.saved.add("utility", nil, "MAGIC_K" .. i)
    end
    fake.press("Utility")
    assert.are.equal(24, #tiles())
    fake.hook(tiles()[1], "ONSCROLLWHEEL", 1000)
    local keys = h.saved.keys("utility", nil)
    local last = #keys
    assert.are.equal(last - (last // 12 + 1 - 2) * 12, #tiles())
    local moved = keys[last]
    local tile = tiles()[#tiles()]
    drag(h, tile, -39, 0)
    fake.hook(tile, "ONRELEASE")
    assert.are_not.equal(moved, h.saved.keys("utility", nil)[last])
  end)

  it("keeps the shown rows while a tile is dragged, so the wheel moves no other ability", function()
    local h = openPage()
    for i = 1, 40 do
      h.saved.add("utility", nil, "MAGIC_K" .. i)
    end
    fake.press("Utility")
    local keys = { table.unpack(h.saved.keys("utility", nil)) }
    local tile = tiles()[1]
    drag(h, tile, 39 + 13, 13)
    fake.hook(tile, "ONSCROLLWHEEL", 1)
    fake.hook(tile, "ONRELEASE")
    assert.are.same({ keys[2], keys[1], keys[3] }, { table.unpack(h.saved.keys("utility", nil), 1, 3) })
  end)

  it("keeps a held grip in place as the wheel scrolls its row past the last bar", function()
    local h = openPage()
    while #h.saved.groupNames() < 11 do
      h.saved.addGroup()
    end
    h.page.open()
    local grips = {}
    for _, c in ipairs(fake.created) do
      if fake.shown(c) and fake.hasHook(c, "ONRELEASE") and c.width == 20 and c.x == 4 then
        grips[#grips + 1] = c
      end
    end
    local grip = grips[#grips]
    fake.mouse.x, fake.mouse.y = 10, 400
    fake.hook(grip, "ONCLICK", 10, 10)
    fake.mouse.y = 380
    h.page.follow()
    fake.hook(grip, "ONSCROLLWHEEL", 40)
    assert.is_true(fake.shown(grip))
    fake.hook(grip, "ONRELEASE")
    assert.is_false(fake.shown(grip))
  end)

  it("saves each look and show setting of the chosen bar alone", function()
    local h = openPage()
    fake.press("Look")
    fake.press("+")
    pick("Up then right")
    assert.is_true(shows("Icons per column"))
    fake.press("When to show")
    pick("In combat")
    pick("Two-handed")
    pick("On cooldown")
    local major, rotation = h.saved.group("major"), h.saved.group("rotation")
    assert.are.same({ 36, "upright", "cooling" }, { major.size, major.grow, major.abilities })
    assert.are.same({ "combat", "two" }, { major.rule.show, major.rule.hands })
    assert.is_true(shows("In combat"))
    local boxes = {}
    for _, c in ipairs(fake.created) do
      if c.check then
        boxes[#boxes + 1] = c
      end
    end
    for _, box in ipairs(boxes) do
      fake.tick(box)
    end
    assert.are.same({ true, true }, { major.readyBorder, major.readyFlash })
    assert.are.same({}, major.rule.styles)
    assert.are.same({ "centerdown", "always", "any" }, { rotation.grow, rotation.rule.show, rotation.rule.hands })
  end)

  it("turns a label on from the Labels tab, copies the labels to every bar and puts them back", function()
    local h = openPage()
    assert.is_false(shows("Ability name"))
    fake.press("Labels")
    -- The tick box on the label's row, not its name, which opens its settings.
    local row = fake.parentOf(samples.label("Ability name"))
    fake.tick(fake.find(function(c, d)
      return d.check and fake.parentOf(c) == row
    end))
    assert.is_true(h.saved.group("major").labels.name.on)
    assert.is_false(h.saved.group("rotation").labels.name.on)
    fake.press("Copy to every bar")
    fake.press("Click to copy")
    assert.is_true(h.saved.group("rotation").labels.name.on)
    fake.press("Reset labels")
    assert.is_false(h.saved.group("major").labels.name.on)
    assert.is_true(h.saved.group("rotation").labels.name.on)
    h.page.open()
    fake.writes = 0
    h.page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("picks the edge the charge and stack bars are on from the Labels tab", function()
    local h = openPage()
    fake.press("Labels")
    fake.press("Top")
    fake.press("Left")
    assert.are.equal("left", h.saved.group("major").indicators)
    assert.are.equal("top", h.saved.group("rotation").indicators)
  end)

  it("picks how a running buff shows from the Labels tab", function()
    local h = openPage()
    fake.press("Labels")
    pick("Time and bar")
    assert.are.equal("bar", h.saved.group("major").buffStyle)
    assert.is_false(shows("Also show the buff in its buff row"))
  end)

  it("sets from When to show whether a running buff also shows in its buff row", function()
    local h = openPage()
    local before = h.saved.group("major").buffRow
    fake.press("When to show")
    fake.tick(checkOn("Also show the buff in its buff row"))
    assert.are.equal(not before, h.saved.group("major").buffRow)
    fake.tick(checkOn("Show debuff time on your target"))
    assert.is_false(h.saved.group("major").targetTime)
  end)

  it("sets from When to show how a bar's icons say an effect is missing or running out", function()
    local h = openPage()
    fake.press("When to show")
    fake.press("Style page", 2)
    fake.hook(samples.chip("None"), "ONCLICK")
    h.page.closePopups()
    fake.press("Style page")
    fake.hook(samples.chip("Blue"), "ONCLICK")
    local timers = h.saved.group("major").timers
    assert.are.same({ tileborder.new(0x3a8dde, 1, false), "none" }, { timers.alertBorder, timers.alertFlash })
    assert.are.equal("default", h.saved.group("rotation").timers.alertBorder)
  end)

  it("sets the tile background for every bar from the Look tab, which a bar follows on All bars", function()
    local h = openPage()
    fake.press("Look")
    fake.press("Default")
    local hex = fake.find(function(_, d)
      return d.hooks.ONCONTENTCHANGED ~= nil and d.content == "#8F8674"
    end)
    fake.hook(hex, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "#445566")
    assert.are.equal(0x445566, h.saved.tileColours().background)
    assert.are.equal("all", h.saved.group("major").background)
    assert.is_true(h.page.popupOpen())
  end)

  it("sets every bar's global cooldown swipe from the Look tab, under its own heading, dimming its opacity", function()
    local h = openPage()
    fake.press("Look")
    assert.is_true(shows("This bar") and shows("Every bar"))
    local function opacity()
      return fake.find(function(_, d)
        return d.hooks.ONCONTENTCHANGED ~= nil and d.content == tostring(h.saved.appearance().swipeOpacity)
      end)
    end
    assert.are.equal(1, opacity().alpha or 1)
    -- The swipe over one of the preview's icons.
    local function swipe()
      return fake.find(function(_, d)
        return d.runs ~= nil
      end)
    end
    fake.hook(opacity(), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "70")
    assert.are.equal(0.7, swipe().alpha)
    fake.tick(checkOn("Global cooldown swipe"))
    assert.is_nil(swipe())
    assert.is_false(h.saved.appearance().globalSwipe)
    assert.is_true(opacity().alpha < 1)
    fake.press("Bars")
    assert.is_false(shows("Every bar"))
  end)

  it("switches a bar to every style and back, keeping its abilities for the style", function()
    local h = openPage()
    fake.press("Every style")
    assert.are.same({}, h.saved.keys("major", "magic"))
    fake.press("Per style", 2)
    assert.are.same(MAJOR, h.saved.keys("major", "magic"))
  end)

  it("adds, names, duplicates and deletes bars past the ones its list shows", function()
    local h = openPage()
    for _ = 1, 15 do
      fake.press("New bar")
    end
    local names = h.saved.groupNames()
    assert.are.equal(20, #names)
    local field = fake.find(function(_, d)
      return d.hooks.ONCONTENTCHANGED ~= nil and d.content == "Bar 17"
    end)
    fake.hook(field, "ONCONTENTCHANGED", 0, "Bombs")
    assert.are.equal("Bombs", h.saved.group("custom17").title)
    fake.press("Duplicate")
    assert.are.equal("Bombs copy", h.saved.group("custom18").title)
    fake.press("Delete")
    assert.is_not_nil(h.saved.group("custom18"))
    fake.press("Click to delete")
    assert.is_nil(h.saved.group("custom18"))
    assert.is_false(shows("Delete"))
    assert.is_true(shows("Major"))
  end)

  it("shows the settings of the icon clicked, and changes its picture on every bar from them", function()
    local h = openPage()
    assert.is_true(shows("Ammo in use"))
    -- The ammo icon's name has a place of its own from the start, so there is nothing to reset.
    assert.is_false(shows("Reset this icon"))
    choose(2)
    assert.are.same(MAJOR, h.saved.keys("major", "magic"))
    assert.is_false(shows("Ammo in use"))
    assert.is_false(shows("Reset this icon"))
    fake.press("Choose icon")
    assert.is_true(h.page.popupOpen())
    fake.press("Fractured stabilisation gem")
    assert.is_true(samples.chosen(samples.label("Fractured stabilisation gem")))
    type_(rowField("Zoom %"), "110")
    type_(rowField("Move %"), "-5")
    assert.are.same({ icon = 501, zoom = 110, x = -5, y = 0 }, h.saved.tileIcon(MAJOR[2]))
    local shown = 0
    for _, c in ipairs(fake.created) do
      shown = shown + (fake.shown(c) and c.sprite == 501 and 1 or 0)
    end
    -- The bar's preview, the tile, the panel's picture and the row in its search.
    assert.are.equal(4, shown)
    fake.press("Use its own icon")
    assert.are.same({ zoom = 110, x = -5, y = 0 }, h.saved.tileIcon(MAJOR[2]))
    h.page.closePopups()
    assert.is_false(h.page.popupOpen())
    fake.press("Reset this icon")
    assert.is_not_nil(h.saved.tileIcon(MAJOR[2]))
    fake.press("Click to reset")
    assert.is_nil(h.saved.tileIcon(MAJOR[2]))
    -- A closed search holds no components.
    local held = fake.live(h.root)
    fake.press("Choose icon")
    h.page.closePopups()
    assert.are.equal(held, fake.live(h.root))
  end)

  it("gives one icon its own background, and puts the bar's back", function()
    local h = openPage()
    h.saved.setGroup("major", "background", 0x445566)
    h.page.open()
    choose(2)
    fake.hook(swatch("Background"), "ONCLICK")
    assert.is_true(h.page.popupOpen())
    -- The hex field starts at the bar's colour.
    local hex = fake.find(function(_, d)
      return d.hooks.ONCONTENTCHANGED ~= nil and d.content == "#445566"
    end)
    fake.hook(hex, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "#FFFFFE")
    assert.are.equal(0xFFFFFE, h.saved.tileIcon(MAJOR[2]).background)
    assert.is_nil(h.saved.tileIcon(MAJOR[3]))
    assert.are.equal(0x445566, h.saved.group("major").background)
    local shown = 0
    for _, c in ipairs(fake.created) do
      shown = shown + (fake.shown(c) and c.rgb == 0xFFFFFE and 1 or 0)
    end
    -- The bar's preview, the tile and the panel's picture.
    assert.are.equal(3, shown)
    fake.hook(samples.chip("Same as bar"), "ONCLICK")
    assert.is_nil(h.saved.tileIcon(MAJOR[2]))
  end)

  it(
    "gives one icon a border of its own width, side and shape from its colour popup, and puts the bar's back",
    function()
      local h = openPage()
      choose(2)
      fake.hook(swatch("Border"), "ONCLICK")
      samples.stepUp("Width")
      fake.press("Outside")
      local function own()
        return (h.saved.tileIcon(MAJOR[2]) or {}).border
      end
      assert.are.same({ colour = 0xa6a6a6, width = 2, outside = true, rounded = true }, own())
      assert.is_true(shows("2 px out"))
      assert.are.equal("all", h.saved.group("major").border)
      fake.hook(samples.chip("White"), "ONCLICK")
      assert.are.same({ colour = 0xffffff, width = 2, outside = true, rounded = true }, own())
      fake.hook(samples.chip("Same as bar"), "ONCLICK")
      assert.is_nil(own())
      fake.press("Square")
      assert.are.same({ colour = 0x000000, width = 1, outside = false, rounded = false }, own())
    end
  )

  it("shows an icon's label as its bar's do, by settings of its own, or not at all", function()
    local h = openPage()
    choose(2)
    local function keybind()
      local art = h.saved.tileIcon(MAJOR[2])
      return art and art.labels.keybind
    end
    local bar = {}
    for field, value in pairs(h.saved.group("major").labels.keybind) do
      bar[field] = value
    end
    -- The bar's own values show, with nothing to type them in.
    assert.is_nil(rowField("Keybind"))
    assert.is_true(shows("Off on the bar"))
    labelShows("Name", "Off")
    assert.is_false(shows("Off on the bar"))
    labelShows("Name", "Same as bar")
    labelShows("Keybind", "Own")
    assert.are.same(bar, keybind())
    type_(rowField("Keybind"), "3")
    assert.are.same({ 3, bar.place }, { keybind().x, keybind().place })
    -- A change to the bar no longer reaches it.
    h.saved.setLabel("major", "keybind", "y", 7)
    assert.are.equal(bar.y, keybind().y)
    labelShows("Keybind", "Off")
    assert.are.same({ false, 3 }, { keybind().on, keybind().x })
    assert.is_nil(rowField("Keybind"))
    labelShows("Keybind", "Same as bar")
    assert.is_nil(h.saved.tileIcon(MAJOR[2]))
  end)

  it("puts an icon's own label outside it, and lines one above or below up with each edge in turn", function()
    local h = openPage()
    choose(2)
    local function keybind()
      return h.saved.tileIcon(MAJOR[2]).labels.keybind
    end
    -- The buttons on the row: whether it is outside, then how it aligns.
    local function buttons()
      return onRow("Keybind", function(c)
        return (c.width == 56 or c.width == 28) and c.height == 26 and fake.hasHook(c, "ONCLICK")
      end)
    end
    assert.are.equal(0, #buttons())
    labelShows("Keybind", "Own")
    assert.are.equal(1, #buttons())
    fake.hook(buttons()[1], "ONCLICK", 5, 5)
    assert.are.same({ true, 1 }, { keybind().outside, #buttons() })
    local places = onRow("Keybind", function(c)
      return c.width == 28 and c.height == 28 and fake.hasHook(c, "ONCLICK")
    end)[1]
    fake.hook(places, "ONCLICK", 13, 25)
    assert.are.equal(8, keybind().place)
    -- The bar's own align shows on a row that follows it, as lines with no button.
    local function lines()
      return #onRow("Keybind", function(c)
        return c.width == 14 and c.height == 10
      end)
    end
    h.saved.setLabel("major", "keybind", "outside", true)
    h.saved.setLabel("major", "keybind", "place", 2)
    labelShows("Keybind", "Same as bar")
    assert.are.same({ 1, 0 }, { lines(), #buttons() })
    h.saved.setLabel("major", "keybind", "outside", false)
    h.page.open()
    assert.are.equal(0, lines())
    labelShows("Keybind", "Own")
    fake.hook(buttons()[1], "ONCLICK", 5, 5)
    local aligned = {}
    for i = 1, 3 do
      fake.hook(buttons()[2], "ONCLICK", 5, 5)
      aligned[i] = keybind().align
    end
    assert.are.same({ "right", "left", "center" }, aligned)
    fake.hook(buttons()[1], "ONCLICK", 5, 5)
    assert.are.same({ false, 1 }, { keybind().outside, #buttons() })
  end)

  -- The shown component reading content, and how far down the page it starts and ends.
  local function span(content)
    local c = fake.find(function(_, d)
      return d.content == content
    end)
    local y = place(c).y
    return { y, y + c.height }
  end

  it("keeps the labels outside a big icon in the preview's strip, above it, below it or both", function()
    local h = openPage()
    h.saved.setGroup("major", "size", savedgroups.SIZE_MAX)
    h.saved.setLabel("major", "keybind", "place", 2)
    local strip
    local function inside(content)
      local at = span(content)
      return at[1] >= strip[1] and at[2] <= strip[2]
    end
    h.page.open()
    local stage = fake.find(function(_, d)
      return d.width == 716 and d.height == 60
    end)
    strip = { place(stage).y, place(stage).y + 60 }
    h.saved.setLabel("major", "keybind", "outside", true)
    h.page.open()
    assert.is_true(inside("Q"))
    h.saved.setLabel("major", "count", "place", 8)
    h.saved.setLabel("major", "count", "outside", true)
    h.page.open()
    assert.are.same({ true, true }, { inside("Q"), inside("2") })
  end)

  it(
    "makes no room in the preview for the item names of a bar that holds none, or for labels while bars show",
    function()
      local h = openPage()
      fake.press("Rotation")
      local before = span("Q")
      h.saved.setLabel("rotation", "itemName", "outside", true)
      h.page.open()
      assert.are.same(before, span("Q"))
      fake.press("Major")
      h.saved.setGroupTimer("major", "show", "bars")
      h.page.open()
      local function barTop()
        return place(fake.find(function(_, d)
          return d.rgb == 0x8a96a3 and d.height == 18
        end)).y
      end
      local top = barTop()
      h.saved.setLabel("major", "itemName", "outside", true)
      h.page.open()
      assert.are.equal(top, barTop())
    end
  )

  it("keeps an outside ammo name clear of the ammo text beside it, and in the strip on a big icon", function()
    local h = openPage()
    h.saved.setAmmo("icon", "short", false)
    h.saved.setAmmo("icon", "size", 80)
    h.saved.setAmmoLabel("icon", "name", "outside", true)
    h.saved.setAmmoLabel("icon", "name", "place", 6)
    fake.press("Ammo")
    local name = fake.find(function(_, d)
      return d.content == "Deathspore arrows"
    end)
    local text = fake.find(function(_, d)
      return d.content == "Deathspore arrows 7"
    end)
    assert.is_true(place(name).x + labels.width(name.content, 10) < place(text).x)
    local stage = fake.find(function(_, d)
      return d.width == 716 and d.height == 98
    end)
    h.saved.setAmmoLabel("icon", "name", "place", 8)
    fake.press("Look")
    h.page.open()
    fake.press("Ammo")
    assert.is_true(span("Deathspore arrows")[2] <= place(stage).y + 98)
  end)

  it("gives the ammo icon a background, border and zoom of its own in place of every bar's", function()
    local h = openPage()
    fake.press("Ammo")
    fake.press("Look")
    local function set(label, press)
      local box = onRow(label, function(c)
        return c.width == 150 and fake.hasHook(c, "ONCLICK")
      end)[1]
      fake.hook(box, "ONCLICK", 5, 5)
      press()
      h.page.closePopups()
    end
    set("Background", function()
      fake.hook(samples.chip("White"), "ONCLICK")
    end)
    set("Border", function()
      fake.press("Outside")
    end)
    samples.stepUp("Zoom %")
    local icon = h.saved.ammo().icon
    assert.are.same({ 0xffffff, true, 110 }, { icon.background, icon.border.outside, icon.zoom })
    set("Background", function()
      fake.hook(samples.chip("All bars"), "ONCLICK")
    end)
    assert.are.equal("all", icon.background)
  end)

  it("samples a running buff and a count on the icon chosen, or the cooldown whose label is changed", function()
    local h = openPage()
    -- More than the preview has room for.
    h.saved.setGroup("major", "size", savedgroups.SIZE_MAX)
    for _, key in ipairs(presets.STYLES.magic.rotation) do
      h.saved.add("major", "magic", key)
    end
    h.page.open()
    assert.is_true(shows("22"))
    choose(#tiles())
    assert.is_true(shows("22"))
    labelShows("Cooldown", "Own")
    -- The seconds sit where they do on the HUD, which seldom shows a count beside them.
    assert.are.same({ false, false }, { shows("22"), shows("2") })
    -- On the icon chosen of two that show one ability.
    local function sampleX()
      return place(fake.find(function(_, d)
        return d.content == "22"
      end)).x
    end
    pick("Two-handed")
    for _, key in ipairs({ presets.BY_HANDS[ids.FLURRY_HURRICANE_KEY].two, ids.FLURRY_HURRICANE_KEY }) do
      h.saved.add("major", savedgroups.listId("magic", "two"), key)
    end
    h.page.open()
    local first = sampleX()
    choose(2)
    assert.is_true(sampleX() > first)
  end)

  it("says that Barge on a bar every style shares shows with a melee weapon only", function()
    local h = openPage()
    h.saved.add("major", "magic", "ATTACK_CHARGE")
    h.page.open()
    choose(#tiles())
    assert.is_false(shows("Shows only with a melee weapon"))
    h.saved.setGroup("major", "shared", true)
    h.saved.add("major", nil, "ATTACK_CHARGE")
    h.page.open()
    assert.is_true(shows("Shows only with a melee weapon"))
  end)

  it("names an icon as typed, turning its name on, and leaves the other icons' names off", function()
    local h = openPage()
    choose(2)
    local function field()
      return rowField("Name text")
    end
    type_(field(), "S")
    type_(field(), "Staff")
    local art = h.saved.tileIcon(MAJOR[2])
    assert.are.same({ "Staff", true }, { art.text, art.labels.name.on })
    assert.is_false(h.saved.group("major").labels.name.on)
    -- On the icon in the preview, over the field that holds what was typed.
    assert.is_true(shows("Staff"))
    assert.are.equal("Staff", field().content)
    choose(3)
    assert.are.equal("", field().content)
    choose(2)
    assert.are.equal("Staff", field().content)
    type_(field(), "")
    -- The name was typed before another icon was chosen, so its label stays, and one typed now goes.
    assert.is_true(h.saved.tileIcon(MAJOR[2]).labels.name.on)
    h.saved.resetTileIcon(MAJOR[2])
    h.page.open()
    type_(field(), "S")
    type_(field(), "")
    assert.is_nil(h.saved.tileIcon(MAJOR[2]))
    -- A label turned on by hand stays.
    h.saved.setTileLabel(MAJOR[2], "name", labels.with(h.saved.group("major").labels.name, "on", true))
    h.page.open()
    type_(field(), "S")
    type_(field(), "")
    assert.is_true(h.saved.tileIcon(MAJOR[2]).labels.name.on)
  end)

  it("gives each ability of an icon that shows either by the hands wielded settings of its own", function()
    local h = openPage()
    h.saved.add("major", "magic", ids.FLURRY_HURRICANE_KEY)
    h.page.open()
    choose(#MAJOR + 1)
    assert.is_true(shows("Flurry or Hurricane"))
    local by = presets.BY_HANDS[ids.FLURRY_HURRICANE_KEY]
    type_(rowField("Zoom %"), "150")
    fake.press("Dual wield")
    assert.are.equal("100", tostring(rowField("Zoom %").content))
    type_(rowField("Zoom %"), "120")
    assert.are.same({ 150, 120 }, { h.saved.tileIcon(by.two).zoom, h.saved.tileIcon(by.dual).zoom })
    assert.is_nil(h.saved.tileIcon(ids.FLURRY_HURRICANE_KEY))
    -- The list for one pair of hands shows that pair's ability alone.
    pick("Two-handed")
    h.saved.add("major", savedgroups.listId("magic", "two"), ids.FLURRY_HURRICANE_KEY)
    h.page.open()
    assert.is_false(shows("Flurry or Hurricane"))
    assert.are.equal("150", tostring(rowField("Zoom %").content))
  end)

  it(
    "edits both abilities of such an icon on a bar for every style, whatever hands another bar's list is for",
    function()
      local h = openPage()
      h.saved.setGroup("rotation", "shared", true)
      h.saved.add("rotation", "all", ids.FLURRY_HURRICANE_KEY)
      pick("Two-handed")
      fake.press("Rotation")
      choose(1)
      fake.press("Dual wield")
      type_(rowField("Zoom %"), "150")
      assert.are.equal(150, h.saved.tileIcon(presets.BY_HANDS[ids.FLURRY_HURRICANE_KEY].dual).zoom)
    end
  )

  it("closes a popup open for an icon as another's settings show, or none's, and holds one popup at a time", function()
    local h = openPage()
    h.saved.add("major", savedgroups.listId("magic", "two"), MAJOR[2])
    pick("Two-handed")
    fake.press("Choose icon")
    fake.press("Clear this list")
    fake.press("Click to clear")
    assert.is_false(h.page.popupOpen())
    pick("Any")
    fake.press("Choose icon")
    fake.hook(swatch("Border"), "ONCLICK")
    assert.are.same({ true, false }, { h.page.popupOpen(), shows("Use its own icon") })
    -- The list for every style is empty.
    fake.press("Every style")
    assert.is_false(h.page.popupOpen())
  end)

  it("drops a number left half typed as another icon's settings show, even reported after the click", function()
    local h = openPage()
    choose(2)
    local zoom = rowField("Zoom %")
    zoom.content = "1"
    fake.hook(zoom, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "1")
    choose(3)
    assert.are.equal("100", tostring(zoom.content))
    h.saved.setTileIcon(MAJOR[3], "zoom", 150)
    fake.hook(zoom, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "1")
    assert.are.equal(150, h.saved.tileIcon(MAJOR[3]).zoom)
    -- Typing in it again is saved.
    type_(zoom, "20")
    assert.is_nil(h.saved.tileIcon(MAJOR[3]))
  end)

  it("shows the icons of the profile in use after a switch", function()
    local h = openPage()
    local function shown()
      return fake.find(function(_, d)
        return d.sprite == 501
      end) ~= nil
    end
    h.saved.setTileIcon(MAJOR[1], "icon", 501)
    h.page.open()
    assert.is_true(shown())
    h.saved.newProfile(require("src/settings/templates").LIST[1])
    h.page.open()
    assert.is_false(shown())
  end)

  it("searches icons as the player types, and again once every item is read", function()
    local h = openPage()
    local asked = {}
    h.icons = function(query)
      asked[#asked + 1] = query
      return {}
    end
    h.reading = true
    fake.press("Choose icon")
    assert.is_true(shows("Still reading the game's items"))
    local field = fake.find(function(_, d)
      return d.emptyText == "Find an icon"
    end)
    fake.hook(field, "ONCONTENTCHANGED", 2, " Staff ")
    h.page.follow()
    h.reading = false
    h.page.follow()
    h.page.follow()
    assert.are.same({ "", "staff", "staff" }, asked)
    assert.is_true(shows("No icon has that name"))
  end)

  it("sets a weapon special as equipped or the Essence of Finality's from its right click menu", function()
    local h = openPage()
    for _, key in ipairs({ table.unpack(MAJOR) }) do
      h.saved.remove("major", "magic", key)
    end
    h.saved.add("major", "magic", "WEAPON_INSTABILITY")
    h.page.open()
    fake.hook(tiles()[1], "ONMOUSEOVER")
    local function switch()
      local found = {}
      h.page.menuEntries(nil, function(_, text, action, arg)
        found[#found + 1] = { text = text, action = action, arg = arg }
      end)
      found[#found].action(found[#found].arg)
      return found[#found].text
    end
    assert.are.equal("Use from Essence of Finality", switch())
    assert.is_true(h.saved.fromEssence("WEAPON_INSTABILITY"))
    assert.are.equal("Use from equipped weapon", switch())
    assert.is_false(h.saved.fromEssence("WEAPON_INSTABILITY"))
  end)

  it("offers Remove in the game's right click menu over a tile, which takes its ability off the bar", function()
    local h = openPage()
    local entry = nil
    local function hovered()
      entry = nil
      h.page.menuEntries(nil, function(_, text, action, arg)
        entry = { text = text, action = action, arg = arg }
      end)
      return entry
    end
    assert.is_nil(hovered())
    fake.hook(tiles()[1], "ONMOUSEOVER")
    assert.is_not_nil(hovered().text:match("^Remove %a"))
    entry.action(entry.arg)
    assert.are.same({ table.unpack(MAJOR, 2) }, h.saved.keys("major", "magic"))
  end)

  it("shows the chosen bar as timer bars from its Look tab, in place of its icon settings", function()
    local h = openPage()
    fake.press("Look")
    assert.are.same({ true, false }, { shows("Icon size"), shows("Bar width") })
    fake.press("Bars")
    assert.are.same({ "bars", "icons" }, { h.saved.group("major").timers.show, h.saved.group("rotation").timers.show })
    assert.are.same({ false, true }, { shows("Icon size"), shows("Bar width") })
    pick("Up")
    assert.are.equal("up", h.saved.group("major").timers.grow)
    -- The preview shows the cooling samples that fit its stage as bars, filled by the time each has come back.
    local bars = 0
    fake.find(function(_, d)
      bars = bars + (d.rgb == 0x8a96a3 and d.height == 16 and 1 or 0)
      return false
    end)
    assert.are.equal(2, bars)
    fake.writes = 0
    h.page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("writes nothing redrawing unchanged settings", function()
    local h = openPage()
    h.page.open()
    fake.writes = 0
    h.page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("opens a preview icon's tooltip at the icon's place on the screen", function()
    local h = openPage()
    local icon = fake.find(function(c, d)
      local stage = d.parent and d.parent.parent
      return fake.hasHook(c, "ONMOUSEOVER") and stage ~= nil and stage.parent ~= nil and stage.parent.parent == h.root
    end)
    fake.hook(icon, "ONMOUSEOVER")
    local title = fake.find(function(_, d)
      return d.content == "Incite Fear" and d.parent ~= h.root
    end)
    assert.is_true(title.parent.x > 200, title.parent.x)
  end)

  it(
    "lists Ammo after the bars, with no name, copy or delete, and turns the icon and text on from its Ammo tab",
    function()
      local h = openPage()
      assert.is_true(shows("Off"))
      fake.press("Ammo")
      for _, hidden in ipairs({ "Duplicate", "Delete", "Abilities" }) do
        assert.is_false(shows(hidden), hidden)
      end
      fake.tick(checkOn("Show icon"))
      assert.is_true(shows("Icon"))
      fake.tick(checkOn("Show text"))
      pick("Right")
      local ammo = h.saved.ammo()
      assert.are.same({ true, true, "right" }, { ammo.icon.on, ammo.text.on, ammo.text.align })
      assert.is_true(shows("Icon and text"))
    end
  )

  it(
    "steps the ammo text's size off the HUD's and back, and sets each element's stacks and short name alone",
    function()
      local h = openPage()
      fake.press("Ammo")
      fake.tick(checkOn("Match HUD text size"))
      assert.are.equal("number", type(h.saved.ammo().text.labels.name.size))
      fake.tick(checkOn("Match HUD text size"))
      assert.are.equal("hud", h.saved.ammo().text.labels.name.size)
      fake.tick(checkOn("Short name on icon"))
      pick("Blocks")
      local ammo = h.saved.ammo()
      assert.are.same(
        { false, false, "number", "blocks" },
        { ammo.icon.short, ammo.text.short, ammo.icon.stacks, ammo.text.stacks }
      )
    end
  )

  it(
    "sets where the ammo icon's name goes, puts its labels back, and shows the icon and text each by its own rule",
    function()
      local h = openPage()
      fake.press("Ammo")
      fake.press("Look")
      pick("Under the icon")
      assert.are.equal("under", h.saved.ammo().icon.name)
      h.saved.setAmmoLabel("icon", "name", "place", 2)
      fake.press("Labels")
      fake.press("Reset labels")
      assert.are.equal(8, h.saved.ammo().icon.labels.name.place)
      fake.press("When to show")
      pick("In combat")
      assert.are.same({ "combat", "always" }, { h.saved.ammo().icon.rule.show, h.saved.ammo().text.rule.show })
    end
  )

  it("adds Ammo in use to a bar from the search, showing a spell for magic and arrows for ranged", function()
    local h = openPage()
    h.saved.remove("major", "magic", "AMMO_IN_USE")
    h.page.open()
    fake.press("+")
    fake.hook(
      fake.find(function(_, d)
        return d.emptyText == "Find an ability"
      end),
      "ONCONTENTCHANGED",
      0,
      "ammo in use"
    )
    fake.press("Add")
    assert.are.same(with({ table.unpack(MAJOR, 2) }, "AMMO_IN_USE"), h.saved.keys("major", "magic"))
    assert.is_nil(h.saved.known().AMMO_IN_USE)
    h.page.closePopups()
    local function sample(field, icon)
      return fake.find(function(_, d)
        return d[field] == icon
      end) ~= nil
    end
    local SPELL = id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_INCITE_FEAR
    assert.are.same({ true, false }, { sample("sprite", SPELL), sample("object", 52299) })
    fake.press("Ranged")
    assert.are.same({ false, true }, { sample("sprite", SPELL), sample("object", 52299) })
  end)

  it("writes nothing redrawing the Ammo entry with every tab built, and builds it on its first visit", function()
    local h = openPage()
    local before = fake.live(h.root)
    fake.press("Ammo")
    for _, tab in ipairs({ "Look", "Labels", "When to show", "Ammo" }) do
      fake.press(tab)
    end
    h.page.open()
    fake.writes = 0
    h.page.open()
    h.page.follow()
    assert.are.equal(0, fake.writes)
    assert.is_true(fake.live(h.root) - before <= 330, fake.live(h.root) - before)
  end)
end)
