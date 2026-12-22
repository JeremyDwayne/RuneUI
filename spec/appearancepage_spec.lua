local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local appearancepage = require("src/options/appearancepage")
local cooldowns = require("src/track/cooldowns")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

-- A store counting its writes in writes.
local function fakeStore()
  local data = {}
  local store = { writes = 0 }
  function store.get(key)
    return data[key]
  end
  function store.set(key, value)
    data[key] = value
    store.writes = store.writes + 1
  end
  return store
end

-- How far the page open() built is scrolled, which it reads as it opens.
local state

-- Scrolls page's rows to y.
local function scrollTo(page, y)
  state.scroll = y
  page.open()
end

-- An open Appearance page on a 698 by 562 page layer. Returns the page, its settings, a count of HUD refreshes,
-- the number of components the page built, the layer and the store.
local function open()
  local root = fake.component()
  local store = fakeStore()
  local saved = settings.load(store)
  local refreshed = { count = 0 }
  local tooltip = view.tooltip(root)
  local before = fake.live(root)
  state = {}
  local page = appearancepage.create(root, 698, 562, {
    saved = saved,
    view = view,
    tooltip = tooltip,
    auraInfo = function()
      return {}
    end,
    tracker = cooldowns.tracker(),
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  }, state)
  page.open()
  return page, saved, refreshed, fake.live(root) - before, root, store
end

local function label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
end

-- An open page built by build, an appearancepage constructor, on a 698 by 562 page layer, with history run by the
-- page's Fight history button. Returns its settings.
local function openBars(build, saved, history)
  local root = fake.component()
  saved = saved or settings.load(fakeStore())
  local page = build(root, 698, 562, {
    history = history,
    saved = saved,
    view = view,
    tooltip = view.tooltip(root),
    auraInfo = function()
      return {}
    end,
    tracker = cooldowns.tracker(),
    refresh = function() end,
  }, {})
  page.open()
  return saved
end

-- An open Windows page on a 698 by 562 page layer, listing Public chat open and Clan chat closed. Returns its
-- settings, a count of HUD refreshes and the page.
local function openWindows()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  local refreshed = { count = 0 }
  local page = appearancepage.windows(root, 698, 562, {
    saved = saved,
    view = view,
    tracker = cooldowns.tracker(),
    windows = function()
      return {
        open = { { name = "CHAT_WINDOW", label = "Public chat" } },
        closed = { { name = "CHAT_WINDOW_4", label = "Clan chat" } },
      }
    end,
    refresh = function()
      refreshed.count = refreshed.count + 1
    end,
  }, {})
  page.open()
  return saved, refreshed, page
end

local chip = samples.chip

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

-- The settings' viewport, content layer and the row holding the label reading content, shown or not.
local function scrollParts(content)
  for _, c in ipairs(fake.created) do
    if c.content == content then
      local row = c.parent
      return row.parent.parent, row.parent, row
    end
  end
end

-- Turns the wheel over the viewport by 8 px, a sixth of a wheel unit, times times. A positive delta scrolls
-- down, as in the game's own lists.
local function wheel(delta, times)
  local viewport = scrollParts("Font")
  local bg = fake.find(function(c, d)
    return d.parent == viewport and fake.hasHook(c, "ONSCROLLWHEEL")
  end)
  for _ = 1, times do
    fake.hook(bg, "ONSCROLLWHEEL", delta / 6)
  end
end

-- Presses the game button labelled content in the row labelled row.
local function pressInRow(row, content)
  local parent = label(row).parent
  local button = fake.find(function(c, d)
    return d.parent == parent and d.label == content and fake.hasHook(c, "ONBUTTONPRESSED")
  end)
  fake.hook(button, "ONBUTTONPRESSED", 0, 1)
end

-- The nth check box from the left, default the first, in the row labelled row.
local function checkInRow(row, nth)
  local parent = label(row).parent
  local boxes = {}
  for _, c in ipairs(fake.created) do
    if c.parent == parent and c.check then
      boxes[#boxes + 1] = c
    end
  end
  table.sort(boxes, function(a, b)
    return a.x < b.x
  end)
  return boxes[nth or 1]
end

-- The number field in the row labelled row.
local function fieldInRow(row)
  local parent = label(row).parent
  return fake.find(function(c, d)
    return d.parent == parent and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
end

-- The label of the Appearance page's last row.
local LAST_ROW = "Show while you have a target"

describe("appearance page", function()
  before_each(fake.reset)

  it("saves a choice and redraws the preview and the HUD", function()
    local _, saved, refreshed = open()
    fake.press("Outline")
    assert.are.equal("outline", saved.appearance().edge)
    assert.are.equal(1, refreshed.count)
    local copies = 0
    for _, c in ipairs(fake.created) do
      if c.content == "Player" and fake.shown(c) then
        copies = copies + 1
      end
    end
    assert.are.equal(5, copies)
    fake.press("+")
    assert.are.equal(1, saved.appearance().textStep)
    assert.is_not_nil(label("14"))
  end)

  it("scrolls by the wheel and stops with 32 px below the last row", function()
    open()
    local viewport, content, last = scrollParts(LAST_ROW)
    wheel(1, 250)
    assert.are.equal(viewport.height - 32, last.y + last.height + content.y)
    wheel(-1, 250)
    assert.are.equal(0, content.y)
  end)

  it("scrolls 32 px a click on the scrollbar's arrows, within the list", function()
    open()
    local _, content = scrollParts("Font")
    local function arrow(sprite)
      return fake.find(function(c, d)
        return d.sprite == sprite and fake.hasHook(c, "ONCLICK")
      end)
    end
    fake.hook(arrow("SCROLLBAR_V2_0"), "ONCLICK")
    assert.are.equal(0, content.y)
    fake.hook(arrow("SCROLLBAR_V2_1"), "ONCLICK")
    assert.are.equal(-32, content.y)
    fake.hook(arrow("SCROLLBAR_V2_0"), "ONCLICK")
    assert.are.equal(0, content.y)
  end)

  it("scrolls by dragging the scrollbar's thumb, in proportion to its travel", function()
    local page, _, _, _, root = open()
    root:SetSize(1000, 800)
    local viewport, content = scrollParts(LAST_ROW)
    local grip = fake.find(function(c, d)
      return d.parent ~= viewport and d.alpha == 0 and fake.hasHook(c, "ONRELEASE")
    end)
    fake.mouse.x = 690
    fake.mouse.y = 200
    fake.hook(grip, "ONCLICK", 2, 2)
    -- The held grab covers its whole layer, so the cursor cannot leave it.
    assert.are.same({ 0, 0, 1000, 800 }, { grip.x, grip.y, grip.width, grip.height })
    fake.mouse.y = 260
    page.follow()
    local moved = -content.y
    assert.is_true(moved > 60)
    fake.writes = 0
    page.follow()
    assert.are.equal(0, fake.writes)
    fake.mouse.y = 2000
    page.follow()
    fake.hook(grip, "ONRELEASE")
    local _, _, last = scrollParts(LAST_ROW)
    assert.are.equal(viewport.height - 32, last.y + last.height + content.y)
    fake.writes = 0
    fake.mouse.y = 100
    page.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("builds a grab area on the screen layer while the cursor is on the thumb, which drags it too", function()
    local page, _, _, _, root = open()
    root:SetSize(1000, 800)
    local viewport, content = scrollParts(LAST_ROW)
    local function grabs()
      local found = {}
      for _, c in ipairs(fake.created) do
        if fake.shown(c) and c.parent ~= viewport and c.alpha == 0 and fake.hasHook(c, "ONRELEASE") then
          found[#found + 1] = c
        end
      end
      return found
    end
    local grip = grabs()[1]
    fake.global = true
    fake.hook(grip, "ONMOUSEOVER")
    fake.global = false
    local far = grabs()[2]
    assert.are.same({ grip.x, grip.y, grip.height }, { far.x, far.y, far.height })
    -- Shown, it is raised over a window that was raised after it was built.
    assert.is_true(far.fronted)
    fake.mouse.y = 200
    fake.hook(far, "ONCLICK", 2, 2)
    -- Held, it covers the screen layer exactly.
    assert.are.same({ 0, 0, root.width, root.height }, { far.x, far.y, far.width, far.height })
    fake.mouse.y = 260
    page.follow()
    assert.is_true(-content.y > 60)
    -- The client releases the grab area under the pressed one as the cursor leaves it, which ends nothing.
    fake.hook(grip, "ONRELEASE")
    fake.mouse.y = 300
    local before = content.y
    page.follow()
    assert.is_true(content.y < before)
    fake.hook(far, "ONRELEASE")
    assert.are.equal(1, #grabs())
    -- Leaving the thumb without a press destroys it as well.
    fake.global = true
    fake.hook(grip, "ONMOUSEOVER")
    fake.hook(grabs()[2], "ONMOUSELEAVE")
    assert.are.equal(1, #grabs())
  end)

  it("opens the colour popup only from a bar's shown part, and saves the chip clicked", function()
    local page, saved = open()
    local _, _, row = scrollParts("Player colour")
    scrollTo(page, row.y + 20)
    fake.hook(fake.textHit("Default"), "ONCLICK", 4, 2)
    assert.has_error(function()
      chip("Green")
    end)
    scrollTo(page, row.y)
    fake.pressText("Default")
    fake.hook(chip("Green"), "ONCLICK")
    assert.are.equal("green", saved.appearance().playerColour)
  end)

  it("sets the unit frames' labels from their table, opening a colour only from a row in view", function()
    local page, saved = open()
    -- The label list's own row layer sits on the page's row.
    local _, layer = scrollParts("Player name")
    scrollTo(page, layer.y)
    samples.stepLabel("Player name", "+", 1)
    assert.are.equal(1, saved.appearance().labels.playerName.x)
    local swatches = {}
    for _, c in ipairs(fake.created) do
      local parent = fake.parentOf(c)
      if parent ~= nil and fake.parentOf(parent) == layer and c.width == 150 and fake.hasHook(c, "ONCLICK") then
        swatches[#swatches + 1] = c
      end
    end
    -- With the colour, in the open label's settings, scrolled past the top.
    scrollTo(page, layer.y + 110)
    fake.hook(swatches[1], "ONCLICK", 5, 5)
    assert.is_false(page.popupOpen())
    scrollTo(page, layer.y)
    fake.hook(swatches[1], "ONCLICK", 5, 5)
    assert.is_true(page.popupOpen())
    fake.hook(chip("Game yellow"), "ONCLICK")
    assert.are.equal("yellow", saved.appearance().labels.playerName.colour)
    page.closePopups()
    scrollTo(page, layer.y - 40)
    fake.press("Reset labels")
    assert.are.same(
      { 0, "hud" },
      { saved.appearance().labels.playerName.x, saved.appearance().labels.playerName.colour }
    )
  end)

  it("blanks a number field whose box crosses the list's edge, since the client draws its text unclipped", function()
    open()
    local _, _, parent = scrollParts("Text size")
    local field
    for _, c in ipairs(fake.created) do
      if c.parent == parent and fake.hasHook(c, "ONCONTENTCHANGED") then
        field = c
      end
    end
    -- Down 104 px, 1 px past the top of the Text size field.
    wheel(1, 13)
    assert.are.same({ true, "" }, { fake.shown(field), field.content })
    wheel(-1, 2)
    assert.are.equal("13", field.content)
  end)

  it("scrolls by the wheel over a number field and the hex field", function()
    open()
    local _, content = scrollParts("Font")
    for _, field in ipairs({ fieldInRow("Text size"), hexField() }) do
      local before = content.y
      fake.hook(field, "ONSCROLLWHEEL", 1)
      assert.is_true(content.y < before)
    end
  end)

  it("chooses on a radio group and shows a choice saved elsewhere", function()
    local _, saved = open()
    fake.press("Noto Sans")
    assert.are.equal("noto", saved.appearance().font)
    local fonts = fake.find(function(_, d)
      return d.entries ~= nil and d.entries[1].label == "Museo Sans"
    end)
    saved.setAppearance("font", "cinzel")
    fake.press("Outline")
    assert.are.equal("Cinzel", fake.chosen(fonts))
  end)

  it("saves a typed number once it is in range, and on Enter saves it clamped and shows what it saved", function()
    local _, saved = open()
    local field = fake.find(function(c, d)
      return fake.hasHook(c, "ONCONTENTCHANGED") and d.content == "13"
    end)
    -- The client holds the typed text in the field before it reports it.
    local function type_(reason, contents)
      field.content = contents
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult[reason], contents)
    end
    type_("CONTENT_CHANGE", "1")
    assert.are.equal(0, saved.appearance().textStep)
    type_("CONTENT_CHANGE", "16")
    assert.are.equal(3, saved.appearance().textStep)
    type_("SUBMIT", "40")
    assert.are.same({ 6, "19" }, { saved.appearance().textStep, field.content })
    type_("SUBMIT", "big")
    assert.are.same({ 6, "19" }, { saved.appearance().textStep, field.content })
  end)

  it("names the chip saved on its bar and shows its hex in the popup", function()
    local _, saved = open()
    samples.pressPlayerColour()
    fake.hook(chip("Gold"), "ONCLICK")
    assert.are.equal("gold", saved.appearance().playerColour)
    assert.are.equal("#F2C66D", hexField().content)
    assert.is_not_nil(fake.textHit("Gold"))
  end)

  it("saves a typed hex colour among the recent ones on Enter, and ignores an invalid one", function()
    local _, saved, refreshed = open()
    samples.pressPlayerColour()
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
    local page, saved, refreshed, _, _, store = open()
    samples.pressPlayerColour()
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
    local page, saved, _, _, _, store = open()
    samples.pressPlayerColour()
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
    samples.pressPlayerColour()
    local square, strip = squareAndStrip()
    local mark = fake.find(function(_, d)
      return d.width == 18 and d.height == 4
    end)
    fake.hook(square, "ONCLICK", 0, 0)
    fake.hook(square, "ONRELEASE")
    assert.are.equal(0xffffff, saved.appearance().playerColour)
    fake.hook(strip, "ONCLICK", 0, 100)
    fake.hook(strip, "ONRELEASE")
    assert.are.equal(strip.y + 98, mark.y)
    fake.hook(strip, "ONCLICK", 0, 0)
    fake.hook(strip, "ONRELEASE")
    assert.are.equal(strip.y - 2, mark.y)
    fake.hook(square, "ONCLICK", 200, 0)
    fake.hook(square, "ONRELEASE")
    assert.are.equal(0xff0000, saved.appearance().playerColour)
  end)

  describe("a colour that changes with health", function()
    -- Opens Player colour's popup and turns it on. Returns what open() does, with the strip's hit area last.
    local function turnedOn()
      local page, saved, refreshed, _, _, store = open()
      samples.pressPlayerColour()
      fake.press("Colour by health")
      page.follow()
      return page,
        saved,
        refreshed,
        store,
        fake.find(function(c, d)
          return d.width == 334 and fake.hasHook(c, "ONCLICK")
        end)
    end

    -- The saved marks as "percent colour" each.
    local function marks(saved)
      local out = {}
      for i, mark in ipairs(saved.appearance().playerHealthColour.marks) do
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

    it("picks the chosen mark's colour, and colours the missing health instead", function()
      local _, saved, _, _, strip = turnedOn()
      fake.hook(chip("Red"), "ONCLICK")
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      fake.hook(chip("Black"), "ONCLICK")
      fake.press("Missing")
      assert.are.same({ "100 black", "20 red" }, marks(saved))
      assert.is_true(saved.appearance().playerHealthColour.missing)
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
      local _, saved, _, _, strip = turnedOn()
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      local field = percentField("100")
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "9")
      assert.are.same({ "100 default", "20 gold" }, marks(saved))
      fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "90")
      assert.are.same({ "90 default", "20 gold" }, marks(saved))
    end)

    it("saves nothing for a press that changes nothing", function()
      local page, _, refreshed, store, strip = turnedOn()
      fake.hook(strip, "ONCLICK", across(100), 5)
      fake.hook(strip, "ONRELEASE")
      local writes, redrawn = store.writes, refreshed.count
      fake.press("Health left")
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

  it("closes the colour popup on a click anywhere else on the page, saving nothing", function()
    local _, saved, _, _, _, store = open()
    samples.pressPlayerColour()
    local writes = store.writes
    fake.hook(chip("Default"), "ONCLICK")
    local catcher = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and d.width == 698 and d.height == 562
    end)
    fake.hook(catcher, "ONCLICK")
    assert.are.same({ nil, "default", writes }, { label("Recent"), saved.appearance().playerColour, store.writes })
  end)

  it("makes no writes on a redraw with nothing changed, with the popup open", function()
    local page = open()
    samples.pressPlayerColour()
    fake.writes = 0
    page.open()
    assert.are.equal(0, fake.writes)
  end)

  it("sets each highlight's border and puts every highlight back from Reset highlights", function()
    local page, saved, refreshed = open()
    local _, _, head = scrollParts("Highlights")
    scrollTo(page, head.y)
    fake.press("Corners")
    saved.setAppearance("readyColour", 0x5fd3ff)
    saved.setAppearance("endFlash", false)
    assert.are.same({ "corners", 1 }, { saved.appearance().runBorder, refreshed.count })
    fake.press("Reset highlights")
    local look = saved.appearance()
    assert.are.same({ "light", "default", true }, { look.runBorder, look.readyColour, look.endFlash })
  end)

  it("sets how the HUD shows out of combat, dimming the opacity until Fade and the target choice under Show", function()
    local _, saved, refreshed = open()
    wheel(1, 250)
    local function dimmed()
      return (checkInRow(LAST_ROW).alpha or 1) < 1
    end
    assert.are.same({ true, true }, { fieldInRow("Faded opacity %").alpha < 1, dimmed() })
    fake.press("Fade")
    assert.are.same({ "fade", 1 }, { saved.appearance().outOfCombat, refreshed.count })
    assert.are.same({ false, false }, { fieldInRow("Faded opacity %").alpha < 1, dimmed() })
    pressInRow("Faded opacity %", "+")
    assert.are.equal(35, saved.appearance().outOfCombatOpacity)
    fake.hook(fieldInRow("Faded opacity %"), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "2")
    assert.are.same({ 10, "10" }, { saved.appearance().outOfCombatOpacity, fieldInRow("Faded opacity %").content })
    fake.press("Hide")
    fake.press(LAST_ROW)
    local a = saved.appearance()
    assert.are.same({ "hide", false }, { a.outOfCombat, a.showWithTarget })
    assert.are.same({ true, false }, { fieldInRow("Faded opacity %").alpha < 1, dimmed() })
  end)

  it("fades an action bar from its row, stepping its opacity by 5 and dimming it until the bar fades", function()
    local saved = openBars(appearancepage.actionBars)
    assert.is_true(fieldInRow("Main bar").alpha < 1)
    fake.tick(checkInRow("Main bar"))
    pressInRow("Main bar", "+")
    fake.tick(checkInRow("Action bar 3", 2))
    local a = saved.appearance()
    assert.are.same({ true, 30, false, 1 }, { a.fadeBar1, a.barOpacity1, a.hoverBar3, fieldInRow("Main bar").alpha })
    assert.is_true(checkInRow("Main bar").value)
    fake.hook(fieldInRow("Main bar"), "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT, "42")
    assert.are.same({ 40, "40" }, { saved.appearance().barOpacity1, fieldInRow("Main bar").content })
    fake.press("Hover shows all bars")
    assert.is_true(saved.appearance().hoverAllBars)
  end)

  it("turns every action bar's fading off from one switch, dimming each bar's own settings", function()
    local saved = openBars(appearancepage.actionBars)
    fake.tick(checkInRow("Main bar"))
    assert.is_false(fieldInRow("Main bar").alpha < 1)
    fake.press("Fade action bars")
    local a = saved.appearance()
    assert.are.same({ false, true }, { a.fadeBars, a.fadeBar1 })
    assert.is_true(fieldInRow("Main bar").alpha < 1)
    fake.press("Fade action bars")
    assert.are.same({ true, false }, { saved.appearance().fadeBars, fieldInRow("Main bar").alpha < 1 })
  end)

  it("sets which names show and how they look from the Nameplates page, previewing each change", function()
    local saved = openBars(appearancepage.nameplates)
    assert.is_truthy(label("Mirelle"))
    fake.press("Names over enemies")
    fake.press("Museo Sans")
    pressInRow("Text size", "+")
    fake.press("Outline")
    local a = saved.appearance()
    assert.are.same({ false, "museo", 13, "outline" }, { a.enemyNames, a.plateFont, a.plateTextSize, a.plateEdge })
    assert.are.equal(id.Font.MUSEO_SANS_13PT_BOLD, label("Rasial").font)
    fake.press("Short boss names")
    assert.is_false(saved.appearance().shortBossNames)
    assert.is_truthy(label("Rasial, the First Necromancer"))
  end)

  it("counts the hidden enemies on the Nameplates page and shows them all again", function()
    local saved = settings.load(fakeStore())
    saved.setNpcHidden("Araxxor", true)
    saved.setNpcHidden("Vorkath", true)
    openBars(appearancepage.nameplates, saved)
    fake.press("Show 2 hidden")
    assert.are.equal(0, saved.hiddenNpcCount())
    assert.is_truthy(label("None hidden"))
  end)

  it(
    "turns the damage meter on, hides its abilities, counts by the minute and opens the history from its page",
    function()
      local opened = 0
      local saved = openBars(appearancepage.meter, nil, function()
        opened = opened + 1
      end)
      fake.press("Show the damage meter")
      fake.press("Show abilities")
      fake.press("DPM")
      fake.press("Fade")
      fake.press("Fight history")
      local a = saved.appearance()
      assert.are.same(
        { true, false, "dpm", "fade", 1 },
        { a.meter, a.meterAbilities, a.meterRate, a.meterOutOfCombat, opened }
      )
    end
  )

  it("sets the damage meter's header labels on its Labels tab and puts them back", function()
    local saved = openBars(appearancepage.meter)
    fake.press("Labels")
    assert.is_nil(label("Show the damage meter") and fake.shown(label("Show the damage meter")) or nil)
    samples.stepLabel("Rate", "+", 3)
    assert.are.equal(18, saved.appearance().labels.meterRate.size)
    fake.press("Reset labels")
    assert.are.equal("hud", saved.appearance().labels.meterRate.size)
    fake.press("Settings")
    fake.press("Show the damage meter")
    assert.is_true(saved.appearance().meter)
  end)

  it("shows the game's target panel, cast bar and buff bars again from the Hidden interfaces page", function()
    local saved = openBars(appearancepage.hidden)
    fake.press("Hide default target panel")
    fake.press("Hide game cast bar")
    fake.press("Hide game buff bars")
    local a = saved.appearance()
    assert.are.same({ false, false, false }, { a.hideTargetPanel, a.hideCastBar, a.hideBuffBars })
  end)

  it("tints window frames and sets every window's opacity from the Windows page", function()
    local saved, refreshed = openWindows()
    fake.pressText("Default")
    fake.hook(chip("Steel"), "ONCLICK")
    pressInRow("All windows", "-")
    local a = saved.appearance()
    assert.are.same({ "steel", 95, 2 }, { a.windowFrameColour, a.windowOpacity, refreshed.count })
    fake.press("Recolour and fade game windows")
    assert.is_true(saved.appearance().restyleWindows)
  end)

  it("gives a window its own opacity from the Add window popup and takes it away with Remove", function()
    local saved, _, page = openWindows()
    saved.setAppearance("windowOpacity", 60)
    fake.press("Add window")
    assert.are.same({ true, true }, { label("Open now") ~= nil, label("Clan chat") ~= nil })
    -- Under the Overrides heading, which sits below the colour rows, the All windows row and two headings.
    assert.is_true(label("Open now").parent.parent.parent.y > 200)
    fake.press("Public chat")
    assert.are.same({ CHAT_WINDOW = 60 }, saved.windowOpacities())
    page.closePopups()
    pressInRow("Public chat", "+")
    assert.are.same({ CHAT_WINDOW = 65 }, saved.windowOpacities())
    fake.press("Remove")
    assert.are.same({ {}, nil }, { saved.windowOpacities(), label("Public chat") })
  end)

  it("lists only the windows matching the popup's search, and a steady frame writes nothing", function()
    local _, _, page = openWindows()
    fake.press("Add window")
    local search = fake.find(function(_, d)
      return d.emptyText == "Search windows"
    end)
    fake.hook(search, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "CLAN")
    assert.are.same({ true, nil, nil }, { label("Clan chat") ~= nil, label("Public chat"), label("Open now") })
    fake.writes = 0
    page.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("saves a typed opacity only on a step of 5, keeping what is typed until then", function()
    local saved = openBars(appearancepage.actionBars)
    local field = fieldInRow("Main bar")
    field.content = "3"
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "3")
    assert.are.same({ 25, "3" }, { saved.appearance().barOpacity1, field.content })
    field.content = "35"
    fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "35")
    assert.are.equal(35, saved.appearance().barOpacity1)
  end)

  it("builds the page and its preview in at most 370 components, since the plugin layer's ids are shared", function()
    local _, _, _, built = open()
    assert.is_true(built <= 370, built)
  end)
end)
