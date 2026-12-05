local frames = require("src/frames")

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
    prayerValue = 6530436,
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

  it("shows only current lifepoints when the max label is missing", function()
    local model = frames.player({ available = true, name = "J", lifepoints = 6800 })
    assert.are.equal("6,800", model.valueText)
    assert.is_nil(model.fill)
  end)

  it("decodes prayer points from the packed var and fills against the label max", function()
    local model = frames.player(reads)
    assert.are.equal("960", model.prayerText)
    assert.is_near(960 / 990, model.prayerFill, 1e-9)
  end)

  it("hides when no character is logged in", function()
    assert.is_true(frames.player({ available = false }).hidden)
  end)
end)

describe("frames.resource", function()
  it("shows adrenaline percent and fill from tenths of a percent", function()
    local model = frames.resource({ adrenaline = 800, spenders = {} }, MARKERS)
    assert.are.equal("80%", model.text)
    assert.is_near(0.8, model.fill, 1e-9)
  end)

  it("rounds the percent down without float error", function()
    assert.are.equal("29%", frames.resource({ adrenaline = 290, spenders = {} }, MARKERS).text)
  end)

  it(
    "fills against a maximum Heightened Senses raises by its boost in tenths, markers kept at their percents",
    function()
      local raised = frames.resource({ adrenaline = 550, boost = 100, spenders = {} }, MARKERS)
      assert.are.same({ 0.5, "55%" }, { raised.fill, raised.text })
      assert.are.same({ { at = 500 / 1100 }, { at = 1000 / 1100 } }, raised.markers)
    end
  )

  it("spans adrenaline past 100% with the game's percent and its markers kept at their percents", function()
    local over = frames.resource({ adrenaline = 1250, spenders = {} }, MARKERS)
    assert.are.same({ 1, "125%" }, { over.fill, over.text })
    assert.are.same({ { at = 0.4 }, { at = 0.8 } }, over.markers)
  end)

  it("places markers at the configured threshold and ultimate costs", function()
    local model = frames.resource({ adrenaline = 0, spenders = {} }, { threshold = 60, ultimate = 100 })
    assert.is_near(0.6, model.markers[1].at, 1e-9)
    assert.is_near(1.0, model.markers[2].at, 1e-9)
  end)

  it("shows the familiar's lifepoints, then its special move points of 60, as percents while one is out", function()
    local familiar = { life = 5500, lifeMax = 11000, points = 44 }
    local model = frames.resource({ adrenaline = 0, spenders = {}, familiar = familiar }, MARKERS)
    assert.are.same({
      { key = "life", fill = 0.5, text = "50%" },
      { key = "points", fill = 44 / 60, text = "73%" },
    }, model.familiar)
    assert.is_nil(frames.resource({ adrenaline = 0, spenders = {} }, MARKERS).familiar)
  end)

  local SOULS = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS"
  local NECROSIS = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS"

  local BLOODLUST = "COMBATV2_BUFF_MELEE_BLOODLUST_STACKS"

  it("shows a row of blocks for each spender of the worn style, empty or not", function()
    local spenders = { [SOULS] = 2, [NECROSIS] = 7, [BLOODLUST] = 3 }
    local model = frames.resource({ adrenaline = 0, spenders = spenders, style = "necromancy" }, MARKERS)
    assert.are.same({
      { key = "souls", count = 2, max = 3, gold = 0 },
      { key = "necrosis", count = 7, max = 12, gold = 6, notch = 6, perBlock = 2 },
    }, model.spenders)
    local empty = frames.resource({ adrenaline = 0, spenders = {}, style = "necromancy" }, MARKERS)
    assert.are.same({
      { key = "souls", count = 0, max = 3, gold = 0 },
      { key = "necrosis", count = 0, max = 12, gold = 0, notch = 6, perBlock = 2 },
    }, empty.spenders)
  end)

  it("shows Bloodlust while a melee weapon is worn, and no Necromancy row though its stacks remain", function()
    local spenders = { [NECROSIS] = 8, [BLOODLUST] = 3 }
    local melee = frames.resource({ adrenaline = 0, spenders = spenders, style = "melee" }, MARKERS)
    assert.are.same({ { key = "bloodlust", count = 3, max = 4, gold = 0 } }, melee.spenders)
    local magic = frames.resource({ adrenaline = 0, spenders = spenders, style = "magic" }, MARKERS)
    assert.are.same({}, magic.spenders)
  end)

  it("caps souls at 5 with a Soulbound lantern equipped and 3 without", function()
    local with =
      frames.resource({ adrenaline = 0, spenders = { [SOULS] = 5 }, lantern = true, style = "necromancy" }, MARKERS)
    assert.are.same({ key = "souls", count = 5, max = 5, gold = 5 }, with.spenders[1])
    local without = frames.resource({ adrenaline = 0, spenders = { [SOULS] = 5 }, style = "necromancy" }, MARKERS)
    assert.are.same({ key = "souls", count = 3, max = 3, gold = 3 }, without.spenders[1])
  end)

  it("turns each full cast's worth of stacks gold, a full soul row or six necrosis", function()
    local function gold(spenders, lantern)
      local reads = { adrenaline = 0, spenders = spenders, lantern = lantern, style = "necromancy" }
      local model = frames.resource(reads, MARKERS)
      local out = {}
      for _, row in ipairs(model.spenders) do
        out[#out + 1] = row.gold
      end
      return out
    end
    assert.are.same({ 0, 6 }, gold({ [NECROSIS] = 8 }))
    assert.are.same({ 0, 12 }, gold({ [NECROSIS] = 12 }))
    assert.are.same({ 0, 0 }, gold({ [SOULS] = 4 }, true))
    assert.are.same({ 5, 0 }, gold({ [SOULS] = 5 }, true))
  end)

  it("lists every spender by the ability that spends it, shown or not", function()
    local model = frames.resource({ adrenaline = 0, spenders = { [NECROSIS] = 8 }, style = "melee" }, MARKERS)
    assert.are.equal(1, #model.spenders)
    assert.are.equal(8, model.byAbility.NECROMANCY_FINGER_OF_DEATH.count)
    assert.are.same({ key = "souls", count = 0, max = 3, gold = 0 }, model.byAbility.NECROMANCY_VOLLEY_OF_SOULS)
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
    assert.are.equal("Aviansie", model.name)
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
