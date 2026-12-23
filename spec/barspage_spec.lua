local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local fakeStore = require("spec/support/fake_store")
local barspage = require("src/options/barspage")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

-- The page open over store's settings, a new install's when nil, with a weapon of style in hand, necromancy's when
-- nil. Returns { page, saved, root, style, widths, edits, refreshed }, widths
-- holding what the HUD draws a bar at where it is not its own width.
local function openPage(store, style)
  local h = { root = fake.component(), saved = settings.load(store or fakeStore()), edits = 0, refreshed = 0 }
  h.style = style or "necromancy"
  h.widths = {}
  h.page = barspage.create(h.root, 896, 596, {
    saved = h.saved,
    tracker = {
      style = function()
        return h.style
      end,
    },
    view = view,
    widthOf = function(name)
      return h.widths[name] or h.saved.bars()[name].width
    end,
    refresh = function()
      h.refreshed = h.refreshed + 1
    end,
    edit = function()
      h.edits = h.edits + 1
    end,
  }, {})
  h.page.open()
  return h
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- The shown check boxes: the list's, top to bottom, then the pane's.
local function checks()
  local out = {}
  for _, c in ipairs(fake.created) do
    if c.check ~= nil and fake.shown(c) then
      out[#out + 1] = c
    end
  end
  return out
end

local pick = samples.pick

describe("barspage", function()
  before_each(fake.reset)

  it(
    "lists the Bow of the Last Guardian only once the bow has been worn, its name cut clear of its tick box",
    function()
      local store = fakeStore()
      openPage(store, "ranged")
      assert.is_false(shows("Bow of the Last..."))
      settings.load(store).seeBar("bow")
      fake.reset()
      openPage(store, "ranged")
      assert.are.same({ true, false, true }, {
        shows("Bow of the Last..."),
        shows("Bow of the Last Guardian"),
        shows("Familiar lifepoints"),
      })
    end
  )

  it("turns a bar off and on from its tick box in the list, noting Off and keeping its settings", function()
    local h = openPage()
    h.saved.setBar("necrosis", "height", 12)
    local function offs()
      local n = 0
      for _, c in ipairs(fake.created) do
        n = n + ((c.content == "Off" and fake.shown(c)) and 1 or 0)
      end
      return n
    end
    assert.are.equal(0, offs())
    fake.tick(checks()[4], false)
    assert.are.same({ false, 12 }, { h.saved.bars().necrosis.on, h.saved.bars().necrosis.height })
    assert.are.same({ 1, 1 }, { offs(), h.refreshed })
    fake.tick(checks()[4], true)
    assert.are.same({ true, 0 }, { h.saved.bars().necrosis.on, offs() })
  end)

  it("unfolds the style in hand first, then one other at a time, choosing its first bar", function()
    local h = openPage()
    local function listed()
      return { shows("Global cooldown"), shows("Necrosis"), shows("Bloodlust") }
    end
    assert.are.same({ true, true, false }, listed())
    assert.are.same({ true, true }, { shows("Necromancy, in hand"), shows("Ranged, 2 bars") })
    assert.is_false(shows("Magic, 0 bars"))
    fake.press("Melee, 1 bar")
    assert.are.same({ true, false, true }, listed())
    pick("Bar")
    assert.are.equal("bar", h.saved.bars().bloodlust.shape)
    fake.press("Melee, 1 bar")
    fake.press("Every style")
    assert.are.same({ false, false, false }, listed())
    h.style = "melee"
    h.page.open()
    assert.are.same({ true, true }, { shows("Melee, in hand"), shows("Necromancy, 2 bars") })
    assert.are.same({ false, false, true }, listed())
  end)

  it("previews the chosen bar with those that show in its style, the stack bars in the group's order", function()
    local h = openPage()
    h.saved.setStackOrder({ "necrosis", "souls" })
    -- They are as tall as a stack bar.
    h.saved.setBar("familiarLife", "on", false)
    h.saved.setBar("familiarPoints", "on", false)
    local function preview()
      local tops = {}
      for _, c in ipairs(fake.created) do
        local stage = fake.parentOf(c)
        if stage ~= nil and stage.height == 138 and c.height == 10 and fake.shown(c) and c.y > 0 then
          tops[#tops + 1] = c.y
        end
      end
      return tops
    end
    h.page.open()
    local tops = preview()
    assert.are.equal(2, #tops)
    assert.is_true(tops[1] > tops[2])
    fake.press("Melee, 1 bar")
    assert.are.equal(1, #preview())
  end)

  it("takes a stack bar out of the group and back, and offers to keep only a weapon's or an ammo's", function()
    local store = fakeStore()
    settings.load(store).seeBar("sparks")
    local h = openPage(store)
    fake.press("Residual souls")
    assert.is_false(shows("Keep after swapping weapon"))
    local grouped = fake.tickBeside("In the stack bars group")
    fake.tick(grouped, false)
    assert.are.same({ true, 1 }, { h.saved.stackAlone("souls"), h.refreshed })
    fake.tick(grouped, true)
    assert.is_false(h.saved.stackAlone("souls"))
    fake.press("Death Spark")
    fake.tick(fake.tickBeside("Keep after swapping weapon"), true)
    assert.is_true(h.saved.bars().sparks.keep)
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
    openPage(nil, "ranged")
    fake.press("Deathspore stacks")
    assert.are.same({ true, true }, { shows("Buff timer colour"), shows("Cooldown colour") })
    fake.press("Wen stacks")
    assert.are.same({ true, false }, { shows("Buff timer colour"), shows("Cooldown colour") })
    fake.press("Melee, 1 bar")
    assert.is_false(shows("Buff timer colour"))
  end)

  it("gives the chosen bar a border of its own, faded while the bar is too thin for one", function()
    local h = openPage()
    fake.press("Necrosis")
    pick("Rounded")
    assert.are.same({ "rounded", "square" }, { h.saved.bars().necrosis.border, h.saved.bars().souls.border })
    local border = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Match HUD" and d.entries[2].label == "Rounded"
    end)
    assert.are.equal(1, border.alpha or 1)
    h.saved.setBar("necrosis", "height", 6)
    h.page.restyle()
    assert.is_true(border.alpha < 1)
  end)

  it("shows the game's cast bar again from the Cast bar's settings, and nowhere else", function()
    local h = openPage()
    assert.is_false(shows("Hide game cast bar"))
    fake.press("Cast bar")
    fake.press("Hide game cast bar")
    assert.are.same({ false, 1 }, { h.saved.appearance().hideCastBar, h.refreshed })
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

  it(
    "matches a bar's anchored parent from Width from, showing the width that gives, and adrenaline never itself",
    function()
      local h = openPage()
      local function offers(label)
        return fake.find(function(_, d)
          for _, entry in ipairs(d.entries or {}) do
            if entry.label == label then
              return true
            end
          end
        end) ~= nil
      end
      assert.are.same({ true, false }, { offers("Match anchored parent"), offers("Match adrenaline") })
      h.widths.resource = 327
      pick("Match anchored parent")
      assert.are.equal("parent", h.saved.bars().resource.match)
      assert.is_true(shows("327"))
      fake.press("Necrosis")
      assert.is_true(offers("Match adrenaline"))
    end
  )

  it("saves nothing as the page shows each bar at the width it draws", function()
    local h = openPage()
    h.widths = { resource = 376, necrosis = 376, castbar = 376, familiarLife = 318 }
    for _, name in ipairs({ "Adrenaline", "Necrosis", "Cast bar", "Familiar lifepoints" }) do
      fake.press(name)
    end
    for name in pairs(h.widths) do
      assert.are.same({ "parent", 278 }, { h.saved.bars()[name].match, h.saved.bars()[name].width }, name)
    end
  end)

  it("stops matching the adrenaline bar's width once its own is stepped", function()
    local h = openPage()
    h.widths.souls = 300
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
    fake.press("Click to reset")
    assert.are.same({ 25, 278 }, { h.saved.markers().threshold, h.saved.bars().resource.width })
  end)

  it("resets a bar on a second click, and forgets the first on leaving the bar or the tab", function()
    local h = openPage()
    fake.press("+", 1)
    local width = h.saved.bars().resource.width
    for _, leave in ipairs({ { "Familiar lifepoints", "Adrenaline" }, { "Labels", "Settings" } }) do
      fake.press("Reset this bar")
      assert.are.same({ width, true }, { h.saved.bars().resource.width, shows("Click to reset") })
      fake.press(leave[1])
      fake.press(leave[2])
      assert.are.same({ true, false }, { shows("Reset this bar"), shows("Click to reset") })
    end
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
