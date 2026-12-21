local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local colourpicker = require("src/colourpicker")
local labeltable = require("src/labeltable")

-- A table of one Keybind label on a root, saving into its setting and logging each save. lands, when given, says
-- whether the row shows.
local function table1(lands)
  local root = fake.component()
  local h = { saves = {}, setting = { on = true, place = 3, x = 0, y = 0, size = "hud", colour = "hud" } }
  local deps = {
    popup = colourpicker.create(root, { w = 884, h = 552 }),
    value = function()
      return h.setting
    end,
    set = function(_, field, value, preview)
      h.saves[#h.saves + 1] = { field, value, preview == true }
      if not preview then
        h.setting[field] = value
      end
      h.table.show()
    end,
    points = function()
      return 10
    end,
    hudRgb = function()
      return 0xffffff
    end,
    recent = function()
      return {}
    end,
    addRecent = function() end,
    lands = lands,
  }
  h.table = labeltable.create(root, 164, 154, 706, { { id = "keybind", label = "Keybind" } }, deps)
  h.table.show()
  return h
end

local function field(content)
  return fake.find(function(_, d)
    return d.hooks.ONCONTENTCHANGED ~= nil and d.content == content
  end)
end

-- The HUD check box, the right of a row's two.
local function hudCheck()
  return fake.find(function(c, d)
    return d.check and d.x > 164 + 100 and fake.shown(c)
  end)
end

describe("labeltable", function()
  before_each(fake.reset)

  it("ticks HUD for a size that follows the Style page, and steps on from the points it stands for", function()
    local h = table1()
    assert.is_not_nil(field("10"))
    fake.tick(hudCheck())
    assert.are.same({ "size", 10, false }, h.saves[1])
    fake.press("+", 3)
    assert.are.same({ "size", 11, false }, h.saves[2])
    assert.is_not_nil(field("11"))
    fake.tick(hudCheck())
    assert.are.same({ "size", "hud", false }, h.saves[3])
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
    assert.are.same({ "place", 6, false }, h.saves[1])
    fake.hook(field("0"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "-12")
    assert.are.same({ "x", -12, false }, h.saves[2])
  end)

  it("opens the colour popup on a label's colour and saves the colour clicked", function()
    local h = table1()
    fake.press("Match HUD")
    fake.hook(samples.chip("Game yellow"), "ONCLICK")
    assert.are.same({ "colour", "yellow", false }, h.saves[#h.saves])
  end)

  it("writes nothing redrawing unchanged settings", function()
    local h = table1()
    fake.writes = 0
    h.table.show()
    assert.are.equal(0, fake.writes)
  end)
end)
