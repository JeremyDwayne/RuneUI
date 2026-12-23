local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local colourpicker = require("src/options/colourpicker")
local labeltable = require("src/options/labeltable")
local settings = require("src/settings/settings")

-- A table of a Keybind and a Cooldown label on a root, saving into their settings and logging each save as
-- { field, value, preview, id }. lands, when given, says whether a part shows, and icon has the labels be an icon's.
local function table1(lands, icon)
  local root = fake.component()
  local h = {
    saves = {},
    settings = {
      keybind = { on = true, place = 3, outside = false, align = "center", x = 0, y = 0, size = "hud", colour = "hud" },
      cooldown = {
        on = false,
        place = 5,
        outside = false,
        align = "center",
        x = 0,
        y = 0,
        size = 14,
        colour = "yellow",
      },
    },
    moved = 0,
  }
  h.setting = h.settings.keybind
  local saved = settings.load(fakeStore())
  local deps = {
    popup = colourpicker.create(root, 884, 552, saved, function() end),
    saved = saved,
    get = function(id)
      return h.settings[id]
    end,
    changed = function()
      h.table.show()
    end,
    set = function(id, field, value, preview)
      h.saves[#h.saves + 1] = { field, value, preview == true, id }
      if not preview then
        h.settings[id][field] = value
      end
      return true
    end,
    points = function()
      return 10
    end,
    hudRgb = function()
      return 0xffffff
    end,
    icon = icon,
  }
  local function nothing() end
  local view = {
    wheel = nothing,
    edge = nothing,
    lands = lands or function()
      return true
    end,
    moved = function()
      h.moved = h.moved + 1
    end,
  }
  h.popup = deps.popup
  local rows = { { id = "keybind", label = "Keybind" }, { id = "cooldown", label = "Cooldown" } }
  h.table = labeltable.create(root, 164, 154, 706, rows, deps, view)
  h.table.show()
  return h
end

local function field(content)
  return fake.find(function(_, d)
    return d.hooks.ONCONTENTCHANGED ~= nil and d.content == content
  end)
end

-- The Match style page check box, the one in the open row's settings.
local function matchCheck()
  return fake.find(function(c, d)
    return d.check ~= nil and fake.shown(c) and d.x == 120
  end)
end

-- The row reading label, as its click area.
local function rowOf(label)
  local name = samples.label(label)
  return fake.find(function(c, d)
    return fake.hasHook(c, "ONCLICK") and d.width == 706 and c.parent == name.parent
  end)
end

describe("labeltable", function()
  before_each(fake.reset)

  it(
    "ticks Match style page while size and colour follow the Style page, and unticking gives each its value",
    function()
      local h = table1()
      assert.is_not_nil(field("10"))
      assert.is_true(matchCheck().value)
      fake.tick(matchCheck())
      assert.are.same({ { "size", 10, false, "keybind" }, { "colour", 0xffffff, false, "keybind" } }, h.saves)
      fake.press("+", 3)
      assert.are.same({ "size", 11, false, "keybind" }, h.saves[3])
      assert.is_not_nil(field("11"))
      fake.tick(matchCheck())
      assert.are.same({ h.settings.keybind.size, h.settings.keybind.colour }, { "hud", "hud" })
      -- A size that follows with a colour of its own leaves the box unticked.
      h.settings.keybind.colour = 0xaa0000
      h.table.show()
      assert.is_false(matchCheck().value)
    end
  )

  it("opens another label's settings in place of the first, closing the colour popup", function()
    local h = table1()
    assert.are.same({ "Top right", "Off" }, { samples.label("Top right").content, samples.label("Off").content })
    fake.press("Match HUD")
    assert.is_true(h.popup.isOpen())
    fake.hook(rowOf("Cooldown"), "ONCLICK")
    assert.are.same({ false, 1 }, { h.popup.isOpen(), h.moved })
    assert.is_not_nil(field("14"))
    -- Museo Sans draws 14 and 15 alike.
    fake.press("+", 3)
    assert.are.same({ "size", 16, false, "cooldown" }, h.saves[#h.saves])
  end)

  it("takes no click on its place or colour while its row is scrolled out of view", function()
    local h = table1(function()
      return false
    end)
    local places = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 34 and d.height == 34
    end)
    fake.hook(places, "ONCLICK", 25, 13)
    fake.press("Match HUD")
    assert.are.same({}, h.saves)
    assert.has_error(function()
      samples.chip("Game yellow")
    end)
  end)

  it("picks the place clicked on the nine-place picker, and takes a typed nudge to the left", function()
    local h = table1()
    local places = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 34 and d.height == 34
    end)
    fake.hook(places, "ONCLICK", 25, 13)
    assert.are.same({ "place", 6, false, "keybind" }, h.saves[1])
    fake.hook(field("0"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "-12")
    assert.are.same({ "x", -12, false, "keybind" }, h.saves[2])
  end)

  it("puts an icon's label outside from its list, aligned only above or below, and no other element's", function()
    local h = table1(nil, true)
    local places = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 34 and d.height == 34
    end)
    fake.hook(places, "ONCLICK", 13, 13)
    assert.are.same({ "place", 5, false, "keybind" }, h.saves[1])
    h.table.show()
    fake.press("Outside")
    assert.are.same({ "outside", true, false, "keybind" }, h.saves[2])
    h.table.show()
    -- The middle is the icon now, so the label shows below it and cannot be put there.
    assert.are.same({ true, true }, { samples.label("Outside, bottom") ~= nil, samples.label("Align") ~= nil })
    fake.hook(places, "ONCLICK", 13, 13)
    assert.are.equal(2, #h.saves)
    fake.press("Left")
    assert.are.same({ "align", "left", false, "keybind" }, h.saves[3])
    fake.hook(places, "ONCLICK", 1, 1)
    h.table.show()
    assert.are.same({ true, true }, { samples.label("Outside, top left") ~= nil, samples.label("Align") == nil })
    fake.press("Inside")
    assert.is_false(h.settings.keybind.outside)
    fake.reset()
    table1()
    assert.is_nil(samples.label("Outside"))
  end)

  it("opens the colour popup on a label's colour and saves the colour clicked", function()
    local h = table1()
    fake.press("Match HUD")
    fake.hook(samples.chip("Game yellow"), "ONCLICK")
    assert.are.same({ "colour", "yellow", false, "keybind" }, h.saves[#h.saves])
  end)

  it("opens the colour popup beside the colour's box, on the page", function()
    local h = table1()
    local openBeside, right = h.popup.openBeside, nil
    h.popup.openBeside = function(r, ...)
      right = r
      return openBeside(r, ...)
    end
    fake.press("Match HUD")
    assert.is_true(right - colourpicker.W >= 0, right)
  end)

  it("writes nothing redrawing unchanged settings", function()
    local h = table1()
    fake.writes = 0
    h.table.show()
    assert.are.equal(0, fake.writes)
  end)
end)
