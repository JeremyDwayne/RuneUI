-- The Profiles page of the options window: the list of profiles in their groups, and what is under and beside it.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")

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
    local labels = rig.all(function(c)
      return c.content == name
    end)
    local row = fake.parentOf(labels[#labels])
    return rig.all(function(c)
      return fake.parentOf(c) == row and fake.hasHook(c, "ONCLICK")
    end)
  end

  local function click(name, nth)
    fake.hook(hits(name)[nth or 1], "ONCLICK")
    rig.frame()
  end

  -- What the list shows, in order, each group in brackets.
  local function rows()
    local out = {}
    for i, row in ipairs(list.groups.rows()) do
      out[i] = row.id and row.name or "[" .. row.name .. "]"
    end
    return table.concat(out, " ")
  end

  local function inUse()
    return list.name(list.active())
  end

  it("starts a profile from a preset, or from a copy of the one in use, and uses it", function()
    rig.press("Endgame")
    assert.are.same({ "Endgame", true }, { inUse(), r.saved.appearance().meter })
    rig.press("Duplicate")
    assert.are.same({ "Endgame copy", true }, { inUse(), r.saved.appearance().meter })
    assert.are.equal("Default Endgame Endgame copy [Bossing] Zuk Raksha [Skills]", rows())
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
    rig.type("", "Slayer")
    rig.press("Save")
    click("Bossing", 2)
    rig.type("Bossing", "Skills")
    rig.press("Save")
    assert.is_true(rig.shows("Pick a name no other group has."))
    rig.type("Skills", "Zamorak")
    rig.press("Save")
    assert.are.equal("Default [Zamorak] Zuk Raksha [Skills] [Slayer]", rows())
    click("Zamorak", 2)
    rig.press("Delete group")
    assert.are.equal("Default Zuk Raksha [Skills] [Slayer]", rows())
  end)

  it("moves a profile into a group and a group over another by their dots, or with the list beside it", function()
    rig.drag(rig.grips()[1], 0, 40)
    assert.are.equal("[Bossing] Default Zuk Raksha [Skills]", rows())
    -- The line that shows where a group lands keeps out of the other's profiles.
    local grip = rig.grips()[5]
    rig.hold(grip, 0, -50)
    local line = rig.all(function(c)
      return c.height == 3 and c.width > 600
    end)[1]
    assert.are.equal(4 * 28 - 2, line.y)
    fake.hook(grip, "ONRELEASE")
    rig.drag(grip, 0, -5 * 28)
    assert.are.equal("[Skills] [Bossing] Default Zuk Raksha", rows())
    rig.pick("Group", "Skills")
    assert.are.equal("[Skills] Default [Bossing] Zuk Raksha", rows())
    rig.pick("Group", "None")
    assert.are.equal("Default [Skills] [Bossing] Zuk Raksha", rows())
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
    assert.are.same({ "Main", "Main [Bossing] Raksha [Skills]" }, { inUse(), rows() })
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
