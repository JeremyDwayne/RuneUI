-- The Profiles page of the options window: the list of profiles in their groups, and what is under and beside it.
local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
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

  it("starts a profile from a preset, or from a copy of the one in use, and uses it", function()
    rig.press("Endgame")
    assert.are.same({ "Endgame", true }, { inUse(), r.saved.appearance().meter })
    rig.press("Duplicate")
    assert.are.same({ "Endgame copy", true }, { inUse(), r.saved.appearance().meter })
    assert.are.equal("Default Endgame Endgame copy [Bossing Zuk Raksha] [Skills]", rows())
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
    local label, white = samples.label(name), draw.WINDOW.ring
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

  it("deletes the profile in use once that is confirmed, and never the first", function()
    rig.press("Delete profile")
    assert.is_true(rig.shows("Your first profile cannot be deleted."))
    list.rename(list.active(), "Main")
    click("Zuk")
    rig.press("Delete profile")
    assert.is_true(rig.shows("This profile and its settings are deleted, and Main is used in its place."))
    rig.press("Delete")
    assert.are.same({ "Main", "Main [Bossing Raksha] [Skills]" }, { inUse(), rows() })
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
    assert.is_false(rig.shows("Next part"))
  end)

  it("gives a profile too long for the field in parts, one at a time, and adds it once all are pasted", function()
    local font = samples.noise(25000)
    list.store(list.active()).set("appearance", { font = font })
    rig.press("Export profile")
    local field = fake.find(function(_, d)
      return d.emptyText == "Press Export profile to fill this"
    end)
    local parts = {}
    for i = 1, 3 do
      local last = "Part 3 of 3, the last. Copy all of it."
      assert.is_true(rig.shows(i == 3 and last or ("Part %d of 3. Copy all of it, then press Next part."):format(i)))
      parts[i] = field.content
      rig.press("Next part")
    end
    -- After the last comes the first again.
    assert.are.equal(parts[1], field.content)

    local function paste(text)
      rig.type("Paste the text a player shared", text)
      rig.press("Import profile")
    end
    paste(table.concat(parts, "\n"))
    assert.is_true(rig.shows("That is not one whole part. Copy each by itself."))
    paste(parts[1])
    assert.is_true(rig.shows("Part 1 of 3 is in. Now paste part 2."))
    paste(parts[3])
    assert.is_true(rig.shows("Part 3 of 3 is in. Now paste part 2."))
    assert.are.equal("Default", inUse())
    paste(parts[2])
    assert.are.equal("Default 2", inUse())
    assert.are.equal(font, list.store(list.active()).get("appearance").font)
  end)
end)
