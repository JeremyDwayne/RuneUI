-- The box over the pages of the options window that searches their settings as the player types.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local listdrag = require("src/ui/listdrag")
local scrollbar = require("src/ui/scrollbar")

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
    assert.is_true(fake.place(samples.label("Expiring border")).y > fake.place(box()).y + box().height)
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

  it("takes a click made where the mouse was on an icon, a profile's dots or a scrollbar as it was typed", function()
    for i = 1, 20 do
      r.saved.setBuffCategory(100 + i, "hidden")
    end
    local on = {
      cooldowns = function()
        return rig.icons()[#rig.icons()]
      end,
      profiles = function()
        return rig.all(function(c)
          return fake.hasHook(c, "ONRELEASE") and c.width == listdrag.TEXT_X
        end)[1]
      end,
      buffs = function()
        rig.press("Hidden")
        return rig.all(function(c)
          return fake.hasHook(c, "ONRELEASE") and c.width == scrollbar.WIDTH and c.x > 0
        end)[1]
      end,
    }
    for page, find in pairs(on) do
      r.window.open(page)
      rig.frame()
      local at = fake.place(find())
      mouse.to(at.x + 5, at.y + 5)
      rig.type("Search settings", "bar")
      mouse.down()
      mouse.up()
      assert.is_false(rig.shows("Open"), page)
    end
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
