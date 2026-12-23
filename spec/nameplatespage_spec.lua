local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local controls = require("src/ui/controls")
local cooldowns = require("src/track/cooldowns")
local nameplatespage = require("src/options/nameplatespage")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

local label, pick = samples.label, samples.pick

-- An open Nameplates page. client.docked is whether the game's target panel is docked. Returns the page, its settings
-- and client.
local function open(saved)
  local client = { docked = true }
  saved = saved or settings.load(fakeStore())
  local page = nameplatespage.create(fake.component(), 884, 594, {
    saved = saved,
    view = view,
    tracker = cooldowns.tracker(),
    auraInfo = function()
      return {}
    end,
    targetDocked = function()
      return client.docked
    end,
    refresh = function() end,
  }, {})
  page.open()
  return page, saved, client
end

-- How many shown labels read content.
local function count(content)
  local n = 0
  fake.find(function(_, d)
    n = n + (d.content == content and 1 or 0)
  end)
  return n
end

-- What the preview shows over the target: "nameplate", "panel", "name" or nothing, and how many of the game's health
-- bars it draws.
local function over()
  local bars = 0
  for _, c in ipairs(fake.created) do
    bars = bars + (c.rects and c.width == 56 and fake.shown(c) and 1 or 0)
  end
  local shown = label("62%") and "nameplate"
    or count("Game's target panel") == 2 and "panel"
    or count("Training dummy") == 2 and "name"
    or "nothing"
  return { shown, bars }
end

-- The dropdown listing name.
local function list(name)
  for _, c in ipairs(fake.created) do
    for _, entry in ipairs(c.entries or {}) do
      if entry.label == name then
        return c
      end
    end
  end
end

describe("nameplates page", function()
  before_each(fake.reset)

  it("sets which names show and how they look, previewing each change", function()
    local _, saved = open()
    assert.are.same({ 1, 1 }, { count("Mirelle"), count("Graardor") })
    pick("Museo Sans")
    pick("Outline")
    samples.stepUp("Text size")
    assert.are.equal(id.Font.MUSEO_SANS_13PT_BOLD, label("Graardor").font)
    fake.tick(fake.tickBeside("Short boss names"))
    assert.are.equal(1, count("General Graardor"))
    fake.tick(fake.tickBeside("Other players"))
    fake.tick(fake.tickBeside("Enemies"))
    assert.are.same({ 0, 0, 1 }, { count("Mirelle"), count("General Graardor"), count("Training dummy") })
    local a = saved.appearance()
    assert.are.same({ "museo", 13, "outline" }, { a.plateFont, a.plateTextSize, a.plateEdge })
    assert.are.same({ false, false, false }, { a.nameplates, a.enemyNames, a.shortBossNames })
  end)

  it("colours each kind of name beside the box that shows it", function()
    local _, saved = open()
    for i, name in ipairs({ "Other players", "Enemies", "Bosses" }) do
      local swatch = samples.onRow(name, function(c)
        return c.width == 150 and fake.hasHook(c, "ONCLICK")
      end)
      fake.hook(swatch[1], "ONCLICK", 5, 5)
      fake.hook(samples.chip(({ "Green", "Gold", "Steel" })[i]), "ONCLICK")
    end
    local a = saved.appearance()
    assert.are.same({ "green", "gold", "steel" }, { a.plateNameColour, a.plateEnemyColour, a.plateBossColour })
  end)

  it("picks what shows over the target, previewing each", function()
    local _, saved = open()
    local function fields()
      local a = saved.appearance()
      return { a.hideTargetPanel, a.targetPlate }
    end
    assert.are.same({ "nameplate", 2 }, over())
    pick("Name only")
    assert.are.same({ { true, false }, { "name", 2 } }, { fields(), over() })
    pick("Game's panel")
    assert.are.same({ { false, false }, { "panel", 2 } }, { fields(), over() })
    pick("RuneUI's nameplate")
    assert.are.same({ { true, true }, { "nameplate", 2 } }, { fields(), over() })
  end)

  it("sets the nameplate's lifepoints text and where its debuffs go", function()
    local _, saved = open()
    pick("12.2K / 15.6K")
    assert.is_truthy(label("5,580 / 9,000"))
    pick("Bottom right")
    samples.stepUp("Debuffs per row")
    samples.stepUp("Debuff size")
    local a = saved.appearance()
    assert.are.same({ "max", "bottom", "right", 7, 31, 30 }, {
      a.targetPlateHealth,
      a.targetPlateSide,
      a.targetPlateAlign,
      a.targetPlatePer,
      a.targetPlateIcon,
      a.targetDebuffsIcon,
    })
    pick("Top")
    assert.are.same({ "top", "center" }, { saved.appearance().targetPlateSide, saved.appearance().targetPlateAlign })
    pick("Left")
    assert.are.equal("left", saved.appearance().targetPlateSide)
  end)

  it("says how to dock the panel or move it off the target, and previews the nameplate either way", function()
    local page, _, client = open()
    local function shown()
      return {
        count("Docked"),
        count("pick Dock Combat Target."),
        count("To move it off your target, pick Game's panel above and"),
        list("Top left").alpha,
        over(),
      }
    end
    assert.are.same({ 1, 0, 1, 1, { "nameplate", 2 } }, shown())
    client.docked = false
    page.tick()
    assert.are.same({ 0, 1, 0, 1, { "nameplate", 3 } }, shown())
    -- The names over the enemy's and the target's heads, and the nameplate's.
    assert.are.equal(3, count("Training dummy"))
    pick("Name only")
    assert.are.same({ 0, 0, 0, controls.FADED, { "name", 3 } }, shown())
    pick("RuneUI's nameplate")
    client.docked = true
    page.tick()
    assert.are.same({ 1, 0, 1, 1, { "nameplate", 2 } }, shown())
    fake.writes = 0
    page.tick()
    assert.are.equal(0, fake.writes)
  end)

  it("says the game's panel shows while the target frame is off, whatever is picked", function()
    local page, saved = open()
    local function shown()
      return { count("Turn the frame on in Player and target."), list("Name only").alpha, over()[1] }
    end
    assert.are.same({ 0, 1, "nameplate" }, shown())
    saved.setAppearance("targetFrame", false)
    page.restyle()
    assert.are.same({ 1, controls.FADED, "panel" }, shown())
  end)

  it("stands the game's models in the preview", function()
    open()
    local models = {}
    for _, c in ipairs(fake.created) do
      models[#models + 1] = c.model
    end
    local dummy = id.NPC.CBTV2CA_TRAINING_DUMMY_PUNCHBAG
    assert.are.same({ -1, id.NPC.GODWARS_BANDOS_AVATAR, dummy, dummy }, models)
  end)

  it("counts the hidden enemies and shows them all again", function()
    local saved = settings.load(fakeStore())
    saved.setNpcHidden("Araxxor", true)
    saved.setNpcHidden("Vorkath", true)
    open(saved)
    fake.press("Show 2 hidden")
    assert.are.equal(0, saved.hiddenNpcCount())
    assert.is_truthy(label("None hidden"))
  end)
end)
