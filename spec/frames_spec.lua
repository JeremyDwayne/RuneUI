local frames = require("src/track/frames")

local MARKERS = { threshold = 50, ultimate = 100 }

describe("frames.formatAmount", function()
  it("uses commas below ten thousand and K or M above", function()
    assert.are.equal("6,800", frames.formatAmount(6800))
    assert.are.equal("13.1K", frames.formatAmount(13158))
    assert.are.equal("100K", frames.formatAmount(100000))
    assert.are.equal("1.2M", frames.formatAmount(1234567))
  end)
end)

describe("frames.player", function()
  local reads = {
    available = true,
    name = "JeremyDwayne",
    lifepoints = 13158,
    lifepointsLabel = "13,158/16,845",
    prayerValue = 9600,
    prayerLabel = "960/990",
  }

  it("shows lifepoints, percent and fill when the max label is readable", function()
    local model = frames.player(reads)
    assert.are.equal("JeremyDwayne", model.name)
    assert.are.equal("13.1K | 78%", model.valueText)
    assert.is_near(13158 / 16845, model.fill, 1e-9)
  end)

  it("writes lifepoints in each frames.LIFEPOINTS format", function()
    local texts = {}
    for _, format in ipairs({ "short", "full", "amount", "percent" }) do
      texts[#texts + 1] = frames.player(reads, format).valueText
    end
    assert.are.same({ "13.1K | 78%", "13,158 / 16,845", "13.1K", "78%" }, texts)
  end)

  it("writes the percent first where asked, for the player and the target", function()
    assert.are.equal("78% | 13.1K", frames.player(reads, "short", nil, true).valueText)
    assert.are.equal("13,158 / 16,845", frames.player(reads, "full", nil, true).valueText)
    local target = { target = 1, lifepointsLabel = "12,242", healthPercent = 58 }
    assert.are.equal("58% | 12.2K", frames.target(target, "short", nil, true).valueText)
    assert.are.equal("58% | 12,242", frames.target(target, "full", nil, true).valueText)
    assert.are.equal("12.2K", frames.target(target, "amount", nil, true).valueText)
  end)

  it("shows only current lifepoints when the max label is missing", function()
    local model = frames.player({ available = true, name = "J", lifepoints = 6800 })
    assert.are.equal("6,800", model.valueText)
    assert.is_nil(model.fill)
  end)

  it("gives prayer as a percent, or as points until the most reads", function()
    assert.are.equal("96%", frames.player(reads, nil, "percent").prayerText)
    local bare = { available = true, name = "J", lifepoints = 6800, prayerValue = 9600 }
    assert.are.equal("960", frames.player(bare, nil, "percent").prayerText)
  end)

  it("gives prayer points from the tenths the client holds and fills against the label max", function()
    local model = frames.player(reads)
    assert.are.equal("960", model.prayerText)
    assert.is_near(960 / 990, model.prayerFill, 1e-9)
  end)

  it("hides when no character is logged in", function()
    assert.is_true(frames.player({ available = false }).hidden)
  end)
end)

describe("frames.resources", function()
  local SOULS = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS"
  local NECROSIS = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS"
  local BLOODLUST = "COMBATV2_BUFF_MELEE_BLOODLUST_STACKS"

  -- The models for adrenaline and the other reads given, with no stacks unless reads has them.
  local function resources(adrenaline, reads, markers)
    reads = reads or {}
    reads.adrenaline = adrenaline
    reads.spenders = reads.spenders or {}
    return frames.resources(reads, markers or MARKERS)
  end

  it("shows adrenaline percent and fill from tenths of a percent, rounded down without float error", function()
    local model = resources(800).resource
    assert.are.equal("80%", model.text)
    assert.is_near(0.8, model.fill, 1e-9)
    assert.are.equal("29%", resources(290).resource.text)
    assert.is_nil(resources(nil).resource)
  end)

  it("fills against 100% and stays full above it, as the game's bar does, while its text shows the percent", function()
    local over = resources(1250).resource
    assert.are.same({ 1, "125%" }, { over.fill, over.text })
  end)

  it("places markers at the configured threshold and ultimate costs", function()
    local markers = resources(0, nil, { threshold = 60, ultimate = 100 }).resource.markers
    assert.are.same({ { at = 0.6 }, { at = 1 } }, markers)
  end)

  it("shows the familiar's lifepoints and its special move points of 60 as percents while one is out", function()
    local models = resources(0, { familiar = { life = 5500, lifeMax = 11000, points = 44 } })
    assert.are.same({ fill = 0.5, text = "50%" }, models.familiarLife)
    assert.are.same({ fill = 44 / 60, text = "73%" }, models.familiarPoints)
    models = resources(0)
    assert.is_nil(models.familiarLife or models.familiarPoints)
  end)

  it("counts every bar's stacks, held or not, and lists them by the ability that spends them", function()
    local models = resources(0, { spenders = { [NECROSIS] = 7, [BLOODLUST] = 3 } })
    assert.are.same({ key = "souls", count = 0, max = 3, gold = 0 }, models.souls)
    assert.are.same({ key = "necrosis", count = 7, max = 12, gold = 6, notch = 6, perBlock = 2 }, models.necrosis)
    assert.are.same({ key = "bloodlust", count = 3, max = 4, gold = 0 }, models.bloodlust)
    assert.are.equal(models.necrosis, models.byAbility.NECROMANCY_FINGER_OF_DEATH)
    assert.are.equal(models.souls, models.byAbility.NECROMANCY_VOLLEY_OF_SOULS)
  end)

  it("caps souls at 5 with a Soulbound lantern equipped and 3 without", function()
    local with = resources(0, { spenders = { [SOULS] = 5 }, lantern = true })
    assert.are.same({ key = "souls", count = 5, max = 5, gold = 5 }, with.souls)
    assert.are.same({ key = "souls", count = 3, max = 3, gold = 3 }, resources(0, { spenders = { [SOULS] = 5 } }).souls)
  end)

  it("turns each full cast's worth of stacks gold, a full soul bar or six necrosis", function()
    local function gold(spenders)
      local models = resources(0, { spenders = spenders, lantern = true })
      return { models.souls.gold, models.necrosis.gold }
    end
    assert.are.same({ 0, 6 }, gold({ [NECROSIS] = 8 }))
    assert.are.same({ 0, 12 }, gold({ [NECROSIS] = 12 }))
    assert.are.same({ 0, 0 }, gold({ [SOULS] = 4 }))
    assert.are.same({ 5, 0 }, gold({ [SOULS] = 5 }))
  end)

  it("holds 8 Bloodlust during Berserk and 4 otherwise, none of it gold", function()
    local berserk = resources(0, { spenders = { [BLOODLUST] = 6 }, berserk = true })
    assert.are.same({ key = "bloodlust", count = 6, max = 8, gold = 0 }, berserk.bloodlust)
    local full = resources(0, { spenders = { [BLOODLUST] = 4 } })
    assert.are.same({ key = "bloodlust", count = 4, max = 4, gold = 0 }, full.bloodlust)
  end)

  it("counts Death Spark to 5 on its own bar only while the Omni guard is worn, full in the highlight", function()
    local SPARKS = "COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS"
    assert.is_true(resources(0, { spenders = { [SPARKS] = 3 } }).sparks.kept)
    assert.is_nil(resources(0, { spenders = { [SPARKS] = 0 } }).sparks)
    local worn = { sparks = true }
    assert.are.same(
      { key = "sparks", count = 3, max = 5, gold = 0 },
      resources(0, { spenders = { [SPARKS] = 3 }, wearing = worn }).sparks
    )
    assert.are.equal(5, resources(0, { spenders = { [SPARKS] = 5 }, wearing = worn }).sparks.gold)
  end)

  it(
    "counts Soul Reave to 4 and Primordial Ice to 10 only while their weapons are worn, full in the highlight",
    function()
      for key, bar in pairs({
        reave = { var = "COMBATV2_BUFF_NECRO_DEVOURER_ARMGUARD_T95_PASSIVE_STACKS", max = 4 },
        ice = { var = "COMBATV2_BUFF_PRIMORDIAL_ICE_STACKS", max = 10 },
      }) do
        local function row(count, wearing)
          return resources(0, { spenders = { [bar.var] = count }, wearing = wearing })[key]
        end
        local worn = { [key] = true }
        assert.is_true(row(3).kept)
        assert.are.same({ key = key, count = 3, max = bar.max, gold = 0 }, row(3, worn))
        assert.are.equal(bar.max, row(bar.max, worn).gold)
      end
    end
  )

  it("marks Essence Corruption at 10 and 25 of 100, in the highlight from 25", function()
    local function row(count)
      local spenders = { COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS = count }
      return resources(0, { spenders = spenders, wearing = { corruption = true } }).corruption
    end
    assert.are.same({ { 10, 25 }, 100, 0 }, { row(24).marks, row(24).max, row(24).gold })
    assert.are.equal(25, row(25).gold)
  end)

  it("counts the bow's stacks only while it is worn, to 7 or 3 with Balance by Force, full in the highlight", function()
    local BOW = "COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS"
    assert.is_nil(resources(0, { spenders = { [BOW] = 0 } }).bow)
    local worn = { bow = true }
    assert.are.same(
      { key = "bow", count = 5, max = 7, gold = 0 },
      resources(0, { spenders = { [BOW] = 5 }, wearing = worn }).bow
    )
    assert.are.same(
      { key = "bow", count = 7, max = 7, gold = 7 },
      resources(0, { spenders = { [BOW] = 7 }, wearing = worn }).bow
    )
    local balanced = resources(0, { spenders = { [BOW] = 3 }, wearing = worn, balance = true }).bow
    assert.are.same({ 3, 3, 3 }, { balanced.max, balanced.count, balanced.gold })
    local over = resources(0, { spenders = { [BOW] = 6 }, wearing = worn, balance = true }).bow
    assert.are.same({ 3, 3 }, { over.count, over.gold })
  end)

  it("shows 8 Bloodlust blocks once more than 4 stacks read, even with Berserk unread", function()
    assert.are.equal(8, resources(0, { spenders = { [BLOODLUST] = 5 } }).bloodlust.max)
  end)
end)

describe("frames.target", function()
  local reads = {
    target = 25128,
    name = "Aviansie",
    lifepointsLabel = "6,800",
    healthPercent = 58,
    debuffs = { 26104, 17255 },
  }

  it("shows name, exact lifepoints, percent, fill and debuff icons", function()
    local model = frames.target(reads)
    assert.are.same({ 25128, "Aviansie" }, { model.id, model.name })
    assert.are.equal("6,800 | 58%", model.valueText)
    assert.is_near(0.58, model.fill, 1e-9)
    assert.are.same({ 26104, 17255 }, model.debuffs)
  end)

  it("writes the exact lifepoints in full, as the target has no max, and the amount or percent alone", function()
    assert.are.equal("6,800 | 58%", frames.target(reads, "full").valueText)
    assert.are.equal(
      "12,242 | 58%",
      frames.target({ target = 1, lifepointsLabel = "12,242", healthPercent = 58 }, "full").valueText
    )
    assert.are.equal(
      "12.2K | 58%",
      frames.target({ target = 1, lifepointsLabel = "12,242", healthPercent = 58 }, "short").valueText
    )
    assert.are.equal("6,800", frames.target(reads, "amount").valueText)
    assert.are.equal("58%", frames.target(reads, "percent").valueText)
  end)

  it("writes the most an enemy can have from the boss bar, or from what it has at 100%", function()
    local seen = {}
    local function text(format, target, lifepoints, percent, bossMax)
      local now = { target = target, lifepointsLabel = lifepoints, healthPercent = percent, bossMax = bossMax }
      return frames.target(now, format, seen).valueText
    end
    -- Met part way down, so its most is not known until it is full.
    assert.are.equal("6,800 | 58%", text("max", 1, "6,800", 58))
    assert.are.equal("11.7K / 11.7K", text("max", 1, "11,724", 100))
    assert.are.equal("6,800 / 11.7K", text("max", 1, "6,800", 58))
    assert.are.equal("6,800 / 11,724", text("full", 1, "6,800", 58))
    -- Each enemy keeps its own, and one that reads more than was seen loses it.
    assert.are.equal("900 | 90%", text("full", 2, "900", 90))
    assert.are.equal("6,000 / 11,724", text("full", 1, "6,000", 51))
    assert.are.equal("12,000 | 99%", text("full", 1, "12,000", 99))
    assert.are.equal("40,428 / 75,000", text("full", 3, "40,428", 54, 75000))
    assert.are.equal("40,428 | 54%", text("full", 4, "40,428", 54, 0))
    -- With no target they are forgotten.
    text("full", -1)
    assert.are.same({}, seen)
  end)

  it("falls back to the part it can read in any format", function()
    local unloaded = { target = 25128, healthPercent = 95, debuffs = {} }
    assert.are.equal("95%", frames.target(unloaded, "amount").valueText)
    assert.are.equal("6,800", frames.target({ target = 1, lifepointsLabel = "6,800" }, "percent").valueText)
  end)

  it("hides with no target or when the panel reads N/A", function()
    assert.is_true(frames.target({ target = -1, healthPercent = 0, debuffs = {} }).hidden)
    assert.is_true(frames.target({ target = 25128, lifepointsLabel = "N/A", debuffs = {} }).hidden)
  end)

  it("shows the percent alone when the native panel is unloaded", function()
    local model = frames.target({ target = 25128, healthPercent = 95, debuffs = {} })
    assert.are.equal("", model.name)
    assert.are.equal("95%", model.valueText)
  end)
end)
