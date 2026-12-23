require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local samples = require("spec/support/samples")

local DEFAULT = { on = true, place = 3, outside = false, align = "center", x = 0, y = 0, size = "hud", colour = "hud" }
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
      { on = true, place = 9, outside = false, align = "center", x = -40, y = 5, size = 27, colour = "hud" },
      read({ on = "yes", place = 12, outside = 1, align = "top", x = -99, y = 4.6, size = 99, colour = "pink" })
    )
    assert.are.same(
      { on = false, place = 1, outside = true, align = "left", x = 0, y = 0, size = 15, colour = 0x9fd3ee },
      read({ on = false, place = 1, outside = true, align = "left", size = 15, colour = 0x9fd3ee })
    )
    assert.are.equal("yellow", read({ colour = "yellow" }).colour)
  end)

  it("places a label as the tile drew it by default, and in each of nine places with its nudge", function()
    assert.are.same({ 100 + 35 - 24, 50 + 2, 21, 12, 2 }, { labels.place(setting(), KEYBIND, 100, 50, 35, 35, 0, 0) })
    local spots = {}
    for place = 1, 9 do
      spots[place] = { labels.place(setting({ place = place, x = 1, y = -1 }), KEYBIND, 0, 0, 35, 35, 4, 0, "bottom") }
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

  it("moves a label along the edge its icon's bars are on past them, and leaves the others", function()
    local moved = {}
    for _, edge in ipairs({ "top", "bottom", "left", "right" }) do
      local out = {}
      for place = 1, 9 do
        local dx, dy = labels.inward(place, edge, 4)
        out[place] = dx .. " " .. dy
      end
      moved[edge] = table.concat(out, ", ")
    end
    assert.are.same({
      top = "0 4, 0 4, 0 4, 0 0, 0 0, 0 0, 0 0, 0 0, 0 0",
      bottom = "0 0, 0 0, 0 0, 0 0, 0 0, 0 0, 0 -4, 0 -4, 0 -4",
      left = "4 0, 0 0, 0 0, 4 0, 0 0, 0 0, 4 0, 0 0, 0 0",
      right = "0 0, 0 0, -4 0, 0 0, 0 0, -4 0, 0 0, 0 0, -4 0",
    }, moved)
  end)

  it("places an outside label off its side of the icon, against the icon, with its nudge", function()
    local spots = {}
    for place = 1, 9 do
      local own = setting({ outside = true, place = place, x = 1, y = -1 })
      spots[place] = { labels.outside(own, 12, 100, 50, 36, 36) }
    end
    local below = { 100 + 18 - 200 + 1, 50 + 36 + 2 - 1, 400, 12, 1 }
    assert.are.same({
      { 100 - 2 - 400 + 1, 50 - 1, 400, 12, 2 },
      { 100 + 18 - 200 + 1, 50 - 2 - 12 - 1, 400, 12, 1 },
      { 100 + 36 + 2 + 1, 50 - 1, 400, 12, 0 },
      { 100 - 2 - 400 + 1, 50 + 12 - 1, 400, 12, 2 },
      -- The middle is the icon itself, so it sits below.
      below,
      { 100 + 36 + 2 + 1, 50 + 12 - 1, 400, 12, 0 },
      { 100 - 2 - 400 + 1, 50 + 24 - 1, 400, 12, 2 },
      below,
      { 100 + 36 + 2 + 1, 50 + 24 - 1, 400, 12, 0 },
    }, spots)
  end)

  it("lines an outside label above or below the icon up with an edge of it, and no other", function()
    local function across(place, align)
      local own = setting({ outside = true, place = place, align = align })
      local x, _, _, _, column = labels.outside(own, 12, 100, 50, 36, 36)
      return { x, column, labels.aligns(own) }
    end
    assert.are.same({ 100, 0, true }, across(8, "left"))
    assert.are.same({ 100 + 36 - 400, 2, true }, across(2, "right"))
    assert.are.same({ 100 + 36 + 2, 0, false }, across(3, "right"))
    assert.is_false(labels.aligns(setting({ place = 8 })))
  end)

  it("keeps any outside label inside the layer that holds it", function()
    for place = 1, 9 do
      for _, nudge in ipairs({ labels.NUDGE.min, labels.NUDGE.max }) do
        for _, align in ipairs(labels.ALIGNS) do
          local own = setting({ outside = true, place = place, align = align.id, x = nudge, y = nudge })
          local x, y, w, h = labels.outside(own, 36, 0, 0, 24, 24)
          assert.is_true(x > -draw.FLOAT.x and x + w < 24 + draw.FLOAT.x)
          assert.is_true(y > -draw.FLOAT.y and y + h < 24 + draw.FLOAT.y)
        end
      end
    end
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
    local function shift(timePlace, countPlace, near, far)
      return labels.clearance({ place = timePlace, points = 16 }, { place = countPlace, points = 12 }, 40, near, far)
    end
    assert.are.same({ 1, -1 }, { shift(5, 3, 0, 0), shift(5, 7, 0, 0) })
    assert.are.same({ 7, -7 }, { shift(5, 3, 6, 0), shift(5, 7, 6, 0) })
    -- It stops at the icon's edge, or at a bar there.
    assert.are.same({ -13, -9, 0 }, { shift(5, 7, 40, 0), shift(5, 7, 40, 4), shift(5, 3, 0, 13) })
    assert.are.same({ 0, 0 }, { shift(8, 7, 6, 0), shift(5, 4, 6, 0) })
    local time, count = { place = 5, points = 16 }, { place = 7, points = 12, outside = true }
    assert.are.equal(0, labels.clearance(time, count, 40, 6, 0))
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
