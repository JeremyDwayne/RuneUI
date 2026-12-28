local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/settings/bardefs")
local bartips = require("src/hud/bartips")
local bossmodel = require("src/track/bossmodel")
local frames = require("src/track/frames")
local samplefight = require("src/track/samplefight")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local view = require("src/elements/view")

local LOOK = style.look(savedappearance.defaults(), nil)
local GOLD, EMPTY = LOOK.bars.necrosis.gold, 0x22262b
local MARKERS = { threshold = 25, ultimate = 60 }

-- The tooltip of name from the frames.resources models of reads.
local function bar(name, reads)
  reads.spenders = reads.spenders or {}
  return bartips.content(name, frames.resources(reads, MARKERS)[name], LOOK)
end

local function labels(content)
  local out = {}
  for i, entry in ipairs(content.key) do
    out[i] = entry.label
  end
  return out
end

describe("bartips.content", function()
  it("gives the boss's exact lifepoints, and what a mark is on a bar with some", function()
    local boss = bossmodel.create().update(samplefight.BOSS, "short").main
    local content = bartips.content("boss", boss, LOOK)
    assert.are.same({ "Nex", "1,040,000 / 2,000,000", "52%" }, { content.title, content.left, content.right })
    assert.are.same({ "A phase starts" }, labels(content))
    boss.marks = nil
    assert.is_nil(bartips.content("boss", boss, LOOK).key)
  end)

  it("names the lifepoints and prayer with their exact numbers whatever the frame shows", function()
    local reads = { available = true, name = "J", lifepoints = 12242, lifepointsLabel = "12,242/15,695" }
    reads.prayerValue, reads.prayerLabel = 6400, "640/990"
    local content = bartips.content("player", frames.player(reads, "percent"), LOOK)
    assert.are.same({ "12,242 / 15,695", "77%" }, { content.left, content.right })
    assert.are.same({ "Lifepoints", "Prayer, 640 / 990" }, labels(content))
  end)

  it("says which adrenaline markers are passed and what each stands for", function()
    assert.are.equal("Below both markers", bar("resource", { adrenaline = 200 }).left)
    assert.are.equal("Past the threshold marker", bar("resource", { adrenaline = 300 }).left)
    local content = bar("resource", { adrenaline = 820 })
    assert.are.same({ "Past both markers", "82%" }, { content.left, content.right })
    assert.are.same({ "Threshold marker, 25%", "Ultimate marker, 60%" }, labels(content))
  end)

  it("counts necrosis in stacks and whole casts, with a key to its blocks", function()
    local content = bar("necrosis", { spenders = { COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8 } })
    assert.are.same({ "1 full cast", "8 of 12 stacks" }, { content.left, content.right })
    assert.are.same({
      { rgb = GOLD, label = "Makes a full cast" },
      { rgb = LOOK.bars.necrosis.rgb, label = "Builds the next cast" },
      { rgb = EMPTY, label = "Empty, 2 stacks a block" },
    }, content.key)
  end)

  it("says a full Death Spark buffs the next hit, and nothing of it before", function()
    local function sparks(count)
      local spenders = { COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS = count }
      return bar("sparks", { spenders = spenders, wearing = { sparks = true } })
    end
    assert.are.same({ "Next hit buffed", "5 of 5 stacks" }, { sparks(5).left, sparks(5).right })
    assert.are.same({ nil, "3 of 5 stacks" }, { sparks(3).left, sparks(3).right })
  end)

  it("says which of Essence Corruption's marks are passed and what each gives", function()
    local function corruption(count)
      local spenders = { COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS = count }
      return bar("corruption", { spenders = spenders, wearing = { corruption = true } })
    end
    assert.is_nil(corruption(5).left)
    assert.are.equal("Past the first mark", corruption(18).left)
    assert.are.equal("Past both marks", corruption(40).left)
    assert.are.same(
      { "Under 25 stacks", "25 stacks or more", "10, more magic damage", "25, more adrenaline" },
      labels(corruption(18))
    )
  end)

  it("names the combat mode and auto retaliate, which the symbols do not", function()
    local function tip(mode, retaliates, multiple)
      local model = { mode = mode, retaliates = retaliates, multiple = multiple }
      local content = bartips.content("combatMode", model, LOOK)
      return { content.title, content.left, content.right }
    end
    assert.are.same({ "Combat mode", "Manual", "Retaliate off" }, tip(nil, false))
    assert.are.same({ "Combat mode", "Auto Revolution, single target", "Retaliate on" }, tip("auto", true, false))
    assert.are.same({ "Combat mode", "Auto Revolution, multiple targets", "Retaliate on" }, tip("auto", true, true))
    assert.are.same({ "Combat mode", "Classic" }, tip("classic", nil))
  end)

  it("shows an ammo bar's timer in place of its stacks", function()
    local row = { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" }
    local content = bartips.content("wenStacks", row, LOOK)
    assert.are.same({ "Icy 7s", true }, { content.right, content.timed })
  end)

  it("adds the colour a bar changes to, once set to", function()
    local bars = {}
    for _, def in ipairs(bardefs.BARS) do
      bars[def.name] = bardefs.defaults(def.name)
    end
    bars.souls.changeWhen, bars.souls.changeAt = "below", 2
    local look = style.look(savedappearance.defaults(), nil, bars)
    local content = bartips.content("souls", { count = 1, max = 3, gold = 0 }, look)
    assert.are.equal("Below 2 stacks", labels(content)[3])
  end)

  it("gives every element a title and what it is for, and none while it shows nothing", function()
    local models = {
      player = { lifepoints = 100 },
      target = { name = "War", lifepoints = 6800, percent = "58%" },
      combatMode = { mode = "auto", retaliates = true },
      ammoIcon = { name = "Ruby bolts (e)" },
      ammoText = { name = "Deathspore arrows", bar = "ammoStacks", count = 7, max = 12 },
      resource = { fill = 0.5, text = "50%", markers = {} },
      familiarLife = { fill = 0.5, text = "50%" },
      familiarPoints = { fill = 0.75, text = "75%" },
      castbar = { name = "Asphyxiate", ticksLeft = 4, duration = 4.8, hits = { 0, 1.2 } },
    }
    for _, name in ipairs(bartips.NAMES) do
      local model = models[name] or { count = 1, max = 5, gold = 0 }
      local content = bartips.content(name, model, LOOK)
      assert.is_truthy(content.title and content.info, name)
      if name ~= "globalbar" then
        assert.is_nil(bartips.content(name, nil, LOOK), name)
      end
    end
    assert.is_nil(bartips.content("player", { hidden = true }, LOOK))
  end)
end)

describe("bartips.create", function()
  before_each(fake.reset)

  -- The tooltips over a fresh HUD, with the model every element but the ammo shows held in models.
  local function hud()
    local root = fake.component()
    local h = { models = {}, elements = view.resourceBars(root) }
    h.elements.player, h.elements.target = view.playerFrame(root), view.targetFrame(root)
    h.elements.boss = view.bossFrame(root, view.tooltip(root), function() end)
    h.elements.combatMode = view.combatMode(root)
    h.elements.ammoIcon, h.elements.ammoText = view.ammoIcon(root), view.ammoText(root)
    h.tooltip = view.tooltip(root, true)
    h.tips = bartips.create({
      elements = h.elements,
      tooltip = h.tooltip,
      model = function(name)
        return h.models[name]
      end,
      look = function()
        return LOOK
      end,
    })
    function h.cover(name)
      return fake.find(function(c, d)
        return d.parent == h.elements[name].layer and fake.hasHook(c, "ONMOUSEOVER")
      end)
    end
    return h
  end

  it("covers a bar without blocking clicks, and shows its tooltip only while Shift is held", function()
    local h = hud()
    h.models.resource = { fill = 0.82, text = "82%", markers = {} }
    h.elements.resource.show(h.models.resource)
    h.tips.update()
    local cover = h.cover("resource")
    assert.are.same({ 278, 14 }, { cover.width, cover.height })
    assert.is_not_false(cover.clickthrough)
    fake.hook(cover, "ONMOUSEOVER")
    assert.is_nil(samples.label("Adrenaline"))
    h.tooltip.shift(true)
    assert.is_not_nil(samples.label("Adrenaline"))
    h.models.resource = { fill = 0.5, text = "50%", markers = {} }
    h.tips.update()
    assert.is_not_nil(samples.label("50%"))
  end)

  it("covers only the boss's own bar, leaving the icons under it to their own tooltips", function()
    local h = hud()
    h.elements.boss.update(bossmodel.create().update(samplefight.BOSS, "short"))
    h.tips.update()
    assert.is_true(h.elements.boss.bounds.h > 40)
    local cover = h.cover("boss")
    assert.are.same({ 0, 0, 300, 40 }, { cover.x, cover.y, cover.width, cover.height })
  end)

  it("hides the tooltip once its element hides", function()
    local h = hud()
    h.models.resource = { fill = 0.82, text = "82%", markers = {} }
    h.elements.resource.show(h.models.resource)
    h.tips.update()
    h.tooltip.shift(true)
    fake.hook(h.cover("resource"), "ONMOUSEOVER")
    h.elements.resource.conceal(true)
    h.tips.update()
    assert.is_nil(samples.label("Adrenaline"))
  end)

  it("writes nothing on a tick where nothing changed, hovered or not", function()
    local h = hud()
    h.models.resource = { fill = 0.82, text = "82%", markers = { { at = 0.25 }, { at = 0.6 } } }
    h.elements.resource.show(h.models.resource)
    h.tips.update()
    fake.writes = 0
    h.tips.update()
    assert.are.equal(0, fake.writes)
    h.tooltip.shift(true)
    fake.hook(h.cover("resource"), "ONMOUSEOVER")
    fake.writes = 0
    h.tips.update()
    assert.are.equal(0, fake.writes)
  end)
end)
