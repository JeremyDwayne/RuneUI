local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local colour = require("src/lib/colour")
local colourpicker = require("src/options/colourpicker")
local form = require("src/ui/form")
local settings = require("src/settings/settings")

local STYLE_RGB = 0x5fd3ff
local CHOICES = { { id = "default", label = "Default" }, { id = "style", label = "Combat style" } }

-- The popup open for a colour that starts at value, and what it holds: { popup, saved, value, sets }, sets being each
-- value set with whether it was only shown.
local function open(value)
  local root = fake.component()
  local h = { saved = settings.load(fakeStore()), value = value, sets = {} }
  h.popup = colourpicker.create(root, 884, 552, h.saved, function() end)
  h.setting = {
    choices = CHOICES,
    get = function()
      return h.value
    end,
    rgbOf = function(held)
      local id, opacity = colour.split(held)
      return id == "style" and colour.with(STYLE_RGB, opacity) or held == "default" and 0x445566 or held
    end,
    set = function(to, unsaved)
      h.value = to
      h.sets[#h.sets + 1] = { to, unsaved == true }
      h.popup.redraw()
    end,
  }
  h.popup.openBeside(300, 100, 128, h.setting)
  return h
end

-- The field on the Opacity row.
local function percent()
  return samples.onRow("Opacity", function(c)
    return fake.hasHook(c, "ONCONTENTCHANGED")
  end)[1]
end

local function type_(field, contents)
  field.content = contents
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, contents)
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, contents)
end

describe("colourpicker", function()
  before_each(fake.reset)

  it("shows a press on the opacity strip as it is held and saves it on release, keeping the colour", function()
    local h = open(0x112233)
    local strip = fake.find(function(c, d)
      return fake.hasHook(c, "ONRELEASE") and d.height == 14
    end)
    fake.hook(strip, "ONCLICK", strip.width // 4, 5)
    assert.are.same({ { colour.with(0x112233, 25), true } }, h.sets)
    assert.are.equal("25", percent().content)
    fake.hook(strip, "ONRELEASE")
    assert.are.same({ colour.with(0x112233, 25), false }, h.sets[2])
    -- Another opacity is not another colour.
    assert.are.same({}, h.saved.recentColours())
  end)

  it(
    "keeps following the combat style at another opacity, and makes another named colour a colour of its own",
    function()
      local h = open("style")
      type_(percent(), "40")
      assert.are.same({ "style@40", "Style 40%" }, { h.value, form.colourName(h.setting, h.value) })
      type_(percent(), "100")
      assert.are.equal("style", h.value)
      h.popup.close()
      h = open("default")
      type_(percent(), "0")
      assert.are.same({ colour.with(0x445566, 0), "0%" }, { h.value, form.colourName(h.setting, h.value) })
    end
  )

  it("keeps the opacity for a colour typed or picked, and remembers that colour solid", function()
    local h = open(colour.with(0x112233, 60))
    local hex = fake.find(function(_, d)
      return d.content == "#112233"
    end)
    type_(hex, "#445566")
    assert.are.equal(colour.with(0x445566, 60), h.value)
    assert.are.same({ 0x445566 }, h.saved.recentColours())
  end)

  it("makes a colour picked over one that does not show solid", function()
    local function picked(pick)
      fake.reset()
      local h = open(colour.with(0, 0))
      h.saved.addRecentColour(0x3a8dde)
      h.popup.redraw()
      pick(h)
      return h.value
    end
    assert.are.equal(
      0x445566,
      picked(function()
        type_(
          fake.find(function(_, d)
            return d.content == "#000000"
          end),
          "#445566"
        )
      end)
    )
    assert.are.equal(
      0x3a8dde,
      picked(function()
        fake.hook(
          fake.find(function(c, d)
            return fake.hasHook(c, "ONCLICK") and d.width == 16 and d.height == 16
          end),
          "ONCLICK"
        )
      end)
    )
    local square = picked(function()
      local hit = fake.find(function(c, d)
        return fake.hasHook(c, "ONRELEASE") and d.width == 200
      end)
      fake.hook(hit, "ONCLICK", 100, 10)
      fake.hook(hit, "ONRELEASE")
    end)
    assert.are.equal(100, colour.opacity(square))
  end)

  it("follows what it did as the popup opened once back at the same opacity", function()
    local h = open("default")
    type_(percent(), "40")
    assert.are.equal(colour.with(0x445566, 40), h.value)
    type_(percent(), "100")
    assert.are.equal("default", h.value)
  end)
end)
