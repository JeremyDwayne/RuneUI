-- The Profiles page of the options window: the list of profiles in their groups, and what is under and beside it.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

describe("profiles page", function()
  local r, list

  before_each(function()
    fake.reset()
    r = rig.create()
    list = r.saved.profiles()
    list.groups.add("Bossing")
    list.groups.add("Skills")
    list.add("Zuk", "Bossing")
    list.add("Raksha", "Bossing")
    r.window.open("profiles")
    rig.frame()
  end)

  -- What takes the clicks on the row of the list reading name: the row, then the Edit button of a group.
  local function hits(name)
    local row = rig.row(name)
    return rig.all(function(c)
      return fake.parentOf(c) == row and fake.hasHook(c, "ONCLICK")
    end)
  end

  local function click(name, nth)
    fake.hook(hits(name)[nth or 1], "ONCLICK")
    rig.frame()
  end

  local function rows()
    return samples.profiles(list.groups)
  end

  local function inUse()
    return list.name(list.active())
  end

  it("starts a profile from nothing, a copy or a preset, named after that unless a name is typed", function()
    rig.press("New profile")
    assert.is_true(rig.shows("Everything off and nothing set up", "Copy of Default"))
    rig.press("Create")
    assert.are.same({ "Blank", false }, { inUse(), r.saved.appearance().unitFrames })
    rig.press("New profile")
    rig.press("Endgame")
    rig.press("Create")
    assert.are.same({ "Endgame", true }, { inUse(), r.saved.appearance().meter })
    click("Zuk")
    r.saved.setAppearance("playerWidth", 300)
    rig.press("New profile")
    rig.type("Blank 2", " Solo ")
    rig.press("Copy of Zuk")
    rig.press("Create")
    assert.are.same({ "Solo", 300 }, { inUse(), r.saved.appearance().playerWidth })
    assert.are.equal("Default Blank Endgame [Bossing Zuk Raksha Solo] [Skills]", rows())
  end)

  it("makes the profile on Enter, and none on Esc, Cancel or Enter in another field", function()
    local before = rows()
    rig.press("New profile")
    rig.escape()
    rig.press("New profile")
    rig.press("Cancel")
    assert.are.same({ false, before }, { rig.shows("Create"), rows() })
    rig.press("New profile")
    local field = fake.find(function(c)
      return c.content == "Blank" and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "Blank")
    rig.frame()
    assert.are.same({ false, "Blank" }, { rig.shows("Create"), inUse() })
  end)

  it("closes the dialog when another character's profile is put in use behind it", function()
    r.saved.setCharacter("Alt")
    click("Zuk")
    r.saved.setCharacter("Main")
    rig.press("New profile")
    r.saved.setCharacter("Alt")
    rig.frame()
    assert.is_false(rig.shows("Copy of Default"))
  end)

  it("uses a profile that is clicked, and closes a group that is, saying what is in it", function()
    click("Raksha")
    assert.are.equal("Raksha", inUse())
    click("Bossing")
    assert.is_true(rig.shows("Raksha in use"))
    click("Default")
    assert.is_true(rig.shows("2 profiles", "In use"))
    assert.is_false(rig.shows("Zuk"))
    click("Bossing")
    assert.are.same({ true, false }, { rig.shows("Zuk"), rig.shows("2 profiles") })
  end)

  it("names a group, renames it and takes it away, which leaves its profiles", function()
    rig.press("New group")
    -- Enter saves as Save does.
    local field = fake.find(function(c, d)
      return d.content == "" and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "Slayer")
    rig.frame()
    click("Bossing", 2)
    rig.type("Bossing", "Skills")
    rig.press("Save")
    assert.is_true(rig.shows("Pick a name no other group has."))
    rig.type("Skills", "Zamorak")
    rig.press("Save")
    assert.are.equal("Default [Zamorak Zuk Raksha] [Skills] [Slayer]", rows())
    click("Zamorak", 2)
    rig.press("Delete group")
    assert.are.equal("Default Zuk Raksha [Skills] [Slayer]", rows())
  end)

  -- What the page shows of the row reading name: how many rows down it is, whether its name is indented and whether it
  -- is marked as the group a dragged profile would go in, its name white between two thick white lines.
  local function look(name)
    local label, white = samples.label(name), samples.windowRgb("ring")
    local row = fake.parentOf(label)
    local lines = rig.all(function(c)
      return fake.parentOf(c) == row and c.fill and c.rgb == white and c.height == 3
    end)
    return { row.y // 28 + 1, label.x > 30, label.rgb == white and #lines == 2 }
  end

  it("moves a profile through the list as its dots are dragged, indented in a group that is marked", function()
    click("Zuk")
    rig.holdRow("Default", 28)
    rig.escape()
    assert.are.same({ { 1, false, false }, { 2, true, false } }, { look("Default"), look("Bossing") })
    mouse.up()
    rig.holdRow("Default", 28)
    assert.are.same({ { 2, true, false }, { 1, true, true } }, { look("Default"), look("Bossing") })
    -- Only the profile in use is dark gold.
    assert.is_false(samples.chosen(samples.label("Bossing")))
    -- Past the last profile of the group.
    mouse.to(fake.mouse.x, fake.mouse.y + 3 * 28 - 10)
    rig.frame()
    assert.are.same({ { 4, false, false }, { 1, true, false } }, { look("Default"), look("Bossing") })
    assert.are.equal("Default [Bossing Zuk Raksha] [Skills]", rows())
    mouse.up()
    assert.are.same({ 4, false, false }, look("Default"))
    assert.are.equal("[Bossing Zuk Raksha] Default [Skills]", rows())
  end)

  it("moves a group past another with its profiles, and puts one back on Esc", function()
    rig.holdRow("Bossing", 28)
    -- It is dragged without its profiles.
    assert.are.same({ { 3, true, false }, false }, { look("Bossing"), rig.shows("Zuk") })
    rig.escape()
    assert.are.same({ { 2, true, false }, true }, { look("Bossing"), rig.shows("Zuk") })
    mouse.up()
    assert.are.equal("Default [Bossing Zuk Raksha] [Skills]", rows())
    rig.dragRow("Skills", -28)
    assert.are.equal("Default [Skills] [Bossing Zuk Raksha]", rows())
    rig.dragRow("Raksha", 200)
    assert.are.equal("Default [Skills] [Bossing Zuk] Raksha", rows())
  end)

  it("scrolls no further than the list goes while a long group is dragged without its profiles", function()
    for i = 1, 20 do
      list.add("Boss " .. i, "Bossing")
    end
    r.window.open("profiles")
    rig.holdRow("Bossing", -28)
    mouse.wheel(10)
    assert.is_true(rig.shows("Bossing", "Default", "Skills"))
    rig.escape()
    mouse.wheel(10)
    assert.is_true(rig.shows("Boss 20", "Skills"))
    -- Turned before the mouse moves, while the list still has the profiles, by two rows each, the first time as many as
    -- it has left. The group stays under the mouse.
    list.add("Lone")
    for turns = 2, 6 do
      r.window.open("profiles")
      rig.holdRow("Bossing", 0)
      mouse.wheel(turns)
      mouse.to(fake.mouse.x + 8, fake.mouse.y)
      rig.frame()
      assert.are.same({ 3, true, false }, look("Bossing"))
      mouse.up()
      assert.are.equal("Default Lone [Bossing", rows():sub(1, 21))
    end
  end)

  it("stays scrolled where it was as the wheel turns while a group further down is dragged", function()
    for i = 1, 4 do
      list.add("Lone " .. i)
    end
    for i = 1, 20 do
      list.add("Boss " .. i, "Bossing")
    end
    r.window.open("profiles")
    fake.hook(hits("Lone 1")[1], "ONSCROLLWHEEL", 2)
    assert.is_false(rig.shows("Lone 1"))
    rig.holdRow("Bossing", 5)
    mouse.wheel(10)
    assert.are.same({ false, true }, { rig.shows("Lone 1"), rig.shows("Lone 4", "Bossing", "Skills") })
  end)

  it("puts the profile in use in the group picked beside the list", function()
    rig.pick("Group", "Skills")
    assert.are.equal("[Bossing Zuk Raksha] [Skills Default]", rows())
    rig.pick("Group", "None")
    assert.are.equal("Default [Bossing Zuk Raksha] [Skills]", rows())
  end)

  it("cuts a name too long for its row at two columns", function()
    list.add("Zamorak Necromancy 2000")
    for columns, shows in pairs({ [2] = false, [3] = true }) do
      r.saved.setWindowSize(columns, 13)
      r.window.open("profiles")
      rig.frame()
      assert.are.equal(shows, rig.shows("Zamorak Necromancy 2000"))
    end
  end)

  it("scrolls down to what else it does at one column, with no field out of its place", function()
    r.saved.setWindowSize(1, 13)
    r.window.open("profiles")
    rig.frame()
    local function field(empty)
      return fake.find(function(_, d)
        return d.emptyText == empty
      end)
    end
    local import = "Paste the text a player shared"
    assert.is_nil(field(import))
    local at = fake.place(samples.label("New profile"))
    mouse.to(at.x, at.y)
    mouse.wheel(20)
    rig.frame()
    assert.is_true(rig.inView(field(import)) and rig.inView(samples.label("Import profile")))
    -- Using another profile draws the page again where it was.
    rig.press("Delete profile")
    rig.press("Delete")
    assert.is_true(rig.inView(samples.label("Import profile")))
  end)

  it("starts a profile at one column too, saying under the list what the one picked holds", function()
    r.saved.setWindowSize(1, 11)
    r.window.open("profiles")
    rig.press("New profile")
    assert.is_true(rig.shows("Everything off and nothing set up"))
    rig.press("Copy of Default")
    assert.are.same(
      { true, false },
      { rig.shows("The profile in use, as it is now"), rig.shows("Everything off and nothing set up") }
    )
    rig.press("Create")
    assert.are.equal("Default copy", inUse())
  end)

  -- Opens the page at one column, its list full but not scrolling, and scrolls it past the first two profiles.
  local function scrollPast()
    for i = 1, 2 do
      list.add("Lone " .. i)
    end
    r.saved.setWindowSize(1, 13)
    r.window.open("profiles")
    rig.frame()
    local at = fake.place(samples.label("Lone 1"))
    mouse.to(at.x + 5, at.y + 5)
    mouse.wheel(2)
    rig.frame()
    assert.is_true(fake.place(samples.label("Lone 1")).y < at.y - 2 * 28)
  end

  it("moves the profile whose dots are pressed once the top of the list is scrolled away", function()
    scrollPast()
    rig.dragRow("Zuk", 28)
    assert.are.equal("Default Lone 1 Lone 2 [Bossing Raksha Zuk] [Skills]", rows())
  end)

  it("scrolls the page at one column with the wheel over the dots of a profile too", function()
    scrollPast()
    local row = rig.row("Zuk")
    local at = fake.place(row)
    mouse.to(at.x + 10, at.y + 14)
    mouse.wheel(1)
    rig.frame()
    assert.is_true(fake.place(row).y < at.y)
  end)

  it("goes on with the drag of a profile at one column as the wheel turns, with the page where it was", function()
    scrollPast()
    local at = fake.place(rig.row("Zuk"))
    rig.holdRow("Zuk", 28)
    mouse.wheel(1)
    rig.frame()
    mouse.up()
    rig.frame()
    assert.are.equal("Default Lone 1 Lone 2 [Bossing Raksha Zuk] [Skills]", rows())
    assert.are.same({ x = at.x, y = at.y + 28 }, fake.place(rig.row("Zuk")))
  end)

  it("says all of what is in a closed group at one column, with its name whole beside it", function()
    list.rename(list.active(), "Vorago duo mage")
    list.groups.put(list.entry(list.active()), "Skills")
    list.groups.rename(list.groups.list()[2], "PvM")
    r.saved.setWindowSize(1, 13)
    r.window.open("profiles")
    rig.frame()
    click("PvM")
    assert.is_true(rig.shows("PvM", "Vorago duo mage in use"))
    for _, c in ipairs(fake.created) do
      assert.is_true((c.width or 0) >= 0)
    end
  end)

  it("stays scrolled as it was once a profile further down is used", function()
    for i = 1, 20 do
      list.add("Spare " .. i)
    end
    r.window.open("profiles")
    fake.hook(hits("Spare 5")[1], "ONSCROLLWHEEL", 4)
    assert.are.same({ false, true }, { rig.shows("Spare 5"), rig.shows("Spare 7", "Spare 19") })
    click("Spare 19")
    assert.are.equal("Spare 19", inUse())
    assert.is_true(rig.shows("Spare 7", "Spare 18"))
  end)

  it("renames the profile in use with the button or Enter, and says when it cannot", function()
    rig.press("Rename")
    assert.is_true(rig.shows("Type a new name in the box first."))
    rig.type("Default", "Zuk")
    rig.press("Rename")
    assert.are.same({ true, "Default" }, { rig.shows("Pick a name no other profile has."), inUse() })
    rig.type("Zuk", "Main")
    rig.press("Rename")
    assert.are.same({ false, "Main" }, { rig.shows("Pick a name no other profile has."), inUse() })
    local field = fake.find(function(c)
      return c.content == "Main" and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "Solo")
    assert.are.equal("Solo", inUse())
  end)

  it("deletes the profile in use, the first too, saying what is used in its place", function()
    local shown = {}
    for i, heir in ipairs({ "Zuk", "Raksha", "a new Blank profile" }) do
      rig.press("Delete profile")
      assert.is_true(rig.shows("This profile and its settings are deleted, and " .. heir .. " is used in its place."))
      rig.press("Delete")
      shown[i] = { inUse(), rows() }
    end
    assert.are.same({
      { "Zuk", "[Bossing Zuk Raksha] [Skills]" },
      { "Raksha", "[Bossing Raksha] [Skills]" },
      { "Blank", "Blank [Bossing] [Skills]" },
    }, shown)
  end)

  it("gives the profile as text, and adds one from it, or says what is wrong with the text", function()
    r.saved.setAppearance("playerWidth", 300)
    rig.press("Export profile")
    local exported = fake.find(function(_, d)
      return d.emptyText == "Press Export profile to fill this"
    end).content
    click("Zuk")
    rig.type("Paste the text a player shared", "Zuk")
    rig.press("Import profile")
    assert.are.same({ true, "Zuk" }, { rig.shows("That is not a RuneUI profile."), inUse() })
    rig.type("Paste the text a player shared", exported)
    rig.press("Import profile")
    assert.are.same({ "Default 2", 300 }, { inUse(), r.saved.appearance().playerWidth })
  end)
end)
