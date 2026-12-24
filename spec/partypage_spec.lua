local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local colourpicker = require("src/options/colourpicker")
local cooldowns = require("src/track/cooldowns")
local partypage = require("src/options/partypage")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

local label = samples.label
-- A Party page, which opens on the Party size. Returns the page, the settings and a count of HUD refreshes.
local function open()
  local saved = settings.load(fakeStore())
  local refreshed = { count = 0 }
  local page = partypage.create(fake.component(fake.component()), 884, 552, {
    saved = saved,
    tracker = cooldowns.tracker(),
    view = view,
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  }, {})
  page.open()
  return page, saved, refreshed
end

local pick = samples.pick

describe("partypage", function()
  before_each(fake.reset)

  it("saves the chosen group size's cells, and the party frames' switch", function()
    local _, saved = open()
    -- Steppers run width, height and the most per line.
    fake.press("+", 1)
    fake.press("-", 2)
    assert.are.same({ 121, 5 }, { saved.partyTiers().party.w, saved.partyTiers().party.rows })
    fake.press("Duo")
    fake.press("+", 1)
    assert.are.same({ 121, 121 }, { saved.partyTiers().duo.w, saved.partyTiers().party.w })
    fake.press("Show my frame")
    assert.is_true(saved.partyTiers().duo.showSelf)
    fake.press("Party frames")
    assert.is_false(saved.sidebar().on)
  end)

  it("saves the way the chosen size grows, and steps the limit of its rows or columns", function()
    local _, saved = open()
    assert.is_truthy(label("Max per column"))
    pick("Right then down")
    assert.is_truthy(label("Max per row"))
    pick("Up then left")
    assert.is_nil(label("Max per row"))
    assert.is_truthy(label("Max per column"))
    fake.press("+", 3)
    local tiers = saved.partyTiers()
    assert.are.same({ "upleft", 5, 6 }, { tiers.party.grow, tiers.party.columns, tiers.party.rows })
    assert.are.equal("downright", tiers.raid.grow)
    pick("Right then down")
    fake.press("Raid")
    assert.is_truthy(label("Max per column"))
  end)

  it("saves the chosen size's labels from its Labels tab, and puts them back", function()
    local _, saved = open()
    fake.press("Duo")
    fake.press("Labels")
    samples.stepLabel("Name", "+", 3)
    samples.stepLabel("Health", "-", 1)
    local own = saved.partyTiers().duo.labels
    assert.are.same({ 14, -1 }, { own.name.size, own.number.x })
    assert.are.same("hud", saved.partyTiers().party.labels.name.size)
    fake.press("Reset labels")
    assert.are.same({ "hud", 0 }, { saved.partyTiers().duo.labels.name.size, saved.partyTiers().duo.labels.number.x })
    fake.press("Settings")
    assert.is_truthy(label("Show my frame"))
  end)

  it("notes on the raid size's Settings tab alone that its cells show no health", function()
    open()
    local note = "Raid cells show no health. Its label and Lifepoints apply to the cells over the game's group window."
    assert.is_nil(label(note))
    fake.press("Raid")
    assert.is_truthy(label(note))
    fake.press("Labels")
    assert.is_nil(label(note))
  end)

  it("draws the lists of its dropdowns over what sits under them", function()
    open()
    fake.press("Raid")
    assert.is_false(samples.overList("Copy look and labels to every size"))
    assert.is_false(
      samples.overList(
        "Raid cells show no health. Its label and Lifepoints apply to the cells over the " .. "game's group window."
      )
    )
  end)

  it("saves where the chosen size's tags sit from the Tags tab's map, naming the place and its ways to grow", function()
    local _, saved = open()
    fake.press("Tags")
    assert.are.same({ true, true }, { label("Left of the cell, in the middle") ~= nil, label("Up and down") ~= nil })
    -- The map's squares are 22 pixels apart from the cell's own top left square.
    local first = fake.find(function(c, d)
      return d.width == 16 and d.height == 16 and fake.hasHook(c, "ONCLICK")
    end)
    local square = fake.find(function(c, d)
      return d.width == 16 and d.x == first.x + 3 * 22 and d.y == first.y and fake.hasHook(c, "ONCLICK")
    end)
    fake.hook(square, "ONCLICK")
    assert.is_truthy(label("Right of the cell, at the top"))
    local dot = fake.find(function(_, d)
      return d.width == 6 and d.height == 6 and d.x > square.x
    end)
    assert.is_true(samples.chosen(dot))
    fake.press("Down")
    fake.press("+", 1)
    fake.press("-", 2)
    fake.press("+", 3)
    local tier = saved.partyTiers().party
    assert.are.same({ "right1", "column", 4, 2, 11 }, {
      tier.tagPlace,
      tier.tagGrow,
      tier.tagLine,
      tier.tagMost,
      tier.tagSize,
    })
    assert.are.equal("in7", saved.partyTiers().raid.tagPlace)
  end)

  it("saves a font, edge, text colour and lifepoints format for the chosen size alone", function()
    local _, saved = open()
    for _, name in ipairs({ "Cinzel", "Outline", "Game yellow", "Percent" }) do
      pick(name)
    end
    local tier = saved.partyTiers().party
    assert.are.same(
      { "cinzel", "outline", "yellow", "percent" },
      { tier.font, tier.edge, tier.textColour, tier.lifepoints }
    )
    assert.are.equal("hud", saved.partyTiers().raid.font)
  end)

  it("saves a border for the chosen size, and copies it to the rest", function()
    local _, saved = open()
    pick("Square")
    assert.are.same({ "square", "hud" }, { saved.partyTiers().party.border, saved.partyTiers().raid.border })
    fake.press("Copy look and labels to every size")
    fake.press("Click to copy")
    assert.are.equal("square", saved.partyTiers().raid.border)
  end)

  it("saves a colour from the popup to the chosen size, and copies it to the rest", function()
    local page, saved = open()
    local swatch = fake.find(function(c, d)
      return d.width == 150 and d.height == 28 and fake.hasHook(c, "ONCLICK")
    end)
    fake.hook(swatch, "ONCLICK", 5, 5)
    assert.is_true(page.popupOpen())
    fake.hook(samples.chip("Gold"), "ONCLICK")
    page.closePopups()
    assert.are.same({ "gold", "default" }, { saved.partyTiers().party.colour, saved.partyTiers().raid.colour })
    fake.press("Copy look and labels to every size")
    assert.are.equal("default", saved.partyTiers().raid.colour)
    -- Leaving the size forgets the first click.
    fake.press("Raid")
    fake.press("Party")
    fake.press("Copy look and labels to every size")
    fake.press("Click to copy")
    assert.are.equal("gold", saved.partyTiers().raid.colour)
  end)

  it("saves a colour that changes with health to the chosen size, and copies it to the rest", function()
    local page, saved = open()
    local swatch = fake.find(function(c, d)
      return d.width == 150 and d.height == 28 and fake.hasHook(c, "ONCLICK")
    end)
    fake.hook(swatch, "ONCLICK", 5, 5)
    fake.press("Colour by health")
    assert.is_truthy(label("By health"))
    -- Left of its control, the popup leaves the preview's cells in view.
    local popup = fake.find(function(_, d)
      return d.width == colourpicker.W
    end)
    assert.is_true(popup.x >= 0 and popup.x + popup.width <= fake.parentOf(swatch).x + swatch.x)
    page.closePopups()
    fake.press("Copy look and labels to every size")
    fake.press("Click to copy")
    -- The default red blends to gold, which stands apart from it.
    local value = samples.byHealth({ { 100, "default" }, { 20, "gold" } })
    assert.are.same(value, saved.partyTiers().party.healthColour)
    assert.are.same(value, saved.partyTiers().raid.healthColour)
  end)

  it("previews the chosen size's own group with its settings", function()
    local _, saved = open()
    assert.is_truthy(label("2,890"))
    -- Its height takes three of the four cells.
    assert.are.same({ true, false }, { label("Brunt") ~= nil, label("Corvale") ~= nil })
    saved.setPartyTier("party", "lifepoints", "percent")
    fake.press("Party")
    assert.is_truthy(label("24%"))
    fake.press("Raid")
    assert.is_nil(label("24%"))
    assert.is_truthy(label("Corwin"))
  end)

  it("redraws the HUD after each change and writes nothing on a frame where nothing changed", function()
    local page, _, refreshed = open()
    pick("Right then down")
    assert.are.equal(1, refreshed.count)
    fake.writes = 0
    page.follow()
    assert.are.equal(0, fake.writes)
  end)
end)
