-- The box over the pages of the options window that searches their settings as the player types.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

describe("search box", function()
  local r

  before_each(function()
    fake.reset()
    r = rig.create()
    r.window.open("global")
    rig.frame()
  end)

  local function box()
    return fake.find(function(_, d)
      return d.emptyText == "Search settings"
    end)
  end

  -- What spans the window behind the open list and takes the click that closes it.
  local function sheet()
    local list = fake.parentOf(fake.parentOf(fake.parentOf(fake.parentOf(samples.label("Open")))))
    return rig.all(function(c)
      return fake.parentOf(c) == fake.parentOf(list) and fake.hasHook(c, "ONCLICK")
    end)[1]
  end

  it("lists what is found under it while something is typed", function()
    assert.is_false(rig.shows("Open"))
    rig.type("Search settings", "prayer bar")
    assert.is_true(rig.shows("Prayer bar height", "Unit frames, Player, Layout"))
    rig.type("Search settings", "expiring border")
    assert.are.same({ true, false }, { rig.shows("Expiring border"), rig.shows("Prayer bar height") })
    assert.is_true(samples.place(samples.label("Expiring border")).y > samples.place(box()).y + box().height)
    rig.type("Search settings", "")
    assert.is_false(rig.shows("Open"))
  end)

  it("is empty again once a setting is picked, on Esc, or on a click elsewhere", function()
    for _, close in ipairs({
      function()
        fake.press("Prayer bar height")
      end,
      rig.escape,
      function()
        fake.hook(sheet(), "ONCLICK")
      end,
    }) do
      rig.type("Search settings", "prayer bar")
      close()
      assert.are.same({ "", false }, { box().content, rig.shows("Open") })
      -- What the client still reports of it as the player leaves the box.
      fake.hook(box(), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS, "prayer bar")
      assert.are.equal("", box().content)
    end
  end)

  it("opens the setting clicked in its list though the mouse was on an icon under that as it was typed", function()
    r.window.open("cooldowns")
    rig.frame()
    local icon = samples.place(rig.icons()[#rig.icons()])
    mouse.to(icon.x + 5, icon.y + 5)
    rig.type("Search settings", "bar")
    mouse.down()
    mouse.up()
    assert.is_false(rig.shows("Open"))
  end)

  it("takes a click while its list is open, and is under every other popup", function()
    rig.type("Search settings", "bar")
    assert.is_true(fake.above(box(), sheet()))
    rig.escape()
    rig.press("Reset")
    local title = samples.label("Reset Global settings")
    assert.is_true(title ~= nil and fake.above(title, box()))
  end)
end)
