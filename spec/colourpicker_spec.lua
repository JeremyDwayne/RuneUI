local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local colour = require("src/lib/colour")
local colourpicker = require("src/options/colourpicker")
local grab = require("src/ui/grab")
local grid = require("src/options/grid")
local settings = require("src/settings/settings")
local shades = require("src/options/shades")
local style = require("src/settings/style")

-- The size of the page the popup opens on, and the box it opens from unless a spec gives another.
local W, H = 1200, 584
local BOX = { x = 300, y = 100, w = 128, h = 26 }
local STYLE_RGB, DEFAULT_RGB = 0x5fd3ff, 0xb01e1e
local CHOICES = {
  { id = "default", label = "Default" },
  { id = "style", label = "Combat style" },
  { id = "gold", label = "Gold" },
  { id = "blue", label = "Blue" },
  { id = "red", label = "Red" },
}
local label, chip = samples.label, samples.chip
local results = ui.InputFieldActionResult

-- The popup open from box, BOX when nil, for a colour that starts at value and, with changes, can change with health.
-- Holds { popup, saved, value, health, saves, shown }: saves is how often a value was saved and shown how often one
-- was only shown. rowsFor(value), optional, gives the rows under it.
local function open(value, changes, box, rowsFor)
  local root = fake.component()
  root:SetSize(W, H)
  local h = { saved = settings.load(fakeStore()), value = value, health = false, saves = 0, shown = 0 }
  h.popup = colourpicker.create(root, W, H, h.saved, function() end)
  local function access(name)
    return {
      get = function()
        return h[name]
      end,
      set = function(to, unsaved)
        h[name] = to
        local count = unsaved and "shown" or "saves"
        h[count] = h[count] + 1
        h.popup.redraw()
      end,
    }
  end
  local row = access("value")
  row.label, row.choices, row.health = "Lifepoints colour", CHOICES, changes and access("health") or nil
  row.rgbOf = function(held)
    return style.colourRgb(held, DEFAULT_RGB, STYLE_RGB)
  end
  row.gear = rowsFor and function()
    return rowsFor(h.value)
  end
  h.popup.open({ row = row }, box or BOX)
  return h
end

-- The shown field reading text.
local function field(text)
  return fake.find(function(c, d)
    return d.content == text and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
end

local function hexField()
  return fake.find(function(c, d)
    return fake.hasHook(c, "ONCONTENTCHANGED") and tostring(d.content):sub(1, 1) == "#"
  end)
end

local function type_(at, contents)
  fake.hook(at, "ONCONTENTCHANGED", results.CONTENT_CHANGE, contents)
  fake.hook(at, "ONCONTENTCHANGED", results.SUBMIT, contents)
end

-- The hit area of a part of the popup that holds a press: the shades by width shades.W, the hues by 14 and the opacity
-- by height 14.
local function strip(side, size)
  return fake.find(function(c, d)
    return d[side] == size and fake.hasHook(c, "ONRELEASE")
  end)
end

-- Presses at x, y on area and lets go there.
local function press(area, x, y)
  fake.hook(area, "ONCLICK", x, y)
  fake.hook(area, "ONRELEASE")
end

describe("colourpicker", function()
  before_each(fake.reset)

  it("opens under its box, or beside a low one, on the side with room", function()
    local function at(box)
      fake.reset()
      open("default", false, box)
      local popup = fake.find(function(_, d)
        return d.width == colourpicker.W and d.x > 0
      end)
      assert.is_true(popup.y >= 0 and popup.y + popup.height <= H)
      for _, area in ipairs({ strip("width", shades.W), strip("width", 14), strip("height", 14) }) do
        assert.is_true(area.x > popup.x and area.x + area.width < popup.x + popup.width)
        assert.is_true(area.y > popup.y and area.y + area.height < popup.y + popup.height)
      end
      return { popup.x, popup.y }
    end
    assert.are.same({ 300 + 128 + 8 - colourpicker.W, 126 }, at(BOX))
    assert.are.equal(428, at({ x = 300, y = 540, w = 128, h = 26 })[1])
    assert.are.equal(900 - colourpicker.W, at({ x = 900, y = 540, w = 128, h = 26 })[1])
  end)

  it("picks a chip's colour and shows its hex, and closes on a click anywhere else", function()
    local h = open("default")
    fake.hook(chip("Gold"), "ONCLICK")
    assert.are.same({ "gold", "#F2C66D", 1 }, { h.value, hexField().content, h.saves })
    fake.hook(
      fake.find(function(c, d)
        return fake.hasHook(c, "ONCLICK") and d.width == W and d.height == H
      end),
      "ONCLICK"
    )
    assert.are.same({ false, 1 }, { h.popup.isOpen(), h.saves })
  end)

  it("saves a typed hex colour among the recent ones on Enter, and ignores an invalid one", function()
    local h = open("default")
    local hex = hexField()
    for _, typed in ipairs({ "#12345", "#12345G" }) do
      type_(hex, typed)
    end
    fake.hook(hex, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "#123456")
    assert.are.same({ "default", 0 }, { h.value, h.saves })
    fake.hook(hex, "ONCONTENTCHANGED", results.SUBMIT, "#123456")
    assert.are.same({ 0x123456, { 0x123456 } }, { h.value, h.saved.recentColours() })
  end)

  it("shows a dragged colour as the cursor moves and saves it once on release", function()
    local h = open(0x3a8dde)
    local square = strip("width", shades.W)
    fake.mouse.x, fake.mouse.y = 500, 300
    fake.hook(square, "ONCLICK", shades.W, 0)
    fake.mouse.x, fake.mouse.y = 400, 350
    grab.follow()
    local dragged = h.value
    local _, sat, v = colour.hsv(dragged)
    assert.are.same({ 0.5, 0.5 }, { math.floor(sat * 10 + 0.5) / 10, math.floor(v * 10 + 0.5) / 10 })
    grab.follow()
    assert.are.same({ 2, 0 }, { h.shown, h.saves })
    fake.hook(square, "ONRELEASE")
    assert.are.same({ dragged, 1, { dragged } }, { h.value, h.saves, h.saved.recentColours() })
  end)

  it("puts back the colour from before a drag it closes on", function()
    local h = open("default")
    fake.hook(strip("width", shades.W), "ONCLICK", shades.W, 0)
    h.popup.close()
    assert.are.same({ "default", 0, false }, { h.value, h.saves, h.popup.isOpen() })
  end)

  it("puts back the colour as another mouse button is pressed, on the strip held or on another", function()
    for _, width in ipairs({ shades.W, 14 }) do
      fake.reset()
      local h = open(0x3a8dde)
      local square, other = strip("width", shades.W), strip("width", width)
      fake.hook(square, "ONCLICK", shades.W, 0)
      assert.are_not.equal(0x3a8dde, h.value)
      fake.hook(other, "ONCLICK", 5, 5)
      fake.mouse.x = 40
      grab.follow()
      fake.hook(square, "ONRELEASE")
      fake.hook(other, "ONRELEASE")
      assert.are.same({ 0x3a8dde, 0 }, { h.value, h.saves })
    end
  end)

  it("has the rows of the colour picked under it, once a press that picks one ends", function()
    local rows = {}
    for i, size in ipairs({ "Border size", "Corners" }) do
      rows[i] = { kind = "check", label = size, get = function() end, set = function() end }
    end
    local h = open("default", nil, nil, function(value)
      return value ~= "default" and rows or {}
    end)
    assert.is_nil(label("Corners"))
    local square = strip("width", shades.W)
    fake.hook(square, "ONCLICK", shades.W, 0)
    assert.are.same({ "number", nil }, { type(h.value), label("Corners") })
    fake.hook(square, "ONRELEASE")
    assert.are.same({ 1, true }, { h.saves, label("Corners") ~= nil })
    fake.hook(chip("Default"), "ONCLICK")
    assert.is_nil(label("Corners"))
  end)

  it("moves the hue mark when a hue is picked for a grey, whose colour the hue does not change", function()
    local h = open(0xffffff)
    local hues = strip("width", 14)
    local mark = fake.find(function(_, d)
      return d.width == 18 and d.height == 4
    end)
    press(hues, 0, 100)
    local low = mark.y
    press(hues, 0, 0)
    assert.are.same({ 100, 0xffffff }, { low - mark.y, h.value })
    press(strip("width", shades.W), shades.W, 0)
    assert.are.equal(0xff0000, h.value)
  end)

  it("keeps following the combat style at another opacity, and makes another named one a colour of its own", function()
    local h = open("style")
    press(strip("height", 14), strip("height", 14).width // 4, 5)
    assert.are.same({ "style@25", "25", {} }, { h.value, field("25").content, h.saved.recentColours() })
    type_(field("25"), "100")
    assert.are.equal("style", h.value)
    h.popup.close()
    h = open("default")
    type_(field("100"), "0")
    assert.are.equal(colour.with(DEFAULT_RGB, 0), h.value)
  end)

  it("keeps the opacity for a colour typed or picked, but makes one picked over a clear one solid", function()
    local h = open(colour.with(0x112233, 60))
    type_(hexField(), "#445566")
    assert.are.same({ colour.with(0x445566, 60), { 0x445566 } }, { h.value, h.saved.recentColours() })
    local picks = {
      function()
        type_(hexField(), "#3A8DDE")
      end,
      -- The first recent colour, a square of 16.
      function()
        fake.hook(
          fake.find(function(c, d)
            return fake.hasHook(c, "ONCLICK") and d.width == 16 and d.height == 16
          end),
          "ONCLICK"
        )
      end,
      function()
        press(strip("width", shades.W), 100, 10)
      end,
    }
    for _, pick in ipairs(picks) do
      fake.reset()
      h = open(colour.with(0, 0))
      h.saved.addRecentColour(0x3a8dde)
      h.popup.redraw()
      pick()
      assert.are.equal(100, colour.opacity(h.value))
    end
  end)

  describe("for a colour that changes with health", function()
    -- The popup with that turned on for a colour that starts as Default, a red, whose marks are Default at full health
    -- and Gold at 20%, which stands apart from red. Returns it, and the hit areas of the health left's strip and the
    -- missing health's.
    local function turnedOn()
      local h = open("default", true)
      fake.press("Colour by health")
      local strips = {}
      fake.find(function(c, d)
        strips[#strips + 1] = d.width == grid.COLUMN_W + 14 and fake.hasHook(c, "ONRELEASE") and c or nil
        return false
      end)
      h.saves, h.shown = 0, 0
      return h, strips[1], strips[2]
    end

    -- The marks of part, the health left's when nil, as "percent colour" each.
    local function marks(h, part)
      local out = {}
      for i, mark in ipairs(h.health[part or "left"]) do
        out[i] = mark.at .. " " .. mark.colour
      end
      return out
    end

    -- Where a percent sits across a strip's hit area.
    local function across(percent)
      return 7 + grid.COLUMN_W * percent // 100
    end

    it("turns on, keeping the colour at full health, and off again to it", function()
      local h = turnedOn()
      assert.are.same({ "100 default", "20 gold" }, marks(h))
      assert.is_truthy(label("Health left"))
      fake.press("Colour by health")
      assert.are.same({ nil, false, "default" }, { label("Health left"), h.health.on, h.value })
      fake.hook(chip("Blue"), "ONCLICK")
      assert.are.equal("blue", h.value)
    end)

    it("picks the chosen mark's colour, in the health left and the missing health each", function()
      local h, left, missing = turnedOn()
      fake.hook(chip("Red"), "ONCLICK")
      press(left, across(100), 5)
      fake.hook(chip("Blue"), "ONCLICK")
      press(missing, across(12), 5)
      fake.hook(chip("Gold"), "ONCLICK")
      assert.are.same({ "100 blue", "20 red" }, marks(h))
      assert.are.same({ "100 default", "12 gold" }, marks(h, "missing"))
      assert.are.equal("default", h.value)
    end)

    it("adds a mark where a strip is pressed and drags it, saving once on release", function()
      local h, left = turnedOn()
      fake.mouse.x, fake.mouse.y = 300, 300
      fake.hook(left, "ONCLICK", across(60), 5)
      fake.mouse.x = 300 - 32
      grab.follow()
      assert.are.equal(0, h.saves)
      fake.hook(left, "ONRELEASE")
      assert.are.same({ 1, { "100 default", "50 " .. h.health.left[2].colour, "20 gold" } }, { h.saves, marks(h) })
      fake.press("Remove")
      fake.press("Remove")
      -- The last mark stays.
      assert.are.same({ { "100 default" }, nil }, { marks(h), label("Remove") })
    end)

    it("puts the marks back when it closes on a drag, and saves nothing for a mark only chosen", function()
      local h, left = turnedOn()
      press(left, across(20) + 4, 5)
      fake.hook(left, "ONCLICK", across(60), 5)
      assert.are.equal(3, #marks(h))
      h.popup.close()
      assert.are.same({ { "100 default", "20 gold" }, 0 }, { marks(h), h.saves })
    end)

    it("takes a typed percent only once it is between the marks either side", function()
      local h, left = turnedOn()
      press(left, across(100), 5)
      local percent = field("100")
      fake.hook(percent, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "9")
      assert.are.same({ "100 default", "20 gold" }, marks(h))
      fake.hook(percent, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "90")
      assert.are.same({ "90 default", "20 gold" }, marks(h))
      -- One out of range as a press on the strip takes the focus is dropped.
      fake.hook(percent, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "9")
      fake.hook(left, "ONCLICK", across(90), 5)
      fake.hook(percent, "ONCONTENTCHANGED", results.SUBMIT_ON_FOCUS_LOSS, "9")
      h.popup.close()
      assert.are.same({ { "90 default", "20 gold" }, 1 }, { marks(h), h.saves })
      -- A field can report once more after the popup has gone.
      fake.writes = 0
      fake.hook(percent, "ONCONTENTCHANGED", results.SUBMIT, "30")
      assert.are.same({ 0, 1 }, { fake.writes, h.saves })
    end)

    it("keeps Before at the colour the chosen mark had", function()
      local h, left = turnedOn()
      local before = fake.find(function(c, d)
        return d.width == 104 and d.height == 16 and fake.hasHook(c, "ONCLICK")
      end)
      fake.hook(chip("Blue"), "ONCLICK")
      press(left, across(100), 5)
      press(left, across(20), 5)
      fake.hook(chip("Red"), "ONCLICK")
      fake.hook(before, "ONCLICK")
      assert.are.same({ "100 default", "20 blue" }, marks(h))
    end)

    it("makes no writes on a redraw with nothing changed", function()
      local h = turnedOn()
      fake.writes = 0
      h.popup.redraw()
      assert.are.equal(0, fake.writes)
    end)
  end)
end)
