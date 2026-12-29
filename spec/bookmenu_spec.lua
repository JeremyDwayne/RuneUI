local fake = require("spec/support/fake_ui")
local books = require("src/data/abilitybooks")
local bookmenu = require("src/hud/bookmenu")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

local COMBAT, TELEPORTS = books[1].pages[2], books[1].pages[3]

-- The panel on an 800 by 600 screen, with a table of what it asks and tells: menu is what the game's open menu reads
-- as, filtered whether each page is, listed the page whose list was opened and reads how often the menu was read.
local function create()
  local root = fake.component()
  root.width, root.height = 800, 600
  local seen = { menu = {}, filtered = {}, reads = 0 }
  local panel = bookmenu.create(root, {
    menu = function()
      seen.reads = seen.reads + 1
      return table.unpack(seen.menu)
    end,
    isOn = function(page)
      return seen.filtered[page.id] == true
    end,
    set = function(page, on)
      seen.filtered[page.id] = on
    end,
    list = function(page)
      seen.listed = page.id
    end,
  })
  return panel, seen, root
end

-- The top left of the layer the panel's label is on.
local function corner()
  local layer = fake.parentOf(samples.label("RuneUI filter"))
  return { layer.x, layer.y }
end

describe("bookmenu", function()
  before_each(fake.reset)

  it("sits under the menu a click opens, follows it, and goes with it", function()
    local panel, seen, root = create()
    seen.menu = { COMBAT, 100, 50, 200, 120 }
    panel.frame()
    assert.are.same({ 0, 0 }, { seen.reads, fake.live(root) })
    panel.clicked()
    panel.frame()
    assert.are.same({ 100, 170 }, corner())
    assert.is_true(rig.shows("RuneUI filter", "Choose combat spells"))
    for _ = 1, 60 do
      panel.frame()
    end
    fake.writes = 0
    panel.frame()
    assert.are.equal(0, fake.writes)
    seen.menu[2], seen.menu[3] = 140, 450
    panel.frame()
    -- There is no room under it now.
    assert.is_true(corner()[2] < 450)
    seen.menu = {}
    panel.frame()
    assert.are.equal(0, fake.live(root))
    seen.reads = 0
    panel.frame()
    assert.are.equal(0, seen.reads)
  end)

  it("stays away from any other window's menu", function()
    local panel, seen, root = create()
    seen.menu = { nil, 100, 50, 200, 120 }
    panel.clicked()
    panel.frame()
    assert.are.equal(0, fake.live(root))
  end)

  it("turns the page's filter on and off by its tick or its label, and opens its list", function()
    local panel, seen = create()
    seen.menu = { COMBAT, 100, 50, 200, 120 }
    panel.clicked()
    panel.frame()
    fake.press("RuneUI filter")
    panel.frame()
    assert.are.same({ true, true }, { seen.filtered.combat, fake.tickBeside("RuneUI filter").value })
    fake.tick(fake.tickBeside("RuneUI filter"))
    assert.is_false(seen.filtered.combat)
    seen.menu[1] = TELEPORTS
    panel.frame()
    fake.press("Choose teleports")
    assert.are.equal("teleports", seen.listed)
  end)
end)
