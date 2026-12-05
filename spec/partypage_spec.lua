local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local partypage = require("src/partypage")
local settings = require("src/settings")

local label = samples.label
-- A Party page. Returns the page, the settings and a count of HUD refreshes.
local function open()
  local saved = settings.load(fakeStore())
  local refreshed = { count = 0 }
  local page = partypage.create(fake.component(fake.component()), 884, 552, {
    saved = saved,
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  })
  return page, saved, refreshed
end

describe("partypage", function()
  before_each(fake.reset)

  it("saves a tier's size from its stepper and its Show my frame box, and the sidebar's switch", function()
    local _, saved = open()
    -- Steppers run Duo's width, height and columns, then the next tier's.
    fake.press("+", 1)
    fake.press("-", 6)
    assert.are.equal(113, saved.partyTiers().duo.w)
    assert.are.equal(4, saved.partyTiers().party.columns)
    fake.press("Show my frame", 1)
    assert.is_true(saved.partyTiers().duo.showSelf)
    fake.press("Party frames")
    assert.is_false(saved.sidebar().on)
  end)

  it("saves how the grid fills and grows, and steps the limit of the fill in use", function()
    local _, saved = open()
    assert.is_truthy(label("Max per row"))
    fake.press("Columns")
    fake.press("Up")
    fake.press("Left")
    assert.are.same({ fill = "columns", growX = "left", growY = "up" }, saved.partyGrid())
    assert.is_nil(label("Max per row"))
    assert.is_truthy(label("Max per col"))
    -- The third stepper is Duo's limit.
    fake.press("+", 3)
    assert.are.same({ 2, 3 }, { saved.partyTiers().duo.columns, saved.partyTiers().duo.rows })
  end)

  it("redraws the HUD after each change and writes nothing on a frame where nothing changed", function()
    local page, _, refreshed = open()
    fake.press("Columns")
    assert.are.equal(1, refreshed.count)
    fake.writes = 0
    page.follow()
    assert.are.equal(0, fake.writes)
  end)
end)
