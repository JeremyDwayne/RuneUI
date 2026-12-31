local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local mouse = require("spec/support/mouse")
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local minimapicon = require("src/elements/minimapicon")
local options = require("src/options/options")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local templates = require("src/settings/templates")
local view = require("src/elements/view")

local TITLES = {
  "Drag a part to move it",
  "Click a part to change its anchor",
  "Shift click a part to move it by one pixel",
  "Open RuneUI from the minimap",
  "Start over, or finish",
}

-- Edit mode over the HUD of the template called name on a window of w by h at scale percent, with every part out of use
-- when none is true. The minimap is in the window's top right corner, and icon is the button on it.
local function start(name, w, h, scale, none)
  local root = fake.component()
  root:SetSize(w or 1920, h or 1080)
  local saved = settings.load(fakeStore(), root.height, root.width)
  saved.newProfile(templates.named(name))
  saved.setHudScale(scale or 100)
  local hud = draw.span(root)
  draw.scale(hud, saved.hudScale() / 100)
  local tooltip = view.tooltip(hud)
  local elements = view.resourceBars(hud)
  elements.player, elements.target = view.playerFrame(hud), view.targetFrame(hud)
  elements.upkeepBuffs = view.buffRow(hud, view.BUFF_ROWS.upkeepBuffs, tooltip, function() end)
  elements.stacks = view.stackGroup(hud, saved.groupedStacks)
  for _, bar in ipairs(saved.cooldownBarNames()) do
    elements[bar] = view.cooldownBar(hud, tooltip)
    elements[bar].update(samples.readyTiles(4))
  end
  for _, element in pairs(elements) do
    element.inUse = not none
  end
  local t = { root = root, saved = saved, elements = elements }
  local minimap = { x = root.width - 230, y = 20, w = 210, h = 210 }
  t.icon = minimapicon.create(hud, {
    open = function()
      t.window.open()
    end,
    box = function()
      return minimap
    end,
    moved = function(lock, spot, x, y)
      t.moved = { lock, spot, x, y }
    end,
  })
  -- Draws the button, with the minimap away for closed.
  function t.refresh(closed)
    t.icon.update(saved.appearance(), not closed and minimap or nil)
  end
  t.refresh()
  t.window = options.create(
    root,
    rig.deps(root, saved, {
      elements = elements,
      minimap = t.icon,
      refresh = t.refresh,
    })
  )
  t.idle = fake.live(root)
  t.window.edit()
  return t
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- The titles of the cards that show.
local function titles()
  local out = {}
  for _, title in ipairs(TITLES) do
    out[#out + 1] = shows(title) and title or nil
  end
  return out
end

-- Where c is on the screen, { x, y, w, h }.
local function boxOf(c)
  local at = fake.place(c)
  return { x = at.x, y = at.y, w = c.width, h = c.height }
end

-- The layer of the card, and that of the anchor popup.
local function cardLayer()
  return fake.parentOf(fake.find(function(_, d)
    return tostring(d.content):find("^%d of %d$") ~= nil
  end))
end
local function menuLayer()
  return fake.parentOf(fake.parentOf(fake.find(function(_, d)
    return d.content == "Remove anchor"
  end)))
end

-- The part of the HUD called name on the screen.
local function partBox(t, name)
  local element = t.elements[name]
  local at, b, scale = fake.place(element.layer), layout.boxOf(element), t.saved.hudScale() / 100
  return { x = at.x + b.x * scale, y = at.y + b.y * scale, w = b.w * scale, h = b.h * scale }
end

-- What a click in the middle of the part called name lands on: "shade", or "part" where it gets through.
local function under(t, name)
  local r = partBox(t, name)
  local c = mouse.top(math.floor(r.x + r.w / 2), math.floor(r.y + r.h / 2))
  return c.alpha == 0.66 and "shade" or "part"
end

-- The rect the shade leaves lit, from the four sides round it.
local function hole()
  local sides = {}
  fake.find(function(c)
    if c.alpha == 0.66 and fake.shown(c) then
      sides[#sides + 1] = boxOf(c)
    end
  end)
  local top, bottom, left, right = table.unpack(sides)
  return { x = left.w, y = top.h, w = right.x - left.w, h = bottom.y - top.h }
end

local function frame()
  fake.fire("Draw", {})
end

-- Drags the part called name by dx, dy from its middle.
local function drag(t, name, dx, dy)
  local r = partBox(t, name)
  local x, y = r.x + r.w / 2, r.y + r.h / 2
  mouse.drag(x, y, x + dx, y + dy, frame, 40)
end

describe("the tour of edit mode", function()
  before_each(fake.reset)

  it(
    "goes through its cards with Next and Back, leaves edit mode open once skipped and closes it at the end",
    function()
      local t = start("Leveling")
      assert.are.same({}, titles())
      fake.press("Tour")
      for i, title in ipairs(TITLES) do
        assert.are.same({ { title }, true }, { titles(), shows(i .. " of 5") })
        assert.are.same({ i > 1, i < 5, i < 5, i == 5 }, {
          shows("Back"),
          shows("Skip tour"),
          shows("Next"),
          shows("Finish"),
        })
        if i < 5 then
          fake.press("Next")
        end
      end
      fake.press("Back")
      assert.are.same({ TITLES[4] }, titles())
      fake.press("Skip tour")
      assert.are.same({ {}, true, false }, { titles(), t.window.editing(), shows("Target locked") })
      fake.press("Tour")
      for _ = 1, 4 do
        fake.press("Next")
      end
      fake.press("Finish")
      assert.are.same({ {}, false }, { titles(), t.window.editing() })
      assert.are.equal(t.idle, fake.live(t.root))
    end
  )

  it("lights the part each card is about, with its header and what the card opened, and blocks the rest", function()
    local t = start("Leveling")
    fake.press("Tour")
    local lit = { "major", "upkeepBuffs", "target" }
    for i, name in ipairs(lit) do
      for _, each in ipairs({ "major", "upkeepBuffs", "target", "castbar" }) do
        assert.are.same({ i, each, each == name and "part" or "shade" }, { i, each, under(t, each) })
      end
      assert.are.equal(i == 2, shows("Remove anchor"))
      assert.are.equal(i == 3, shows("Target locked"))
      local card, part = boxOf(cardLayer()), partBox(t, name)
      assert.is_false(layout.touches(card.x, card.y, card.w, card.h, part, 0))
      -- Its Width button, at the end of the header, is lit too.
      local width = fake.find(function(_, d)
        return tostring(d.content):find("^Width: ") ~= nil
      end)
      local at = fake.place(width)
      assert.are_not.equal(0.66, mouse.top(at.x + 4, at.y + 4).alpha)
      fake.press("Next")
    end
    assert.are.equal("shade", under(t, "major"))
    fake.press("Next")
    assert.are.equal("shade", under(t, "major"))
    fake.press("Reset positions")
    assert.is_true(shows("Reset positions?"))
  end)

  it("names the parts and what they hang from as things stand", function()
    local t = start("Leveling")
    fake.press("Tour")
    assert.is_true(shows("Start with Major. Most of the HUD is anchored to it and comes along."))
    fake.press("Next")
    assert.is_true(shows("Upkeep buffs is anchored above Player, so the two move together."))
    fake.press("Remove anchor")
    assert.is_true(shows("Upkeep buffs has no anchor now, so it moves by itself."))
    fake.press("Skip tour")
    local anchored = {}
    for name in pairs(t.saved.anchors()) do
      anchored[#anchored + 1] = name
    end
    for _, name in ipairs(anchored) do
      t.saved.setAnchor(
        name,
        name == "target" and { target = "player", side = "right", align = "top", gap = 2, offset = 0 } or nil
      )
    end
    fake.press("Tour")
    assert.is_true(shows("Start with Player. Parts anchored to it come along."))
    fake.press("Next")
    assert.is_true(shows("Target is anchored right of Player, so the two move together."))
    -- With no anchor left there is nothing to open, so the card goes over the part.
    fake.press("Remove anchor")
    fake.press("Next")
    fake.press("Back")
    assert.is_true(shows("Target has no anchor now, so it moves by itself."))
    local card, part = boxOf(cardLayer()), partBox(t, "target")
    assert.are.same({ part.x + part.w / 2, false }, { card.x + card.w / 2, card.y + card.h > part.y })
  end)

  it("takes the shade away while a part is dragged or picks what to anchor to, and follows it after", function()
    local t = start("Leveling")
    fake.press("Tour")
    local r = partBox(t, "major")
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    mouse.pull(x, y, x - 200, y - 90, frame, 40)
    assert.are.equal("part", under(t, "player"))
    mouse.up()
    frame()
    local after = partBox(t, "major")
    assert.is_true(after.x < r.x - 150)
    assert.are.same({ "part", "shade" }, { under(t, "major"), under(t, "player") })
    local card = boxOf(cardLayer())
    assert.is_false(layout.touches(card.x, card.y, card.w, card.h, after, 0))
    fake.press("Next")
    fake.press("Change target")
    assert.are.equal("part", under(t, "player"))
    fake.press("Cancel")
    assert.are.equal("shade", under(t, "player"))
  end)

  it("fits the light to its part and what is open on it once that moved, was locked or gets its header", function()
    for _, scale in ipairs({ 75, 100, 150 }) do
      fake.reset()
      local t = start("Leveling", nil, nil, scale)
      local function settled(what)
        local before, card = hole(), boxOf(cardLayer())
        assert.is_false(layout.touches(card.x, card.y, card.w, card.h, before, 0), what .. scale)
        t.window.placeAll()
        assert.are.same({ what, before, card }, { what, hole(), boxOf(cardLayer()) })
      end
      fake.press("Tour")
      fake.fire("KeyDown", { gameKey = GameKey.SHIFT })
      drag(t, "major", 0, 0)
      fake.fire("KeyUp", { gameKey = GameKey.SHIFT })
      settled("locked")
      fake.press("Next")
      drag(t, "upkeepBuffs", 300, 100)
      settled("dragged")
    end
  end)

  it("picks another part for a card whose own went out of use", function()
    local t = start("Leveling")
    fake.press("Tour")
    fake.press("Next")
    t.elements.target.inUse = false
    t.window.placeAll()
    fake.press("Next")
    assert.are.same({ { TITLES[3] }, false }, { titles(), shows("Target locked") })
    assert.is_true(hole().w > 0)
  end)

  it("leaves out the card for each kind of part there is none of", function()
    local t = start("Blank", nil, nil, nil, true)
    fake.press("Tour")
    assert.are.same({ { TITLES[4] }, true, false }, { titles(), shows("1 of 2"), shows("Back") })
    fake.press("Skip tour")
    t.saved.setAppearance("minimapButton", false)
    t.refresh()
    fake.press("Tour")
    assert.are.same({ { TITLES[5] }, true }, { titles(), shows("1 of 1") })
    assert.is_true(shows("To come back, pick Edit mode in the options."))
  end)

  it("closes on Esc before edit mode does, and after what a card opened", function()
    local t = start("Leveling")
    local function esc()
      fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
      return { #titles(), t.window.editing() }
    end
    fake.press("Tour")
    fake.press("Next")
    assert.are.same({ { 1, true }, false }, { esc(), shows("Remove anchor") })
    fake.press("Next")
    assert.are.same({ { 1, true }, false }, { esc(), shows("Target locked") })
    assert.are.same({ { 0, true }, { 0, false } }, { esc(), esc() })
  end)

  it("lights the minimap button in a ring on its card, beside its right click menu, and has it work there", function()
    local t = start("Leveling")
    local function open()
      fake.press("Tour")
      for _ = 1, 3 do
        fake.press("Next")
      end
    end
    -- What the mouse finds on the button: whether that is not the shade, and whether its right click menu comes.
    local function onButton()
      local at = t.icon.at()
      mouse.to(at.x + at.w / 2, at.y + at.h / 2)
      return { mouse.top(fake.mouse.x, fake.mouse.y).alpha ~= 0.66, t.icon.hovered() }
    end
    open()
    assert.are.same({ true, true }, onButton())
    for _, entry in ipairs({ "Edit mode", "Turn on out of combat fading", "Hide minimap button" }) do
      assert.is_true(shows(entry), entry)
    end
    -- A drag puts it elsewhere, and the card goes along.
    local before = boxOf(cardLayer())
    mouse.pull(fake.mouse.x, fake.mouse.y, 400, 600, frame, 40)
    mouse.up()
    assert.are.same({ false, 384, 584 }, { t.moved[1], t.moved[3], t.moved[4] })
    t.saved.setAppearance("minimapLock", false)
    t.saved.setAppearance("minimapX", 384)
    t.saved.setAppearance("minimapY", 584)
    t.refresh()
    assert.are.same({ true, true }, onButton())
    local card = boxOf(cardLayer())
    assert.are.same(
      { true, false },
      { card.x < before.x, layout.touches(card.x, card.y, card.w, card.h, t.icon.at(), 0) }
    )
    -- Its menu can turn it off, and one that rides the minimap goes with that.
    local gone = "The button is hidden now. RuneUI's panel on the ribbon can show it, and opens the options too."
    t.saved.setAppearance("minimapButton", false)
    t.refresh()
    assert.are.same({ true, false }, { shows(gone), shows("Hide minimap button") })
    t.saved.setAppearance("minimapButton", true)
    t.saved.setAppearance("minimapLock", true)
    t.refresh(true)
    assert.are.same({ true, false }, { shows(gone), shows("Hide minimap button") })
    -- The card has nothing to be beside then, so it goes to the middle.
    local r = boxOf(cardLayer())
    assert.are.equal(t.root.width / 2, r.x + r.w / 2)
    fake.press("Next")
    assert.is_true(shows("To come back, pick Edit mode in the options."))
    fake.press("Back")
    t.refresh()
    -- A click opens the options, which close edit mode and the tour.
    onButton()
    mouse.down()
    mouse.up()
    assert.are.same({ {}, true }, { titles(), shows("Global settings") })
    local live = fake.live(t.root)
    fake.press("Edit mode")
    open()
    fake.press("Done")
    assert.are.same({ {}, live }, { titles(), fake.live(t.root) })
  end)

  it("keeps each card in the window, clear of its part and the anchor popup, at other sizes and scales", function()
    for _, name in ipairs({ "Endgame", "Essentials", "Skilling" }) do
      for _, size in ipairs({ { 1366, 768, 75 }, { 1920, 1080, 105 }, { 2560, 1440, 150 } }) do
        fake.reset()
        local t = start(name, table.unpack(size))
        fake.press("Tour")
        for i, part in ipairs({ "major", "upkeepBuffs", "target" }) do
          if not shows(TITLES[i]) then
            break
          end
          local c, about = boxOf(cardLayer()), name .. " " .. size[1] .. " card " .. i
          local inside = c.x >= 0 and c.y >= 0 and c.x + c.w <= size[1] and c.y + c.h <= size[2]
          local free = not layout.touches(c.x, c.y, c.w, c.h, partBox(t, part), 0)
          if i == 2 then
            free = free and not layout.touches(c.x, c.y, c.w, c.h, boxOf(menuLayer()), 0)
          end
          assert.are.same({ about, true, true }, { about, inside, free })
          fake.press("Next")
        end
      end
    end
  end)

  it("makes no writes on a steady tick with a card open", function()
    local t = start("Leveling")
    fake.press("Tour")
    for i = 1, 5 do
      fake.writes = 0
      fake.fire("Draw", {})
      t.refresh()
      assert.are.same({ i, 0 }, { i, fake.writes })
      if i < 5 then
        fake.press("Next")
      end
    end
  end)
end)
