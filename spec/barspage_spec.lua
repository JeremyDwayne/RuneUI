local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local fakeStore = require("spec/support/fake_store")
local barspage = require("src/barspage")
local cooldowns = require("src/cooldowns")
local settings = require("src/settings")
local view = require("src/view")

-- The page open over store's settings, a new install's when nil. Returns { page, saved, root, edits, refreshed }.
local function openPage(store)
  local h = { root = fake.component(), saved = settings.load(store or fakeStore()), edits = 0, refreshed = 0 }
  h.page = barspage.create(h.root, 896, 596, {
    saved = h.saved,
    tracker = cooldowns.tracker(),
    view = view,
    refresh = function()
      h.refreshed = h.refreshed + 1
    end,
    edit = function()
      h.edits = h.edits + 1
    end,
  })
  h.page.open()
  return h
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- The shown check boxes, top to bottom: the list's eight, then the pane's.
local function checks()
  local out = {}
  for _, c in ipairs(fake.created) do
    if c.check ~= nil and fake.shown(c) then
      out[#out + 1] = c
    end
  end
  return out
end

-- Picks name from the shown dropdown that lists it.
local function pick(name)
  for _, c in ipairs(fake.created) do
    for _, entry in ipairs(c.entries or {}) do
      if entry.label == name and fake.shown(c) then
        fake.hook(c, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
        return
      end
    end
  end
  error("no dropdown lists " .. name)
end

describe("barspage", function()
  before_each(fake.reset)

  it(
    "lists the Bow of the Last Guardian only once the bow has been worn, its name cut clear of its tick box",
    function()
      local store = fakeStore()
      openPage(store)
      assert.is_false(shows("Bow of the Last..."))
      settings.load(store).seeBar("bow")
      fake.reset()
      openPage(store)
      assert.are.same({ true, false, true }, {
        shows("Bow of the Last..."),
        shows("Bow of the Last Guardian"),
        shows("Familiar lifepoints"),
      })
    end
  )

  it("turns a bar off and on from its tick box in the list, noting Off and keeping its settings", function()
    local h = openPage()
    h.saved.setBar("bloodlust", "height", 12)
    -- The two ammo bars start off.
    local function offs()
      local n = 0
      for _, c in ipairs(fake.created) do
        n = n + ((c.content == "Off" and fake.shown(c)) and 1 or 0)
      end
      return n
    end
    assert.are.equal(2, offs())
    fake.tick(checks()[5], false)
    assert.are.same({ false, 12 }, { h.saved.bars().bloodlust.on, h.saved.bars().bloodlust.height })
    assert.are.same({ 3, 1 }, { offs(), h.refreshed })
    fake.tick(checks()[5], true)
    assert.are.same({ true, 2 }, { h.saved.bars().bloodlust.on, offs() })
  end)

  it("shows each kind of bar its own settings", function()
    openPage()
    assert.are.same({ true, false }, { shows("Threshold marker"), shows("Shape") })
    fake.press("Necrosis")
    assert.are.same(
      { true, true, true, false },
      { shows("Shape"), shows("Hide at 0 stacks"), shows("Stacks"), shows("Threshold marker") }
    )
    fake.press("Cast bar")
    assert.are.same({ true, false }, { shows("Font"), shows("Change colour") })
  end)

  it("gives an ammo bar its buff timer's colour, and a cooldown's only where the ammo has one", function()
    openPage()
    fake.press("Deathspore stacks")
    assert.are.same({ true, true }, { shows("Buff timer colour"), shows("Cooldown colour") })
    fake.press("Wen stacks")
    assert.are.same({ true, false }, { shows("Buff timer colour"), shows("Cooldown colour") })
    fake.press("Necrosis")
    assert.is_false(shows("Buff timer colour"))
  end)

  it("sets the chosen bar alone", function()
    local h = openPage()
    fake.press("Necrosis")
    pick("Bar")
    pick("At or above")
    pick("In combat")
    local necrosis, souls = h.saved.bars().necrosis, h.saved.bars().souls
    assert.are.same({ "bar", "above", "combat" }, { necrosis.shape, necrosis.changeWhen, necrosis.rule.show })
    assert.are.same({ "blocks", "off", "always" }, { souls.shape, souls.changeWhen, souls.rule.show })
  end)

  it("stops matching the adrenaline bar's width once its own is stepped", function()
    local h = openPage()
    h.saved.setBar("resource", "width", 300)
    fake.press("Residual souls")
    fake.press("+")
    local souls = h.saved.bars().souls
    assert.are.same({ false, 301 }, { souls.match, souls.width })
  end)

  it("moves the markers, and puts them back with the bar", function()
    local h = openPage()
    fake.press("+", 3)
    assert.are.equal(26, h.saved.markers().threshold)
    fake.press("+", 1)
    fake.press("Reset this bar")
    assert.are.same({ 25, 278 }, { h.saved.markers().threshold, h.saved.bars().resource.width })
  end)

  it("sets the chosen bar's labels on its Labels tab, which a bar with none does not offer", function()
    local h = openPage()
    fake.press("Cast bar")
    fake.press("Labels")
    assert.are.same({ true, true, false }, { shows("Ability"), shows("Time left"), shows("Font") })
    samples.stepLabel("Time left", "+", 3)
    local cast = h.saved.bars().castbar.labels
    assert.are.same({ "hud", 14 }, { cast.name.size, cast.time.size })
    fake.press("Necrosis")
    fake.press("+", 1)
    assert.are.equal(1, h.saved.bars().necrosis.labels.value.x)
    fake.press("Reset labels")
    assert.are.equal(0, h.saved.bars().necrosis.labels.value.x)
    fake.press("Global cooldown")
    assert.are.same({ false, true }, { shows("Labels"), shows("Height") })
  end)

  it("unticks HUD on a label at the points its own bar draws it at", function()
    local h = openPage()
    fake.press("Adrenaline")
    fake.press("Labels")
    fake.press("Familiar lifepoints")
    local hud = fake.find(function(_, d)
      return d.check and d.x == 120
    end)
    fake.tick(hud)
    assert.are.equal(10, h.saved.bars().familiarLife.labels.value.size)
  end)

  it("enters edit mode from its button", function()
    local h = openPage()
    fake.press("Move in edit mode")
    assert.are.equal(1, h.edits)
  end)

  it("opens the colour popup, which closes on choosing another bar", function()
    local h = openPage()
    local swatch = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 150 and d.height == 28 and d.parent ~= h.root
    end)
    fake.hook(swatch, "ONCLICK", 5, 5)
    assert.is_true(h.page.popupOpen())
    fake.press("Necrosis")
    assert.is_false(h.page.popupOpen())
  end)

  it("writes nothing on a steady frame, and builds at most 900 components with every kind visited", function()
    local h = openPage()
    for _, name in ipairs({ "Global cooldown", "Necrosis", "Familiar special", "Cast bar" }) do
      fake.press(name)
    end
    fake.press("Labels")
    for _, name in ipairs({ "Necrosis", "Familiar special" }) do
      fake.press(name)
    end
    fake.writes = 0
    h.page.follow()
    assert.are.equal(0, fake.writes)
    assert.is_true(fake.live(h.root) <= 900, fake.live(h.root))
  end)
end)
