local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local appearancepage = require("src/options/appearancepage")
local controls = require("src/ui/controls")
local cooldowns = require("src/track/cooldowns")
local settings = require("src/settings/settings")
local view = require("src/elements/view")

-- How far the page open() built is scrolled, which it reads as it opens.
local state

-- Scrolls page's rows to y.
local function scrollTo(page, y)
  state.scroll = y
  page.open()
end

-- An open Nameplates page on a 698 by 400 page layer, short enough for its rows to scroll. Returns the page, its
-- settings and the layer.
local function open()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  state = {}
  local page = appearancepage.nameplates(root, 698, 400, {
    saved = saved,
    targetDocked = function() end,
    view = view,
    tracker = cooldowns.tracker(),
    refresh = function() end,
  }, state)
  page.open()
  return page, saved, root
end

local function label(content)
  return fake.find(function(_, d)
    return d.content == content
  end)
end

-- An open page built by build, an appearancepage constructor, on a 698 by 562 page layer, with history run by the
-- page's Fight history button and targetDocked saying whether the game's target panel is docked. Returns its settings
-- and the page.
local function openBars(build, saved, history, targetDocked)
  local root = fake.component()
  saved = saved or settings.load(fakeStore())
  local page = build(root, 698, 562, {
    history = history,
    targetDocked = targetDocked or function() end,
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
  return saved, page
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

-- The label of the Nameplates page's last row.
local LAST_ROW = "Other enemies"

describe("appearance page", function()
  before_each(fake.reset)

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
    local page, _, root = open()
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
    local page, _, root = open()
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

  it("blanks a number field whose box crosses the list's edge, since the client draws its text unclipped", function()
    open()
    local _, _, parent = scrollParts("Text size")
    local field
    for _, c in ipairs(fake.created) do
      if c.parent == parent and fake.hasHook(c, "ONCONTENTCHANGED") then
        field = c
      end
    end
    -- Down 736 px, 3 px past the top of the Text size field.
    wheel(1, 92)
    assert.are.same({ true, "" }, { fake.shown(field), field.content })
    wheel(-1, 2)
    assert.are.equal("12", field.content)
  end)

  it("scrolls by the wheel over a number field", function()
    local page = open()
    local _, content = scrollParts("Font")
    scrollTo(page, 590)
    fake.hook(fieldInRow("Text size"), "ONSCROLLWHEEL", 1)
    assert.is_true(content.y < -590)
  end)

  it("opens the colour popup only from a bar's shown part, and saves the chip clicked", function()
    local page, saved = open()
    local viewport, _, row = scrollParts("Other players")
    -- The top 20 px of the row show, and with them the top 8 of its bar.
    scrollTo(page, row.y - viewport.height + 20)
    fake.hook(fake.textHit("Default"), "ONCLICK", 4, 12)
    assert.has_error(function()
      chip("Green")
    end)
    fake.hook(fake.textHit("Default"), "ONCLICK", 4, 2)
    fake.hook(chip("Green"), "ONCLICK")
    assert.are.equal("green", saved.appearance().plateNameColour)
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
    assert.is_true(label("Hover shows all bars").parent.y < label("Main bar").parent.y)
    fake.press("Hover shows all bars")
    assert.is_false(saved.appearance().hoverAllBars)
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
    fake.press("Target nameplate")
    wheel(1, 12)
    fake.press("Hide default target panel")
    wheel(1, 41)
    fake.press("12.2K / 15.6K")
    fake.press("Bottom")
    fake.press("Right")
    pressInRow("Debuffs per row", "+")
    wheel(1, 9)
    fake.press("Museo Sans")
    pressInRow("Text size", "+")
    fake.press("Outline")
    wheel(-1, 62)
    local a = saved.appearance()
    assert.are.same({ false, "museo", 13, "outline" }, { a.enemyNames, a.plateFont, a.plateTextSize, a.plateEdge })
    assert.are.same(
      { false, false, "max", "bottom", "right", 7 },
      { a.targetPlate, a.hideTargetPanel, a.targetPlateHealth, a.targetPlateSide, a.targetPlateAlign, a.targetPlatePer }
    )
    assert.are.equal(id.Font.MUSEO_SANS_13PT_BOLD, label("Graardor").font)
    fake.press("Short boss names")
    assert.is_false(saved.appearance().shortBossNames)
    assert.is_truthy(label("General Graardor"))
  end)

  it("previews RuneUI's nameplate over the target, or its name and the game's bar once undocked", function()
    local docked = true
    local saved, page = openBars(appearancepage.nameplates, nil, nil, function()
      return docked
    end)
    -- Whether the nameplate's text shows, and how many of the game's health bars do.
    local function preview(health)
      local plate, bars = label(health), 0
      for _, c in ipairs(fake.created) do
        bars = bars + (c.rects and c.width == 58 and fake.shown(c) and 1 or 0)
      end
      return { plate ~= nil and fake.shown(plate), bars }
    end
    assert.are.same({ true, 2 }, preview("62%"))
    saved.setAppearance("targetPlateHealth", "max")
    page.restyle()
    assert.are.same({ true, 2 }, preview("5,580 / 9,000"))
    saved.setAppearance("hideTargetPanel", false)
    page.restyle()
    assert.are.same({ false, 2 }, preview("5,580 / 9,000"))
    saved.setAppearance("hideTargetPanel", true)
    docked = false
    page.tick()
    assert.are.same({ false, 3 }, preview("5,580 / 9,000"))
  end)

  it("stands the game's models in the nameplates preview, without one whose name the client lacks", function()
    local function models()
      fake.reset()
      openBars(appearancepage.nameplates)
      local out = {}
      for _, c in ipairs(fake.created) do
        out[#out + 1] = c.model
      end
      return out
    end
    local dummy = id.NPC.CBTV2CA_TRAINING_DUMMY_PUNCHBAG
    assert.are.same({ -1, id.NPC.GODWARS_BANDOS_AVATAR, dummy, dummy }, models())
  end)

  it("says whether the game's target panel is docked, with the steps to dock it only while it is not", function()
    local docked = false
    local _, page = openBars(appearancepage.nameplates, nil, nil, function()
      return docked
    end)
    local function shown(content)
      local c = label(content)
      return c ~= nil and fake.shown(c)
    end
    local LAST_STEP = "3. Tick Hide default target panel again."
    wheel(1, 21)
    assert.are.same({ true, true }, { shown("Undocked"), shown(LAST_STEP) })
    docked = true
    page.tick()
    assert.are.same({ true, false }, { shown("Docked to the target"), shown(LAST_STEP) })
    fake.writes = 0
    page.tick()
    assert.are.equal(0, fake.writes)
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

  it("shows the game's cast bar and buff bars again from the Hidden interfaces page", function()
    local saved = openBars(appearancepage.hidden)
    fake.press("Hide game cast bar")
    fake.press("Hide game buff bars")
    local a = saved.appearance()
    assert.are.same({ false, false }, { a.hideCastBar, a.hideBuffBars })
  end)

  it("sets the colour and brightness of window frames and backgrounds, dimming a brightness while Game", function()
    local saved = openWindows()
    pressInRow("Frame brightness %", "-")
    pressInRow("Background brightness %", "+")
    local a = saved.appearance()
    assert.are.same({ 25, 20 }, { a.windowFrameBrightness, a.windowBackgroundBrightness })
    fake.pressText("Default")
    fake.hook(chip("Game"), "ONCLICK")
    assert.are.same({ controls.FADED, 1 }, {
      fieldInRow("Frame brightness %").alpha,
      fieldInRow("Background brightness %").alpha,
    })
  end)

  it("colours window frames and sets every window's opacity from the Windows page", function()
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
end)
