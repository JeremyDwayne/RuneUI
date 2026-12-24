-- The Profiles page of the options window, with the list of profiles over it.
local fake = require("spec/support/fake_ui")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

describe("profiles page", function()
  local r, list

  before_each(function()
    fake.reset()
    r = rig.create()
    list = r.saved.profiles()
    r.window.open("profiles")
    rig.frame()
  end)

  -- The names of the profiles, in order.
  local function names()
    local out = {}
    for i, profile in ipairs(list.list()) do
      out[i] = profile.name
    end
    return out
  end

  -- Clicks the nth mark of the entry reading name in the list of profiles.
  local function mark(name, nth)
    rig.press(list.name(list.active()), 2)
    rig.mark(name, nth)
  end

  it("adds a profile from a preset or the list, and puts it in use", function()
    rig.press("Add", 3)
    assert.are.same({ "Endgame", 2 }, { list.name(list.active()), #names() })
    assert.is_true(r.saved.appearance().meter)
    rig.press("Endgame", 2)
    rig.press("+ New profile")
    assert.are.same({ "Default", "Endgame", "Profile 3" }, names())
    assert.are.equal("Profile 3", list.name(list.active()))
  end)

  it("renames a profile on Save or Enter, and says when another has the name", function()
    list.add("Raids")
    r.window.open("profiles")
    mark("Default", 1)
    rig.type("Default", "Raids")
    rig.press("Save")
    assert.is_true(rig.shows("Pick a name no other profile has."))
    local field = fake.find(function(c)
      return c.content == "Raids" and fake.hasHook(c, "ONCONTENTCHANGED")
    end)
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "Bossing")
    rig.frame()
    assert.are.same({ "Bossing", "Raids" }, names())
    assert.is_false(rig.shows("Save"))
  end)

  it("deletes a profile once that is confirmed, using Default in its place, and never Default", function()
    rig.press("Add", 3)
    mark("Endgame", 3)
    rig.press("Delete")
    assert.are.same({ "Default" }, names())
    assert.is_nil(samples.label("Delete Endgame?"))
    assert.has.errors(function()
      mark("Default", 3)
    end)
  end)

  it("gives the profile as text, and adds one from it, or says what is wrong with the text", function()
    r.saved.setAppearance("playerWidth", 300)
    -- Each heading reads as its button does, and the presets have an Add each.
    rig.press("Export", 2)
    local exported = fake.find(function(_, d)
      return d.emptyText == "Default as one line of text"
    end).content
    r.saved.newProfile()
    r.window.open("profiles")
    rig.type("Paste a shared profile", "Zuk")
    rig.press("Add", 5)
    assert.are.same({ true, 2 }, { rig.shows("That is not a RuneUI profile."), #names() })
    rig.type("Zuk", exported)
    rig.press("Add", 5)
    assert.are.same({ 3, 300 }, { list.active(), r.saved.appearance().playerWidth })
  end)
end)
