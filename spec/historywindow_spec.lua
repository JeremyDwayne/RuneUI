local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local fightlist = require("src/hud/fightlist")
local historywindow = require("src/hud/historywindow")
local savedfights = require("src/settings/savedfights")

-- A finished src/track/fights fight on boss of ticks and damage: Galeshot once, then Greater Ricochet ricochets
-- times.
local function fight(boss, ticks, damage, ricochets)
  local casts = { { 0, "GALESHOT" } }
  for i = 1, ricochets do
    casts[#casts + 1] = { 3 * i, "RICOCHET" }
  end
  return {
    name = boss,
    boss = true,
    ticks = ticks,
    damage = damage,
    casts = casts,
    abilities = { GALESHOT = { name = "Galeshot" }, RICOCHET = { name = "Greater Ricochet" } },
  }
end

-- Saved fights, oldest first: the best Vorago kill, a Raksha kill, then a slower Vorago kill.
local function savedKills()
  local saved = savedfights.load(fakeStore(), "c0000aaaa")
  saved.add(fight("Vorago", 500, 4300000, 2), 9060, "20:58")
  saved.add(fight("Raksha", 380, 3400000, 1), 9060, "21:03")
  saved.add(fight("Vorago", 570, 4100000, 4), 9060, "21:14")
  return saved
end

-- Every text on shown canvases under root, in the order drawn, and where each sits on its canvas.
local function canvasTexts()
  local texts = {}
  local at = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) then
      for _, t in ipairs(c.texts or {}) do
        texts[#texts + 1] = t.text
        at[t.text] = t
      end
    end
  end
  return texts, at
end

local function has(text)
  local _, at = canvasTexts()
  return at[text] ~= nil
end

describe("history window", function()
  before_each(fake.reset)

  -- The window over savedKills on a root, with clickText(text) clicking the list where a text sits.
  local function opened(id)
    local root = fake.component()
    root:SetSize(1710, 1041)
    local saved = savedKills()
    local before = fake.live(root)
    local window = historywindow.create(root, {
      fights = function()
        return saved
      end,
      rate = function()
        return "dps"
      end,
    })
    window.open(id)
    local function clickText(text)
      local _, at = canvasTexts()
      local back = fake.find(function(c, d)
        return fake.hasHook(c, "ONCLICK") and fake.hasHook(c, "ONSCROLLWHEEL") and d.width > 600
      end)
      fake.hook(back, "ONCLICK", at[text].x + 1, at[text].y + 1)
    end
    return window, saved, clickText, root, before
  end

  it("lists every fight newest first with its date, length, damage and rate, and marks each boss's best", function()
    opened()
    local texts = canvasTexts()
    assert.are.same({ "14.3K best", "4.3M", "5:00", ">", "Vorago", "18 Dec 20:58" }, { table.unpack(texts, 13, 18) })
    assert.are.same({ "11.9K", "4.1M", "5:42", ">", "Vorago", "18 Dec 21:14" }, { table.unpack(texts, 1, 6) })
    assert.is_true(has("14.9K best"))
    assert.is_truthy(fake.find(function(_, d)
      return d.content == "3 of 50 fights"
    end))
  end)

  it("opens a fight against the best kill of its boss, with its casts by ability", function()
    opened(3)
    for _, text in ipairs({
      "Against your best",
      "Best, 18 Dec 20:58",
      "0:42 slower",
      "200K less",
      "2.3K lower",
      "2 more",
      "Greater Ricochet",
      "2 of 2 abilities",
    }) do
      assert.is_true(has(text), text)
    end
  end)

  it("shows the best kill on its own, and a fight's casts in order", function()
    local _, _, clickText = opened(1)
    assert.is_true(has("Your best kill"))
    assert.is_false(has("Difference"))
    clickText("Cast order")
    assert.is_true(has("3 casts"))
    assert.is_true(has("0:03"))
    clickText("Casts by ability")
    assert.is_true(has("2 of 2 abilities"))
  end)

  it("opens and closes a fight from its row", function()
    local _, _, clickText = opened()
    assert.is_false(has("Against your best"))
    clickText("18 Dec 21:14")
    assert.is_true(has("Against your best"))
    clickText("18 Dec 21:14")
    assert.is_false(has("Against your best"))
  end)

  it("deletes a fight and clears them all only on a second click", function()
    local _, saved, clickText = opened(3)
    clickText("Delete fight")
    assert.are.equal(3, #saved.list())
    clickText("Greater Ricochet")
    assert.is_true(has("Delete fight"))
    clickText("Delete fight")
    clickText("Confirm delete")
    assert.are.equal(2, #saved.list())
    fake.press("Clear all")
    assert.are.equal(2, #saved.list())
    fake.press("Confirm clear")
    assert.are.equal(0, #saved.list())
    assert.is_true(has(historywindow.NONE))
  end)

  it("holds nothing once closed", function()
    local window, _, _, root, before = opened(3)
    window.close()
    assert.are.same({ false, before }, { window.isOpen(), fake.live(root) })
  end)
end)

describe("fight list", function()
  before_each(fake.reset)

  local function openedList(saved)
    local root = fake.component()
    root:SetSize(1710, 1041)
    local picked = {}
    local states = {}
    local list = fightlist.create(root, {
      pick = function(id)
        picked[#picked + 1] = id or "all"
      end,
      changed = function(open)
        states[#states + 1] = open
      end,
    })
    list.open({ x = 100, y = 200, w = 272, h = 171 }, saved.list(), "dps")
    local edge = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 272
    end)
    return list, picked, states, edge, root
  end

  it("lists the newest fights under the meter and picks the one clicked", function()
    local list, picked, states, edge = openedList(savedKills())
    local texts = canvasTexts()
    assert.are.same({ "11.9K", "4.1M", "18 Dec", "Vorago" }, { table.unpack(texts, 1, 4) })
    assert.are.equal("All 3 fights", texts[#texts])
    assert.are.same({ 100, 371 }, { edge.parent.x, edge.parent.y })
    fake.hook(edge, "ONCLICK", 10, 30)
    assert.are.same({ { 2 }, { true, false }, false }, { picked, states, list.isOpen() })
  end)

  it("picks the fight a row shows when another saved while the list was open", function()
    local saved = savedKills()
    local _, picked, _, edge = openedList(saved)
    table.insert(saved.list(), 1, { id = 99, boss = "Vorago", ticks = 100, damage = 1000, abilities = {}, casts = "" })
    fake.hook(edge, "ONCLICK", 10, 30)
    assert.are.same({ 2 }, picked)
  end)

  it("opens every fight from its last row, and closes on a click outside, holding nothing", function()
    local list, picked, _, edge, root = openedList(savedKills())
    fake.hook(edge, "ONCLICK", 10, 3 * 22 + 5)
    assert.are.same({ "all" }, picked)
    list.open({ x = 100, y = 200, w = 272, h = 171 }, {}, "dps")
    assert.is_true(has(fightlist.NONE))
    local sheet = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 1710
    end)
    fake.hook(sheet, "ONCLICK")
    assert.are.same({ false, 0 }, { list.isOpen(), fake.live(root) })
  end)
end)
