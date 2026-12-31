-- What a page of the options window lists and does: its parts and their icons, the buttons over its preview, and the
-- search that opens a setting's page.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
local presets = require("src/data/presets")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local templates = require("src/settings/templates")

describe("options page", function()
  local r, saved

  before_each(function()
    fake.reset()
    r = rig.create()
    saved = r.saved
  end)

  it("turns a module off from the sidebar and a part from its header, keeping its settings", function()
    r.window.open("cooldowns")
    rig.press("Cooldown manager")
    fake.tick(fake.tickBeside("Cooldown manager"))
    rig.frame()
    assert.is_false(saved.appearance().cooldownBars)
    assert.is_true(rig.shows("Hidden: Cooldown manager is off", "Icon size"))
    fake.tick(fake.tickBeside("Cooldown manager"))
    rig.press("Enable bar")
    assert.is_false(saved.cooldownBar("major").on)
    assert.is_true(rig.shows("Hidden: turned off", "Icon size"))
    rig.press("Major")
    assert.is_true(rig.shows("Off"))
  end)

  it("opens the page of a setting the search found, with the setting marked", function()
    r.window.open("global")
    for typed, found in pairs({
      ["prayer bar"] = "Prayer bar height",
      ["swipe op"] = "Global cooldown swipe",
      ["of combat op"] = "Out of combat",
      ["custom name"] = "Custom name",
    }) do
      rig.type("Search settings", typed)
      rig.press("Open")
      assert.is_true(samples.chosen(samples.label(found)), found)
    end
    -- It marks nothing once another page shows.
    rig.press("Unit frames")
    assert.is_false(samples.chosen(samples.label("Prayer bar height")))
  end)

  it("scrolls to every setting of a page too long for the window, and stays there as one is changed", function()
    local function seen(label)
      return rig.inView(samples.label(label))
    end
    r.window.open("global")
    local last = "Expiring flash"
    -- With no texture they all fit.
    assert.is_true(seen(last))
    rig.pick("Bar texture", "Weathered")
    assert.are.same({ true, false }, { seen("Bar texture"), seen(last) })
    local at = fake.place(samples.label("Bar texture"))
    mouse.to(at.x, at.y)
    mouse.wheel(1)
    assert.is_true(seen(last))
    rig.pick("Bar texture", "Ribs")
    rig.pick("Out of combat", "Fade")
    assert.is_true(seen(last))
    -- What the search finds shows wherever it is.
    rig.press("Unit frames")
    rig.type("Search settings", last)
    rig.press("Open")
    assert.is_true(seen(last))
  end)

  it("lays out a colour's popup again a frame after it starts to change with health", function()
    r.window.open("frames")
    rig.frame()
    rig.click("Lifepoints colour")
    rig.press("Colour by health")
    assert.is_true(rig.shows("Health left"))
  end)

  it("adds a bar, then names, copies, moves and deletes it from the list over the preview", function()
    -- The bars after the five a new profile has.
    local function titles()
      local list = {}
      for i, name in ipairs(saved.cooldownBarNames()) do
        list[i] = saved.cooldownBar(name).title
      end
      return table.concat(list, ", ", 6)
    end
    r.window.open("cooldowns")
    rig.press("Major")
    rig.press("+ New bar")
    assert.is_true(rig.shows("Bar 3", "Nothing on this bar yet. Click the + to add to it."))
    rig.press("Bar 3")
    rig.mark("Bar 3", 1)
    rig.type("Bar 3", "Zuk")
    rig.press("Save")
    rig.press("Zuk")
    rig.mark("Zuk", 2)
    assert.are.equal("Zuk, Zuk copy", titles())
    rig.press("Zuk copy")
    rig.dragRow("Zuk copy", -28)
    assert.are.equal("Zuk copy, Zuk", titles())
    rig.mark("Zuk copy", 3)
    assert.is_true(rig.shows("Delete Zuk copy?"))
    rig.press("Delete")
    assert.are.equal("Zuk", titles())
    -- The first of the tab shows in place of what went.
    assert.is_true(rig.shows("Major"))
  end)

  it("says why a bar the game has no room for is not copied", function()
    r = rig.create({
      room = function()
        return false
      end,
    })
    local bars = #r.saved.cooldownBarNames()
    r.window.open("cooldowns")
    rig.press("Major")
    rig.mark("Major", 2)
    assert.is_true(rig.shows("The game has no room for more icons"))
    assert.are.equal(bars, #r.saved.cooldownBarNames())
  end)

  it("opens edit mode on the part from Move, once the part is on", function()
    saved.setAppearance("playerFrame", false)
    r.window.open("frames")
    rig.press("Move")
    assert.are.same({ true, false }, { rig.shows("Turn it on to move it."), r.window.editing() })
    rig.press("Enable frame")
    rig.press("Move")
    assert.is_true(r.window.editing())
  end)

  it("moves an added bar of buffs no higher than the first of those", function()
    local first, second = saved.addBuffRow(), saved.addBuffRow()
    r.window.open("buffs")
    rig.press("Combat buffs")
    local title = saved.addedBuffRow(second).title
    rig.holdRow(title, -300)
    -- Under the last of those every profile has.
    assert.are.equal(rig.row("Upkeep buffs").y + 28, rig.row(title).y)
    mouse.up()
    assert.are.same({ second, first }, saved.addedBuffRowNames())
  end)

  it("says what a new bar of buffs needs before it can be moved", function()
    r.window.open("buffs")
    rig.press("Combat buffs")
    rig.press("+ New bar")
    rig.press("Move")
    assert.are.same({ true, false }, { rig.shows("Add an icon to move it."), r.window.editing() })
  end)

  it("shows the settings of an icon picked from the list, and the bar's again once it is taken off", function()
    local first = saved.barAbilities("major", "magic")[2]
    local name = presets.INFO[first].name
    r.window.open("cooldowns")
    rig.press("All icons")
    rig.press(name)
    assert.is_true(rig.shows(name, "Custom name", "Remove", "Changes show on every bar with this icon."))
    assert.is_false(rig.shows("Icon size"))
    rig.press("Remove")
    assert.is_true(rig.shows("All icons", "Icon size"))
    assert.are_not.equal(first, saved.barAbilities("major", "magic")[2])
  end)

  it("finds the game's items once they are read, on the pages that search them, until the window closes", function()
    local reads = 0
    r = rig.create({
      readItem = function(objID)
        reads = reads + 1
        return objID == 9000 and "Stormstone" or nil, true
      end,
    })
    r.window.open("frames")
    rig.frame()
    assert.are.equal(0, reads)
    for page, open in pairs({
      cooldowns = function()
        rig.drag(rig.icons()[1], 0, 0)
        rig.press("Choose")
        return "Find a picture"
      end,
      buffs = function()
        rig.press("+")
        return "Find by name"
      end,
    }) do
      r.window.open(page)
      rig.frame()
      rig.type(open(), "stormst")
      assert.are.same({ true, false }, { rig.shows("Still reading the game's items"), rig.shows("Stormstone") }, page)
      for _ = 1, 400 do
        rig.frame()
      end
      assert.is_true(rig.shows("Stormstone"), page)
      -- Building the window again, as for another profile, keeps them.
      reads = 0
      r.window.open(page)
      rig.frame()
      assert.are.equal(0, reads)
      rig.press("Done")
      rig.frame()
    end
  end)

  it("applies the ticked sections to the parts ticked, and nothing while either has none", function()
    local width = saved.appearance().targetWidth
    saved.setAppearance("playerWidth", 300)
    saved.setAppearance("playerReversed", true)
    r.window.open("frames")
    rig.press("Apply to")
    rig.press("Apply")
    assert.are.same({ true, false }, { rig.shows("Apply Player to"), saved.appearance().targetReversed })
    -- After the part itself and what Match width lists.
    fake.press("Target", 3)
    fake.press("Layout", 2)
    rig.press("Apply")
    assert.are.same({ false, true, width }, {
      rig.shows("Apply Player to"),
      saved.appearance().targetReversed,
      saved.appearance().targetWidth,
    })
  end)

  it("puts the ticked sections back as a new profile has them", function()
    local _, new = templates.made(templates.START)
    saved.setAppearance("playerWidth", 300)
    saved.setAppearance("playerReversed", true)
    r.window.open("frames")
    rig.press("Reset")
    fake.press("Style", 2)
    rig.press("Reset", 2)
    local now = saved.appearance()
    assert.are.same({ new.appearance.playerWidth, true }, { now.playerWidth, now.playerReversed })
  end)
end)
