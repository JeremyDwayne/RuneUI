local labels = require("src/settings/labels")
local samples = require("spec/support/samples")

local DEFAULT = { on = true, place = 3, x = 0, y = 0, size = "hud", colour = "hud" }
-- The keybind's box on a tile: 21 by 12, 3 px in from the right and 2 down from the top.
local KEYBIND = { w = 21, h = 12, padX = 3, padY = 2 }

local function setting(changes)
  local out = {}
  for field, value in pairs(DEFAULT) do
    out[field] = value
  end
  for field, value in pairs(changes or {}) do
    out[field] = value
  end
  return out
end

-- One label read from saved over DEFAULT.
local function read(saved)
  return labels.read({ keybind = saved }, { keybind = DEFAULT }).keybind
end

describe("labels", function()
  it("reads a saved setting, taking the default for each field missing or malformed and clamping numbers", function()
    assert.are.same({ keybind = DEFAULT }, labels.read(nil, { keybind = DEFAULT }))
    assert.are.same(
      { on = true, place = 9, x = -40, y = 5, size = 27, colour = "hud" },
      read({ on = "yes", place = 12, x = -99, y = 4.6, size = 99, colour = "pink" })
    )
    assert.are.same(
      { on = false, place = 1, x = 0, y = 0, size = 15, colour = 0x9fd3ee },
      read({ on = false, place = 1, size = 15, colour = 0x9fd3ee })
    )
    assert.are.equal("yellow", read({ colour = "yellow" }).colour)
  end)

  it("places a label as the tile drew it by default, and in each of nine places with its nudge", function()
    assert.are.same({ 100 + 35 - 24, 50 + 2, 21, 12, 2 }, { labels.place(setting(), KEYBIND, 100, 50, 35, 35, 0, 0) })
    local spots = {}
    for place = 1, 9 do
      spots[place] = { labels.place(setting({ place = place, x = 1, y = -1 }), KEYBIND, 0, 0, 35, 35, 4, 0) }
    end
    assert.are.same({
      { 4, 1, 21, 12, 0 },
      { 1, 1, 35, 12, 1 },
      { 12, 1, 21, 12, 2 },
      { 4, -1, 21, 35, 0 },
      { 1, -1, 35, 35, 1 },
      { 12, -1, 21, 35, 2 },
      { 4, 16, 21, 12, 0 },
      { 1, 16, 35, 12, 1 },
      { 12, 16, 21, 12, 2 },
    }, spots)
  end)

  it("widens a label's box to its element and grows it by its points over the Style page's, never shrinking", function()
    assert.are.same({ 3, 2, 29, 16, 0 }, { labels.place(setting({ place = 1 }), KEYBIND, 0, 0, 35, 35, 0, 4) })
    assert.are.same({ 3, 2, 29, 12, 0 }, { labels.place(setting({ place = 1 }), KEYBIND, 0, 0, 35, 35, 0, -2) })
  end)

  it("draws a label in the Style page's font for its role until it has a size of its own", function()
    local look = samples.look({ font = "museo", textStep = 2 })
    assert.are.equal(look.fonts.small, labels.font(setting(), look, "small"))
    assert.are.equal(12, labels.points(setting(), look, "small"))
    assert.are.equal("MUSEO_SANS_19PT_BOLD", labels.font(setting({ size = 19 }), look, "small"))
    assert.are.equal(19, labels.points(setting({ size = 19 }), look, "small"))
  end)

  it("keeps a name that fits, else takes its initials, cutting from the end only what still does not fit", function()
    assert.are.equal("Blast", labels.fit("Blast", 60, 10))
    assert.are.equal("FSoA", labels.fit("Fractured Staff of Armadyl", 41, 10))
    assert.are.equal("EZK", labels.fit("Ek-ZekKil", 41, 10))
    assert.are.equal("RoA", labels.fit("Roar of Awakening", 41, 10))
    assert.are.equal("GCB", labels.fit("Greater Concentrated Blast", 41, 10))
    assert.are.equal("Concen", labels.fit("Concentrated", 41, 10))
    assert.are.equal("Incite", labels.fit("Incite", 35, 10))
    assert.are.equal("FS", labels.fit("Fractured Staff of Armadyl", 14, 10))
    assert.are.equal("B", labels.fit("Blast", 2, 10))
  end)

  it("draws size 9 in the client's one 9 pt font, whatever the family", function()
    local look = samples.look({ font = "museo" })
    assert.are.equal(9, read({ size = 9 }).size)
    assert.are.equal("NOTOSANS_9", labels.font(setting({ size = 9 }), look, "small"))
  end)

  it("saves only the fields that differ from each label's default, which a read takes back", function()
    local record = { size = 30, labels = { keybind = setting({ on = false }), seconds = setting() } }
    local defaults = { keybind = DEFAULT, seconds = DEFAULT }
    local saving = labels.saving(record, defaults)
    assert.are.same({ size = 30, labels = { keybind = { on = false } } }, saving)
    assert.are.same(record.labels, labels.read(saving.labels, defaults))
    assert.is_true(record.labels.seconds.on)
    assert.is_nil(labels.saving({ labels = { seconds = setting() } }, defaults).labels)
  end)

  it("moves a time in the middle row clear of a count in the top or bottom row, and leaves any other", function()
    local function shift(timePlace, countPlace, lift)
      return labels.clearance({ place = timePlace, points = 16 }, { place = countPlace, points = 12 }, 40, lift)
    end
    assert.are.equal(1, shift(5, 3, 0))
    assert.are.equal(-1, shift(5, 7, 0))
    assert.are.equal(-7, shift(5, 7, 6))
    -- It stops at the icon's edge.
    assert.are.equal(-13, shift(5, 7, 40))
    assert.are.same({ 0, 0 }, { shift(8, 7, 6), shift(5, 4, 6) })
  end)

  it("draws an icon's time smaller over a count, and smaller still at three characters", function()
    local hud = setting()
    local function points(text, counted)
      return labels.timePoints(hud, { step = 0 }, 40, labels.timeShare(text, counted))
    end
    assert.are.same({ 20, 16, 14 }, { points("24", false), points("24", true), points("12m", true) })
    assert.are.equal(11, labels.timePoints(setting({ size = 11 }), { step = 0 }, 40, "long"))
  end)

  it("gives a label's own colour, and none while it follows its element's", function()
    assert.is_nil(labels.rgb("hud"))
    assert.are.equal(0xffea00, labels.rgb("yellow"))
    assert.are.equal(0x123456, labels.rgb(0x123456))
  end)
end)
