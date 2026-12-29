_G.id = require("spec/support/names").id
require("spec/support/globals")
local bossicons = require("src/data/bossicons")
local bossmodel = require("src/track/bossmodel")
local samplefight = require("src/track/samplefight")

local NONE = { value = 0, max = 0 }

-- A src/game/bossbar read of boss struct at 500 of 1,000 lifepoints, with fields over it.
local function reads(fields)
  local r = {
    struct = 9,
    health = { value = 500, max = 1000, colour = 0x0a9900 },
    secondary = NONE,
    shield = NONE,
    main = { name = "Zamorak", marks = { 0.5 } },
    bars = {},
    icons = {},
  }
  for field, value in pairs(fields or {}) do
    r[field] = value
  end
  return r
end

describe("bossmodel", function()
  local boss
  before_each(function()
    boss = bossmodel.create()
  end)

  it("is hidden with no boss bar", function()
    assert.are.same({ hidden = true }, boss.update(nil))
  end)

  it("shows the kill timer beside a boss, and alone while no boss bar is up or a new one settles", function()
    local timer = { text = "01:24", rgb = 0x00ff00 }
    local alone = { hidden = false, bars = {}, icons = {}, timer = timer }
    assert.are.same(alone, boss.update(nil, "short", timer))
    local r = reads()
    r.icons = nil
    assert.are.same(alone, boss.update(r, "short", timer))
    local model = boss.update(r, "short", timer)
    assert.are.same({ "Zamorak", timer }, { model.main.name, model.timer })
  end)

  it("fills the bar with a shield before a second value and either before the boss's health", function()
    local health = boss.update(reads()).main
    assert.are.same({ 0.5, "500 | 50%", 0x0a9900 }, { health.fill, health.valueText, health.colour })
    local grey = { value = 1, max = 4, colour = 0x606060 }
    local secondary = boss.update(reads({ secondary = grey })).main
    assert.are.same({ 0.25, 0x606060 }, { secondary.fill, secondary.colour })
    assert.are.equal("1 / 4", boss.update(reads({ secondary = grey }), "max").main.valueText)
    local shield = boss.update(reads({ secondary = grey, shield = { value = 3, max = 4, colour = 0x219999 } })).main
    assert.are.same({ 0.75, 0x219999 }, { shield.fill, shield.colour })
    -- Each is a bar of its own, so none eases from the last or trails it.
    assert.is_true(health.id ~= secondary.id and secondary.id ~= shield.id and health.id ~= shield.id)
  end)

  it("makes a bar whose most changes another, as Zamorak's does when it turns from grey to red", function()
    local function id(value, max)
      return boss.update(reads({ secondary = { value = value, max = max, colour = 0x606060 } })).main.id
    end
    local grey = id(42923, 75000)
    assert.are.equal(grey, id(41000, 75000))
    assert.is_true(grey ~= id(37896, 37896))
  end)

  it("waits a tick with a new boss, whose values the game sets over two", function()
    -- The bar as it is on a server tick, before its icons fill.
    local function tick(fields)
      local r = reads(fields)
      r.icons = nil
      return boss.update(r)
    end
    assert.are.same({ hidden = true }, tick())
    assert.are.same({ hidden = true }, boss.update(reads()))
    assert.is_false(tick().hidden)
    assert.is_false(tick().hidden)
    -- One that takes the place of another, or of the sample fight, is no new bar, so the frame does not blink.
    assert.is_false(tick({ struct = 10 }).hidden)
    boss.update(nil)
    assert.are.same({ hidden = true }, tick({ struct = 10 }))
  end)

  it("keeps the last icons while the game still fills the bar's", function()
    local icons = { { sprite = 5, label = "3" } }
    boss.update(reads({ icons = icons }))
    local r = reads()
    r.icons = nil
    assert.are.same(icons, boss.update(r).icons)
    assert.are.same({}, boss.update(reads()).icons)
  end)

  it("keeps a sliver of colour on a bar with next to nothing left, as the game does", function()
    local broken = { value = 1, max = 85000, colour = 0x992121 }
    assert.are.equal(0.01, boss.update(reads({ secondary = broken })).main.fill)
    assert.are.equal(0, boss.update(reads({ health = { value = 0, max = 1000 } })).main.fill)
  end)

  it("keeps the fill of a boss whose number the game leaves off, and shows neither with no most", function()
    local main = boss.update(reads({ hidesNumber = true })).main
    assert.are.same({ 0.5, "" }, { main.fill, main.valueText })
    assert.is_nil(main.lifepoints)
    main = boss.update(reads({ health = NONE })).main
    assert.are.same({ "" }, { main.valueText, main.fill })
  end)

  it("gives a second boss a bar with a number, and extra bars their text alone", function()
    local model = boss.update(reads({
      second = { name = "Vorkath", colour = 0x112233, marks = {}, value = 30, max = 40 },
      bars = { { text = "Power: 10%", value = 1, max = 10, colour = 0x445566 } },
    }))
    assert.are.same({ "Vorkath", "30 | 75%", 0.75 }, { model.second.name, model.second.valueText, model.second.fill })
    local bar = model.bars[1]
    assert.are.same({ "Power: 10%", "", 0.1, 0x445566 }, { bar.name, bar.valueText, bar.fill, bar.colour })
  end)

  it("numbers the mages of Nex in the order the game lists them, and leaves other icons to their sprite", function()
    local icons = boss.update(samplefight.BOSS).icons
    assert.are.same({ 1, 2, 3 }, { icons[1].order, icons[2].order, icons[3].order })
    assert.are.same({ "Umbra", "The second to fall." }, { icons[2].name, icons[2].info })
    assert.are.same(
      { { sprite = 5, label = "3" } },
      boss.update(reads({ icons = { { sprite = 5, label = "3" } } })).icons
    )
  end)

  describe("of Zamorak's runes", function()
    -- The orders shown with the runes at places charged, and the rest grey.
    local function orders(...)
      local icons, charged = {}, {}
      for _, at in ipairs({ ... }) do
        charged[at] = true
      end
      for i, rune in ipairs(bossicons.RUNES) do
        icons[i] = { sprite = charged[i] and rune.charged or rune.grey }
      end
      local shown = {}
      for i, icon in ipairs(boss.update(reads({ icons = icons })).icons) do
        shown[i] = icon.order or 0
      end
      return shown
    end

    it("numbers each as its pad is charged, telling apart the two with one icon", function()
      assert.are.same({ 0, 0, 0, 0, 0, 0 }, orders())
      assert.are.same({ 0, 0, 0, 0, 0, 1 }, orders(6))
      assert.are.same({ 0, 2, 0, 0, 0, 1 }, orders(2, 6))
      assert.are.same({ 3, 2, 0, 0, 0, 1 }, orders(1, 2, 6))
      assert.are.same({ 3, 0, 0, 0, 0, 1 }, orders(1, 6))
      assert.are.same({ 3, 0, 4, 0, 0, 1 }, orders(1, 3, 6))
    end)

    it("numbers none of those charged before it saw them, unless there is only one", function()
      assert.are.same({ 0, 0, 0, 0, 0, 0 }, orders(1, 2))
      assert.are.same({ 0, 0, 3, 0, 0, 0 }, orders(1, 2, 3))
      boss.update(nil)
      assert.are.same({ 0, 0, 0, 1, 0, 0 }, orders(4))
    end)
  end)
end)
