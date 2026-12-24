local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local cooldowns = require("src/track/cooldowns")
local framespage = require("src/options/framespage")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

local label, chip, pick = samples.label, samples.chip, samples.pick

-- An open Player and target page. Returns the page, its settings, a count of HUD refreshes and the store, whose writes
-- counts its saves.
local function open()
  local store = fakeStore()
  local saved = settings.load(store)
  local refreshed = { count = 0 }
  local page = framespage.create(fake.component(), 884, 594, {
    saved = saved,
    view = view,
    tracker = cooldowns.tracker(),
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  }, {})
  page.open()
  return page, saved, refreshed, store
end

-- The colour popup's shade square and hue strip hit areas.
local function squareAndStrip()
  local function sized(w)
    return fake.find(function(c, d)
      return d.width == w and d.height == 100 and fake.hasHook(c, "ONCLICK")
    end)
  end
  return sized(200), sized(14)
end

-- The colour popup's hex field, the first field showing a #RRGGBB code.
local function hexField()
  return fake.find(function(c, d)
    return fake.hasHook(c, "ONCONTENTCHANGED") and type(d.content) == "string" and d.content:sub(1, 1) == "#"
  end)
end

describe("framespage", function()
  before_each(fake.reset)

  it("turns each frame on or off and sets its size, and what both frames share", function()
    local _, saved, refreshed = open()
    fake.press("Show", 1)
    fake.press("Show", 2)
    -- Steppers run the player's width, height and prayer bar, then the target's width and height.
    fake.press("+", 1)
    fake.press("-", 3)
    fake.press("+", 5)
    assert.are.equal(
      "Match HUD",
      fake.chosen(samples.onRow("Frame border", function(c)
        return c.entries ~= nil
      end)[1])
    )
    pick("Game frame")
    pick("12.2K")
    pick("Percent")
    local a = saved.appearance()
    assert.are.same({ false, false, 8 }, { a.playerFrame, a.targetFrame, refreshed.count })
    assert.are.same({ 251, 5, 39 }, { a.playerWidth, a.prayerHeight, a.targetHeight })
    assert.are.same({ "game", "amount", "percent" }, { a.border, a.lifepoints, a.prayerText })
  end)

  it("mirrors a frame's lifepoints text and the way it drains, in the preview too", function()
    local _, saved = open()
    local function ticks(name)
      return samples.onRow(name, function(c)
        return c.check
      end)
    end
    assert.is_truthy(label("58K | 58%"))
    fake.press("Percent first", 2)
    assert.is_truthy(label("58% | 58K"))
    assert.is_truthy(label("12.2K | 77%"))
    fake.press("Drain left to right", 2)
    local a = saved.appearance()
    assert.are.same({ false, true, false, true }, {
      a.playerPercentFirst,
      a.targetPercentFirst,
      a.playerReversed,
      a.targetReversed,
    })
    assert.are.same({ 1, 1 }, { ticks("Percent first")[1].alpha, ticks("Percent first")[2].alpha })
    pick("78%")
    assert.are.same({ 0.45, 0.45 }, { ticks("Percent first")[1].alpha, ticks("Percent first")[2].alpha })
  end)

  it("sets the frames' labels on its Labels tab and puts them back", function()
    local page, saved = open()
    fake.press("Labels")
    assert.is_nil(label("Frame border"))
    samples.stepLabel("Player name", "+", 1)
    assert.are.equal(1, saved.appearance().labels.playerName.x)
    fake.press("Reset labels")
    assert.are.equal(0, saved.appearance().labels.playerName.x)
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it(
    "previews the frames in the middle, under the backdrop's buttons once they are wide enough to reach them",
    function()
      local page, saved = open()
      local function playerAt()
        local layer = label("Player").parent
        while layer.width ~= saved.appearance().playerWidth do
          layer = layer.parent
        end
        return layer.x, layer.y
      end
      assert.are.same({ 177, 55 }, { playerAt() })
      saved.setAppearance("playerWidth", 400)
      saved.setAppearance("targetWidth", 400)
      saved.setAppearance("targetHeight", 80)
      page.open()
      assert.are.same({ 27, 64 }, { playerAt() })
    end
  )

  it("names the chip saved on its bar and shows its hex in the popup", function()
    local _, saved = open()
    fake.press("Default")
    fake.hook(chip("Gold"), "ONCLICK")
    assert.are.equal("gold", saved.appearance().playerColour)
    assert.are.equal("#F2C66D", hexField().content)
    assert.is_not_nil(label("Gold"))
  end)

  it("saves a typed hex colour among the recent ones on Enter, and ignores an invalid one", function()
    local _, saved, refreshed = open()
    fake.press("Default")
    local field = hexField()
    local submit = ui.InputFieldActionResult.SUBMIT
    fake.hook(field, "ONCONTENTCHANGED", submit, "#12345")
    fake.hook(field, "ONCONTENTCHANGED", submit, "#12345G")
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "#123456")
    assert.are.same({ "default", 0 }, { saved.appearance().playerColour, refreshed.count })
    fake.hook(field, "ONCONTENTCHANGED", submit, "#123456")
    assert.are.same({ 0x123456, 1 }, { saved.appearance().playerColour, refreshed.count })
    assert.are.same({ 0x123456 }, saved.recentColours())
  end)

  it("shows a dragged colour on the HUD as the cursor moves and saves it once on release", function()
    local page, saved, refreshed, store = open()
    fake.press("Default")
    local square = squareAndStrip()
    local writes = store.writes
    fake.mouse.x, fake.mouse.y = 500, 300
    fake.hook(square, "ONCLICK", 200, 0)
    local hue = style.hsv(style.FRAME_COLOURS.player)
    assert.are.equal(style.rgb(hue, 1, 1), saved.appearance().playerColour)
    fake.mouse.x, fake.mouse.y = 400, 350
    page.follow()
    local dragged = saved.appearance().playerColour
    local _, sat, v = style.hsv(dragged)
    assert.are.same({ 0.5, 0.5 }, { math.floor(sat * 10 + 0.5) / 10, math.floor(v * 10 + 0.5) / 10 })
    assert.are.same({ writes, 2 }, { store.writes, refreshed.count })
    page.follow()
    assert.are.equal(2, refreshed.count)
    fake.hook(square, "ONRELEASE")
    assert.are.same({ dragged, writes + 2 }, { saved.appearance().playerColour, store.writes })
  end)

  it("puts back the colour from before a drag the popup closes on", function()
    local page, saved, _, store = open()
    fake.press("Default")
    local square = squareAndStrip()
    local writes = store.writes
    fake.hook(square, "ONCLICK", 200, 0)
    page.closePopups()
    assert.are.same({ "default", writes }, { saved.appearance().playerColour, store.writes })
    assert.has_error(function()
      chip("Green")
    end)
  end)

  it("moves the hue mark when a hue is picked for a grey, whose colour the hue does not change", function()
    local _, saved = open()
    fake.press("Default")
    local square, strip = squareAndStrip()
    local mark = fake.find(function(_, d)
      return d.width == 18 and d.height == 4
    end)
    -- How far down the strip the mark's top is.
    local function down()
      fake.global = true
      local y = mark.xyGlobal.y - strip.xyGlobal.y
      fake.global = false
      return y
    end
    fake.hook(square, "ONCLICK", 0, 0)
    fake.hook(square, "ONRELEASE")
    assert.are.equal(0xffffff, saved.appearance().playerColour)
    fake.hook(strip, "ONCLICK", 0, 100)
    fake.hook(strip, "ONRELEASE")
    assert.are.equal(98, down())
    fake.hook(strip, "ONCLICK", 0, 0)
    fake.hook(strip, "ONRELEASE")
    assert.are.equal(-2, down())
    fake.hook(square, "ONCLICK", 200, 0)
    fake.hook(square, "ONRELEASE")
    assert.are.equal(0xff0000, saved.appearance().playerColour)
  end)

  describe("a colour that changes with health", function()
    -- Opens Player colour's popup and turns it on. Returns what open() does, with the health left's hit area and the
    -- missing health's last.
    local function turnedOn()
      local page, saved, refreshed, store = open()
      fake.press("Default")
      fake.press("Colour by health")
      page.follow()
      local strips = {}
      fake.find(function(c, d)
        strips[#strips + 1] = d.width == 334 and fake.hasHook(c, "ONCLICK") and c or nil
        return false
      end)
      return page, saved, refreshed, store, strips[1], strips[2]
    end

    -- The saved marks of part, the health left's when nil, as "percent colour" each.
    local function marks(saved, part)
      local out = {}
      for i, mark in ipairs(saved.appearance().playerHealthColour[part or "left"]) do
        out[i] = mark.at .. " " .. mark.colour
      end
      return out
    end

    -- Where a percent sits across the strip's hit area.
    local function across(percent)
      return 7 + 320 * percent // 100
    end

    it("turns on from the popup, keeping the colour at full health, and off again to it", function()
      local page, saved = turnedOn()
      assert.are.same({ "100 default", "20 gold" }, marks(saved))
      assert.is_truthy(label("Health left"))
      fake.press("Colour by health")
      page.follow()
      assert.is_nil(label("Health left"))
      assert.are.same({ false, "default" }, {
        saved.appearance().playerHealthColour.on,
        saved.appearance().playerColour,
      })
      fake.hook(chip("Blue"), "ONCLICK")
      assert.are.equal("blue", saved.appearance().playerColour)
    end)

    it("picks the chosen mark's colour, in the health left and the missing health each", function()
      local _, saved, _, _, strip, missing = turnedOn()
      fake.hook(chip("Red"), "ONCLICK")
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      fake.hook(chip("Black"), "ONCLICK")
      fake.hook(missing, "ONCLICK", across(12), 5)
      fake.hook(missing, "ONRELEASE")
      fake.hook(chip("Red"), "ONCLICK")
      assert.are.same({ "100 black", "20 red" }, marks(saved))
      assert.are.same({ "100 default", "12 red" }, marks(saved, "missing"))
      assert.are.equal("default", saved.appearance().playerColour)
    end)

    it("adds a mark where the strip is pressed and drags it, saving once on release", function()
      local page, saved, _, store, strip = turnedOn()
      local writes = store.writes
      fake.mouse.x, fake.mouse.y = 300, 300
      fake.hook(strip, "ONCLICK", across(60), 5)
      fake.mouse.x = 300 - 32
      page.follow()
      assert.are.equal(writes, store.writes)
      fake.hook(strip, "ONRELEASE")
      assert.are.equal(writes + 1, store.writes)
      fake.hook(chip("Blue"), "ONCLICK")
      assert.are.same({ "100 default", "50 blue", "20 gold" }, marks(saved))
      fake.press("Remove")
      assert.are.same({ "100 default", "20 gold" }, marks(saved))
      fake.press("Remove")
      assert.are.same({ "100 default" }, marks(saved))
      assert.is_nil(label("Remove"))
    end)

    it("puts the marks back when the popup closes on a drag, and saves nothing for a mark only chosen", function()
      local page, saved, _, store, strip = turnedOn()
      local writes = store.writes
      fake.hook(strip, "ONCLICK", across(20) + 4, 5)
      fake.hook(strip, "ONRELEASE")
      fake.hook(strip, "ONCLICK", across(60), 5)
      assert.are.equal(3, #marks(saved))
      page.closePopups()
      assert.are.same({ { "100 default", "20 gold" }, writes }, { marks(saved), store.writes })
    end)

    -- The hit area over the Before swatch, the one as wide as the hex field and a swatch tall.
    local function beforeSwatch()
      return fake.find(function(c, d)
        return d.width == 92 and d.height == 16 and fake.hasHook(c, "ONCLICK")
      end)
    end

    -- The field of the chosen mark's percent.
    local function percentField(shown)
      return fake.find(function(c)
        return c.content == shown and fake.hasHook(c, "ONCONTENTCHANGED")
      end)
    end

    it("takes a typed percent only once it is between the marks either side", function()
      local page, saved, _, store, strip = turnedOn()
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      local field = percentField("100")
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "9")
      assert.are.same({ "100 default", "20 gold" }, marks(saved))
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "90")
      assert.are.same({ "90 default", "20 gold" }, marks(saved))
      -- One out of range as a press on the strip takes the focus is dropped, saved nowhere.
      local writes = store.writes
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "9")
      fake.hook(strip, "ONCLICK", across(90), 5)
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS, "9")
      page.closePopups()
      assert.are.same({ { "90 default", "20 gold" }, writes }, { marks(saved), store.writes })
    end)

    it("saves nothing for a press that changes nothing", function()
      local page, _, refreshed, store, strip = turnedOn()
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      local writes, redrawn = store.writes, refreshed.count
      local plus = fake.find(function(c, d)
        return c.label == "+" and d.parent.width == 334
      end)
      fake.hook(plus, "ONBUTTONPRESSED", 0, 1)
      fake.mouse.x, fake.mouse.y = 300, 300
      fake.hook(strip, "ONCLICK", across(100), 5)
      for x = 1, 5 do
        fake.mouse.x = 300 + x
        page.follow()
      end
      fake.hook(strip, "ONRELEASE")
      assert.are.same({ writes, redrawn }, { store.writes, refreshed.count })
    end)

    it("keeps Before at the colour the chosen mark had, and moves it as another is chosen", function()
      local _, saved, _, _, strip = turnedOn()
      local function press(percent)
        fake.hook(strip, "ONCLICK", across(percent), 5)
        fake.hook(strip, "ONRELEASE")
      end
      fake.hook(chip("Blue"), "ONCLICK")
      press(20)
      fake.hook(beforeSwatch(), "ONCLICK")
      assert.are.same({ "100 default", "20 gold" }, marks(saved))
      fake.hook(chip("Blue"), "ONCLICK")
      press(100)
      press(20)
      fake.hook(beforeSwatch(), "ONCLICK")
      assert.are.same({ "100 default", "20 blue" }, marks(saved))
    end)

    it("writes nothing to a percent field that reports after the popup closed", function()
      local page = turnedOn()
      local field = percentField("20")
      page.closePopups()
      fake.writes = 0
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "30")
      assert.are.equal(0, fake.writes)
    end)

    it("makes no writes on a redraw or a frame with nothing changed", function()
      local page = turnedOn()
      fake.writes = 0
      page.open()
      page.follow()
      assert.are.equal(0, fake.writes)
    end)
  end)

  it("opens a low control's colour popup beside it, clear of the preview", function()
    open()
    local prayer = fake.find(function(c, d)
      return d.width == 150 and d.y > label("Prayer colour").y and fake.hasHook(c, "ONCLICK")
    end)
    fake.hook(prayer, "ONCLICK")
    local popup = fake.find(function(_, d)
      return d.width == 340 and d.height ~= nil
    end)
    assert.is_true(popup.x >= prayer.x + prayer.width)
    assert.is_true(popup.y >= 148 and popup.y + popup.height <= 594)
  end)

  it("closes the colour popup on a click anywhere else on the page, saving nothing", function()
    local _, saved, _, store = open()
    fake.press("Default")
    local writes = store.writes
    fake.hook(chip("Default"), "ONCLICK")
    local catcher = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 884 and d.height == 594
    end)
    fake.hook(catcher, "ONCLICK")
    assert.are.same({ nil, "default", writes }, { label("Recent"), saved.appearance().playerColour, store.writes })
  end)

  it("makes no writes on a redraw with nothing changed, with the popup open", function()
    local page = open()
    fake.press("Default")
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)
end)
