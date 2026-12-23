local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local cooldowns = require("src/track/cooldowns")
local settings = require("src/settings/settings")
local stylepage = require("src/options/stylepage")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local label, pick = samples.label, samples.pick

-- An open Style page. Returns the page, its settings, a count of HUD refreshes and the number of components it built.
local function open()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  local refreshed = { count = 0 }
  local tooltip = view.tooltip(root)
  local before = fake.live(root)
  local page = stylepage.create(root, 884, 594, {
    saved = saved,
    view = view,
    tooltip = tooltip,
    auraInfo = function()
      return {}
    end,
    tracker = cooldowns.tracker(),
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  })
  page.open()
  return page, saved, refreshed, fake.live(root) - before
end

-- The number field showing content.
local function field(content)
  return fake.find(function(c, d)
    return d.content == content and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
end

describe("stylepage", function()
  before_each(fake.reset)

  it("saves a choice and redraws the preview and the HUD, and shows a choice saved elsewhere", function()
    local page, saved, refreshed = open()
    pick("Outline")
    assert.are.same({ "outline", 1 }, { saved.appearance().edge, refreshed.count })
    local copies = 0
    for _, c in ipairs(fake.created) do
      if c.content == "Player" and fake.shown(c) then
        copies = copies + 1
      end
    end
    assert.are.equal(5, copies)
    pick("Horizontal")
    assert.are.equal("horizontal", saved.appearance().texture)
    pick("Square")
    assert.are.equal("square", saved.appearance().hudBorder)
    saved.setAppearance("font", "cinzel")
    page.open()
    local fonts = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Museo Sans"
    end)
    assert.are.equal("Cinzel", fake.chosen(fonts))
  end)

  it("saves a typed text size once it is in range, and on Enter saves it clamped and shows what it saved", function()
    local _, saved = open()
    local size = field("13")
    -- The client holds the typed text in the field before it reports it.
    local function type_(reason, contents)
      size.content = contents
      fake.hook(size, "ONCONTENTCHANGED", ui.InputFieldActionResult[reason], contents)
    end
    type_("CONTENT_CHANGE", "1")
    assert.are.equal(0, saved.appearance().textStep)
    type_("CONTENT_CHANGE", "16")
    assert.are.equal(3, saved.appearance().textStep)
    type_("SUBMIT", "40")
    assert.are.same({ 6, "19" }, { saved.appearance().textStep, size.content })
    type_("SUBMIT", "big")
    assert.are.same({ 6, "19" }, { saved.appearance().textStep, size.content })
  end)

  it("steps the text size past sizes that would change no text, dimming a button with none left", function()
    local _, saved = open()
    pick("Verdana")
    fake.press("+")
    assert.are.equal(2, saved.appearance().textStep)
    local plus = fake.find(function(_, d)
      return d.label == "+"
    end)
    local pressed = 0
    while plus.alpha == 1 do
      fake.press("+")
      pressed = pressed + 1
      assert(pressed < 6, "the button never dims")
    end
    local step = saved.appearance().textStep
    fake.press("+")
    assert.are.equal(step, saved.appearance().textStep)
  end)

  it("sets each highlight's colour and border and puts every highlight back from Reset highlights", function()
    local page, saved = open()
    fake.press("Gold")
    fake.hook(samples.chip("Blue"), "ONCLICK")
    -- Of the lists that hold it, Ready's was built first.
    pick("Corners")
    page.closePopups()
    local function read()
      local a = saved.appearance()
      return { a.runColour, a.readyBorder, a.alertBorder, a.alertFlash }
    end
    -- The border and the flash of what is missing or running out both start on Default, the border's first.
    fake.press("Default", 2)
    fake.hook(samples.chip("None"), "ONCLICK")
    page.closePopups()
    fake.press("Default")
    fake.hook(samples.chip("Steel"), "ONCLICK")
    samples.stepUp("Width")
    assert.are.same({ "blue", "corners", tileborder.new(0x8a96a3, 2, false), "none" }, read())
    page.closePopups()
    fake.press("Reset highlights")
    assert.are.same({ "default", "solid", "default", "default" }, read())
  end)

  it("puts a highlight's colour beside its border, under their names", function()
    open()
    local list = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Running light"
    end)
    local swatch = fake.find(function(c, d)
      return d.width == 128 and fake.hasHook(c, "ONCLICK")
    end)
    assert.are.same({ label("Border").x, label("Colour").x }, { list.x, swatch.x })
    assert.are.same({ swatch.x + swatch.width + 6, swatch.y }, { list.x, list.y })
  end)

  it("sets how the HUD shows out of combat, dimming the opacity until Fade and the target choice under Show", function()
    local _, saved, refreshed = open()
    local function dimmed()
      local target = fake.find(function(c, d)
        return c.check and d.y > label("Show while you have a target").y
      end)
      return { field(tostring(saved.appearance().outOfCombatOpacity)).alpha < 1, (target.alpha or 1) < 1 }
    end
    assert.are.same({ true, true }, dimmed())
    pick("Fade")
    assert.are.same({ "fade", 1 }, { saved.appearance().outOfCombat, refreshed.count })
    assert.are.same({ false, false }, dimmed())
    fake.press("+", 2)
    assert.are.equal(35, saved.appearance().outOfCombatOpacity)
    fake.hook(field("35"), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "2")
    assert.are.equal(10, saved.appearance().outOfCombatOpacity)
    pick("Hide")
    fake.press("Show while you have a target")
    local a = saved.appearance()
    assert.are.same({ "hide", false }, { a.outOfCombat, a.showWithTarget })
    assert.are.same({ true, false }, dimmed())
  end)

  it("makes no writes on a redraw with nothing changed", function()
    local page = open()
    fake.writes = 0
    page.open()
    page.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("builds the page and its preview in at most 370 components, since the plugin layer's ids are shared", function()
    local _, _, _, built = open()
    assert.is_true(built <= 370, built)
  end)
end)
