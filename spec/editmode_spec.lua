local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local mouse = require("spec/support/mouse")
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local options = require("src/options/options")
local overlappanel = require("src/editmode/overlappanel")
local rig = require("spec/support/optionsrig")
local savedappearance = require("src/settings/savedappearance")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedlayout = require("src/settings/savedlayout")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

-- An earlier profile, whose unit frames are tall enough for their own header, and the bars it holds.
local function earlier()
  return fakeStore({ appearance = { frameWidth = 250 } })
end
local BARS = settings.load(earlier())

-- A cooldown group at an earlier profile's display settings showing a full first row of ready tiles, or the given
-- number in rows of perRow. An added bar starts not in use.
local function group(root, tooltip, name, count, perRow)
  local g = view.cooldownBar(root, tooltip)
  local display = BARS.cooldownBar(name)
  local bar = savedcooldownbars.bar(display)
  bar.perRow = perRow or bar.perRow
  g.configure(bar)
  local tiles = {}
  for i = 1, count or display.perRow do
    tiles[i] = { key = "K" .. i, name = "K", initials = "K", ready = true }
  end
  g.update(tiles)
  return g
end

-- The options window over every HUD element, opened, with the elements extra(hud) returns among them when it is
-- given. The HUD draws from data, a store's saved tables, or else an earlier profile's, on a layer at its scale. Only
-- one with a scale in data knows the window's size. Returns the elements by name, the settings, the options window and
-- the root.
local function openOptions(extra, data, typed)
  local root = fake.component()
  root:SetSize(1710, 1041)
  local store = data and fakeStore(data) or earlier()
  local saved = data and data.scale and settings.load(store, 1041, 1710) or settings.load(store)
  local hud = draw.span(root)
  draw.scale(hud, saved.hudScale() / 100)
  local tooltip = view.tooltip(hud)
  local elements = {
    player = view.playerFrame(hud),
    target = view.targetFrame(hud),
    boss = view.bossFrame(hud, view.tooltip(hud)),
    combatMode = view.combatMode(hud),
    major = group(hud, tooltip, "major"),
    rotation = group(hud, tooltip, "rotation"),
    utility = group(hud, tooltip, "utility"),
    custom1 = group(hud, tooltip, "custom1", 0),
    combatBuffs = view.buffRow(hud, view.BUFF_ROWS.combatBuffs, tooltip, function() end),
  }
  elements.custom1.conceal(nil)
  for name, bar in pairs(view.resourceBars(hud)) do
    elements[name] = bar
  end
  for _, name in ipairs({ "souls", "necrosis", "bloodlust", "familiarLife", "familiarPoints" }) do
    elements[name].inUse = false
    elements[name].conceal(false)
  end
  for name, element in pairs(extra and extra(hud) or {}) do
    elements[name] = element
  end
  elements.stacks = view.stackGroup(hud, saved.groupedStacks)
  view.setLook(elements, style.look(saved.appearance(), nil, saved.resourceBars()))
  local window = options.create(root, rig.deps(root, saved, { elements = elements, typed = typed }))
  fake.fire("ContentLayerReady", { component = fake.component() })
  fake.press("Options")
  return elements, saved, window, root
end

-- Edit mode entered from the options window, returning as openOptions does.
local function enterEditMode(extra, data, typed)
  local elements, saved, window, root = openOptions(extra, data, typed)
  fake.press("Edit mode")
  return elements, saved, window, root
end

-- Presses or releases Shift.
local function shift(down)
  fake.fire(down and "KeyDown" or "KeyUp", { gameKey = GameKey.SHIFT })
end

-- A rendered frame, which moves a held drag with the cursor.
local function frame()
  fake.fire("Draw", {})
end

-- A damage meter on root with deps, as saved by default but on, with changes to its settings.
local function meterOn(root, deps, changes)
  local meter = view.meter(root, deps)
  local shown = savedappearance.defaults()
  shown.meter = true
  for key, value in pairs(changes or {}) do
    shown[key] = value
  end
  meter.update(shown, nil, true)
  return meter
end

-- The overlay hit area over element. The damage meter has one of its own there, which takes the wheel.
local function overlayOf(element)
  local box = layout.boxOf(element)
  return fake.find(function(c, d)
    return fake.hasHook(c, "ONRELEASE")
      and not fake.hasHook(c, "ONSCROLLWHEEL")
      and d.width == box.w
      and d.height == box.h
      and d.x == element.layer.x + box.x
      and d.y == element.layer.y + box.y
  end)
end

local function shows(content)
  return fake.find(function(_, d)
    return d.content == content
  end) ~= nil
end

-- Presses the last shown of what reads label. The shared header and the lists are built after every overlay, so theirs
-- are the last ones.
local function pressLast(label)
  local count = 0
  for _, c in ipairs(fake.created) do
    if c.content == label and fake.shown(c) then
      count = count + 1
    end
  end
  fake.press(label, count)
end

-- Starts an anchor pick on an element too short for its own header: hovering it shows the shared header above
-- it, so its Anchor is the last one shown.
local function pickSmall(element)
  local tint = fake.find(function(c, d)
    return fake.hasHook(c, "ONMOUSEOVER") and d.width == element.bounds.w and d.height == element.bounds.h
  end)
  fake.hook(tint, "ONMOUSEOVER")
  pressLast("Anchor")
end

-- The spot at align of side in the open anchor popup.
local function spotAt(side, align)
  local wanted, count = nil, 0
  for _, name in ipairs({ "left", "right", "top", "bottom" }) do
    for _, each in ipairs(layout.ALIGNS[name]) do
      count = count + 1
      wanted = name == side and each == align and count or wanted
    end
  end
  return fake.find(function(c, d)
    wanted = d.width == 28 and d.height == 18 and fake.hasHook(c, "ONCLICK") and wanted - 1 or wanted
    return wanted == 0
  end)
end

-- Clicks the spot at align of side in the open anchor popup, hovering it first as a mouse does.
local function chooseSpot(side, align)
  local spot = spotAt(side, align)
  fake.hook(spot, "ONMOUSEOVER")
  fake.hook(spot, "ONCLICK")
end

-- Clears the anchor of the element whose button reads label, from the popup it opens.
local function removeAnchor(label)
  fake.press(label)
  fake.press("Remove anchor")
end

-- The shown stepper field of the anchor popup's row reading label.
local function field(label)
  local row = fake.find(function(_, d)
    return d.content == label
  end)
  return fake.find(function(c, d)
    return d.maxLength ~= nil and fake.parentOf(c) == fake.parentOf(row) and math.abs(d.y - row.y) <= 2
  end)
end

-- Presses element's overlay with the cursor at 300, 300, holding Shift so the move ignores snapping.
local function grab(element)
  local tint = overlayOf(element)
  fake.mouse.x = 300
  fake.mouse.y = 300
  shift(true)
  fake.hook(tint, "ONCLICK")
  return tint
end

-- The box element shows in on the screen, with the HUD at scale, 1 for nil.
local function boxOf(element, scale)
  local at, b = fake.place(element.layer), layout.boxOf(element)
  scale = scale or 1
  return { x = at.x + b.x * scale, y = at.y + b.y * scale, w = b.w * scale, h = b.h * scale }
end

-- Drags element across by dx from its middle without snapping, with the HUD at scale as boxOf takes it.
local function dragAcross(element, dx, scale)
  local box = boxOf(element, scale)
  local x, y = box.x + box.w // 2, box.y + box.h // 2
  shift(true)
  mouse.drag(x, y, x + dx, y, frame, 50)
  shift(false)
end

-- Clicks element's overlay with Shift held, the cursor wandering 1 px between press and release as a hand's does.
local function shiftClick(element)
  local tint = grab(element)
  frame()
  fake.mouse.x = 301
  frame()
  fake.hook(tint, "ONRELEASE")
  shift(false)
end

-- Ctrl, Shift and clicks element's overlay, which opens the overlap panel listing it first.
local function ctrlShiftClick(element)
  fake.fire("KeyDown", { gameKey = GameKey.CONTROL })
  shiftClick(element)
  fake.fire("KeyUp", { gameKey = GameKey.CONTROL })
end

-- The overlap panel's tick boxes, top to bottom.
local function panelTicks()
  local panel = fake.parentOf(fake.find(function(_, d)
    return d.content == "Displays at the click"
  end))
  local ticks = {}
  for _, c in ipairs(fake.created) do
    if fake.shown(c) and fake.parentOf(c) == panel and fake.hasHook(c, "ONBUTTONPRESSED") then
      ticks[#ticks + 1] = c
    end
  end
  table.sort(ticks, function(a, b)
    return a.y < b.y
  end)
  return ticks
end

describe("edit mode", function()
  before_each(fake.reset)

  it("resets positions only once the dialog is confirmed", function()
    local elements = enterEditMode()
    local layer = elements.player.layer
    local x = layer.x
    local tint = grab(elements.player)
    fake.mouse.x = 350
    frame()
    fake.hook(tint, "ONRELEASE")

    fake.press("Reset positions")
    fake.press("Cancel")
    assert.are.equal(x + 50, layer.x)
    fake.press("Reset positions")
    fake.press("Reset positions", 2)
    -- A new profile has it 2 pixels off the Rotation bar.
    assert.are.equal(x - 2, layer.x)
    assert.is_false(shows("Cancel"))
  end)

  it("names each element's anchor on its button again once a reset brings it back", function()
    enterEditMode()
    removeAnchor("Rotation, left, 0")
    assert.is_false(shows("Rotation, left, 0"))
    fake.press("Reset positions")
    fake.press("Reset positions", 2)
    assert.is_true(shows("Rotation, left, 2"))
  end)

  it("holds a press with a grab over the whole window, then puts it back over the element", function()
    local elements = enterEditMode()
    local tint = grab(elements.player)
    assert.are.same({ 0, 0, 1710, 1041 }, { tint.x, tint.y, tint.width, tint.height })
    fake.hook(tint, "ONRELEASE")
    local b = elements.player.bounds
    assert.are.same({ b.w, b.h }, { tint.width, tint.height })
  end)

  it("covers the window with a held press after the window was resized", function()
    local elements, _, _, root = enterEditMode()
    root:SetSize(2400, 1300)
    local tint = grab(elements.player)
    assert.are.same({ 2400, 1300 }, { tint.width, tint.height })
  end)

  it("unlocks by a click on empty space that a larger window has more of", function()
    local elements, _, window, root = enterEditMode()
    shiftClick(elements.player)
    root:SetSize(2400, 1300)
    window.placeAll()
    fake.hook(
      fake.find(function(c)
        return fake.hasHook(c, "ONCLICK") and c.width == 2400 and c.height == 1300 and not c.hidden
      end),
      "ONCLICK"
    )
    assert.is_false(shows("Player locked"))
  end)

  it("puts a moved element back on Esc", function()
    local elements = enterEditMode()
    local layer = elements.player.layer
    local x = layer.x
    local y = layer.y
    grab(elements.player)
    fake.mouse.x = 350
    frame()
    assert.are.equal(x + 50, layer.x)

    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ x, y }, { layer.x, layer.y })
    fake.writes = 0
    fake.mouse.x = 400
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("resizes an element from the handle in its overlay's corner, saving on release and not on Esc", function()
    local saved = nil
    local elements = enterEditMode(function(root)
      return {
        meter = meterOn(root, {
          resized = function(width, rows)
            saved = { width, rows }
          end,
        }),
      }
    end)
    local bounds = elements.meter.bounds
    local handle = fake.find(function(c, d)
      return fake.hasHook(c, "ONRELEASE") and d.width == 10 and d.height == 10
    end)
    local function dragBy(dx, dy)
      fake.mouse.x, fake.mouse.y = 300, 300
      fake.hook(handle, "ONCLICK")
      fake.mouse.x, fake.mouse.y = 300 + dx, 300 + dy
      frame()
    end
    dragBy(40, 45)
    assert.are.same({ 312, 211, 1710 }, { bounds.w, bounds.h, handle.width })
    local overlay = overlayOf(elements.meter)
    assert.is_truthy(overlay)
    fake.hook(handle, "ONRELEASE")
    assert.are.same({ { 312, 7 }, 10 }, { saved, handle.width })

    saved = nil
    dragBy(40, 45)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ 272, 171 }, { bounds.w, bounds.h })
    assert.is_nil(saved)
    assert.is_truthy(overlayOf(elements.meter))
  end)

  it("moves and resizes by the cursor's distance on a scaled HUD, saving what it is at 100%", function()
    local resized = nil
    local data = { scale = { hud = 150 }, appearance = { frameWidth = 250 } }
    local elements, saved, window = enterEditMode(function(hud)
      return {
        meter = meterOn(hud, {
          resized = function(width)
            resized = width
          end,
        }),
      }
    end, data)
    local major, from = boxOf(elements.major, 1.5), saved.positions().major
    shift(true)
    mouse.drag(major.x + 50, major.y + 20, major.x + 50 - 90, major.y + 20 - 60, frame)
    shift(false)
    local to, now = boxOf(elements.major, 1.5), saved.positions().major
    assert.are.same({ -90, -60 }, { to.x - major.x, to.y - major.y })
    assert.are.same({ -60, -40 }, { now.x - from.x, now.y - from.y })

    saved.setPosition("meter", { x = 100, y = 100, anchorX = 0, anchorY = 0 })
    window.placeAll()
    local meter = boxOf(elements.meter, 1.5)
    local right, foot = meter.x + meter.w, meter.y + meter.h
    mouse.drag(right - 6, foot - 6, right - 6 + 60, foot - 6, frame)
    assert.are.equal(272 + 40, resized)

    -- A popup stays clear of what it opens for, and the tag on an overlay keeps its size.
    local player = boxOf(elements.player, 1.5)
    mouse.drag(player.x + 200, player.y + 50, player.x + 200, player.y + 50, frame)
    local popup = fake.parentOf(fake.find(function(_, d)
      return d.content == "Player to Rotation"
    end))
    local at = fake.place(popup)
    assert.is_false(layout.touches(at.x, at.y, popup.width, popup.height, player, 0))
    assert.are.equal(
      16,
      fake.find(function(_, d)
        return d.content == "Player"
      end).height
    )
  end)

  it("stops a part at the game window's edge with all that hangs from it, dragged or nudged", function()
    local elements, saved = enterEditMode(nil, { scale = { hud = 100 }, appearance = { frameWidth = 250 } })
    local player, rotation = boxOf(elements.player), boxOf(elements.rotation)
    assert.are.equal("rotation", saved.anchors().player.target)
    -- The player frame beside it reaches the edge first.
    dragAcross(elements.rotation, -900)
    local now = boxOf(elements.player)
    assert.are.same({ 0, rotation.x - player.x }, { now.x, boxOf(elements.rotation).x - now.x })
    local place = saved.positions().rotation
    shiftClick(elements.rotation)
    fake.fire("KeyDown", { gameKey = GameKey.H })
    assert.are.same({ place, 0 }, { saved.positions().rotation, boxOf(elements.player).x })
  end)

  it("drags a part as far as its own edge once the window's keeps what hangs from it back", function()
    local elements = enterEditMode(nil, { scale = { hud = 200 } })
    assert.are_not.equal(0, elements.player.heldX)
    for _, by in ipairs({ -100, 200 }) do
      local from = boxOf(elements.major, 2).x
      dragAcross(elements.major, by, 2)
      assert.are.equal(from + by, boxOf(elements.major, 2).x)
    end
  end)

  it("stops the stack bars at the window's edge with what is anchored to follow them", function()
    local elements, saved = openOptions(nil, { scale = { hud = 100 }, appearance = { frameWidth = 250 } })
    elements.stacks.inUse = true
    elements.stacks.reserve(true)
    saved.setAnchor("stacks", nil)
    saved.setPosition("stacks", { x = -300, y = -700, anchorX = 0.5, anchorY = 1 })
    local beside = { target = "stacks", side = "left", align = "center", gap = 5, offset = 0, follow = true }
    saved.setAnchor("utility", beside)
    fake.press("Edit mode")
    dragAcross(elements.stacks, -500)
    local utility = boxOf(elements.utility)
    assert.are.same({ 0, utility.w + 5 }, { utility.x, boxOf(elements.stacks).x })
  end)

  it("saves the gap of a part with a theme's border as it was dropped at the window's edge", function()
    local elements, saved = openOptions(nil, { scale = { hud = 100 }, appearance = { frameWidth = 250 } })
    saved.setTheme("stone")
    view.setLook(elements, style.look(saved.appearance(), nil, saved.resourceBars()))
    fake.press("Edit mode")
    local function gap()
      local player = boxOf(elements.player)
      return boxOf(elements.rotation).x - player.x - player.w
    end
    dragAcross(elements.player, -900)
    local dropped = gap()
    assert.are.equal(0, boxOf(elements.player).x)
    dragAcross(elements.rotation, 60)
    assert.are.equal(dropped, gap())
  end)

  it("moves the damage meter whether it is locked or not", function()
    for _, locked in ipairs({ true, false }) do
      local elements, saved = openOptions(function(root)
        return { meter = meterOn(root, {}, { meterLocked = locked }) }
      end)
      saved.setPosition("meter", { x = 500 - 855, y = 300 - 1041, anchorX = 0.5, anchorY = 1 })
      fake.press("Edit mode")
      shift(true)
      mouse.drag(620, 380, 720, 430, frame, 40)
      assert.are.same({ x = 600, y = 350 }, fake.place(elements.meter.layer))
      assert.are.equal(600 - 855, saved.positions().meter.x)
      fake.reset()
    end
  end)

  it(
    "puts an element back as another mouse button is pressed, on it or on one it is over, and moves neither",
    function()
      -- The meter's overlay is over the bar's.
      for _, ends in ipairs({ { 320, 320, 1000, 650 }, { 1000, 650, 320, 320 } }) do
        fake.reset()
        local elements, saved = openOptions(function(root)
          return { meter = meterOn(root, {}) }
        end)
        local major, meter = elements.major.layer, elements.meter.layer
        saved.setPosition("major", { x = 300, y = 300, anchorX = 0, anchorY = 0 })
        saved.setPosition("meter", { x = 900, y = 600, anchorX = 0, anchorY = 0 })
        fake.press("Edit mode")
        shift(true)
        mouse.pull(ends[1], ends[2], ends[3], ends[4], frame)
        assert.are_not.same({ 300, 300, 900, 600 }, { major.x, major.y, meter.x, meter.y })
        mouse.down()
        assert.are.same({ 300, 300, 900, 600 }, { major.x, major.y, meter.x, meter.y })
        mouse.to(ends[3] + 30, ends[4] + 30)
        frame()
        mouse.up()
        local at = saved.positions()
        assert.are.same({ 300, 300, 900, 600 }, { major.x, major.y, meter.x, meter.y })
        assert.are.same({ 300, 300, 900, 600 }, { at.major.x, at.major.y, at.meter.x, at.meter.y })
      end
    end
  )

  it("moves an element by the cursor's UI distance when the mouse reports physical pixels", function()
    local elements = enterEditMode()
    local layer = elements.player.layer
    local x = layer.x
    local tint = overlayOf(elements.player)
    tint.xyGlobal = { x = 150, y = 150 }
    fake.mouse.x = 300
    fake.mouse.y = 300
    shift(true)
    fake.hook(tint, "ONCLICK")
    fake.mouse.x = 400
    frame()
    assert.are.equal(x + 50, layer.x)
  end)

  it("makes no client writes on an idle logic tick, a move held still or a locked element", function()
    local elements = enterEditMode()
    fake.writes = 0
    frame()
    assert.are.equal(0, fake.writes)
    local tint = grab(elements.player)
    fake.mouse.x = 350
    frame()
    fake.writes = 0
    frame()
    assert.are.equal(0, fake.writes)
    fake.hook(tint, "ONRELEASE")
    shiftClick(elements.major)
    fake.writes = 0
    frame()
    assert.are.equal(0, fake.writes)
  end)

  it("anchors an element to the side and alignment chosen in the pick, flush against it", function()
    local elements, saved = enterEditMode()
    removeAnchor("Rotation, left, 0")
    pressLast("Anchor")
    assert.is_true(shows("Click the element to anchor Player to"))
    fake.hook(overlayOf(elements.rotation), "ONCLICK")
    assert.is_true(shows("Player to Rotation"))
    chooseSpot("left", "top")

    assert.are.same({ target = "rotation", side = "left", align = "top", gap = 0, offset = 0 }, saved.anchors().player)
    local rotation = elements.rotation.layer
    assert.are.same({ rotation.x - 250, rotation.y }, { elements.player.layer.x, elements.player.layer.y })
    assert.is_true(shows("Rotation, left, 0"))
  end)

  it("shows a row that grows from one icon where a hovered spot puts it, anchored by that icon", function()
    local elements = enterEditMode()
    removeAnchor("Rotation, left, 0")
    local player = elements.player
    player.bounds.first = { x = 100, y = 0, w = 30, h = 30 }
    pressLast("Anchor")
    fake.hook(overlayOf(elements.rotation), "ONCLICK")
    fake.hook(spotAt("top", "left"), "ONMOUSEOVER")
    -- Not the outline round where it is now.
    local landing = fake.find(function(_, d)
      return d.rects ~= nil and d.width == player.bounds.w and d.anchorX == 0.5 and d.x ~= player.layer.x
    end)
    local shown = { landing.x, landing.y }
    chooseSpot("top", "left")
    assert.are.same({ player.layer.x, player.layer.y }, shown)
    assert.are.equal(elements.rotation.layer.x - 100, player.layer.x)
  end)

  it("shows an element with a border of the game's where a hovered spot puts it", function()
    local elements, saved, window = enterEditMode()
    saved.setTheme("gilded")
    window.placeAll()
    removeAnchor("Rotation, left, 0")
    local player = elements.player
    pressLast("Anchor")
    fake.hook(overlayOf(elements.rotation), "ONCLICK")
    fake.hook(spotAt("top", "left"), "ONMOUSEOVER")
    local box = player.around
    local landing = fake.find(function(_, d)
      return d.rects ~= nil and d.width == box.w and d.anchorX == 0.5 and d.x ~= player.layer.x + box.x
    end)
    local shown = { landing.x, landing.y }
    chooseSpot("top", "left")
    assert.are.same({ player.layer.x + box.x, player.layer.y + box.y }, shown)
  end)

  -- The box of the open popup titled title, from the window's bottom center.
  local function popupBox(title)
    local layer = fake.parentOf(fake.find(function(_, d)
      return d.content == title
    end))
    return { x = layer.x, y = layer.y, w = layer.width, h = layer.height }
  end

  -- What of the HUD and the toolbar box covers.
  local function covered(elements, box)
    local names = {}
    for name, element in pairs(elements) do
      local r = layout.rect(element.layer, element.bounds)
      if element.inUse ~= false and layout.touches(box.x, box.y, box.w, box.h, r, 0) then
        names[#names + 1] = name
      end
    end
    if box.y < 80 - 1041 or box.x < -855 or box.x + box.w > 855 or box.y + box.h > 0 then
      names[#names + 1] = "toolbar or edge"
    end
    return names
  end

  it("opens each popup as near the click as it goes clear of the HUD, the toolbar and the others", function()
    local elements, _, window = enterEditMode()
    elements.stacks.inUse = true
    elements.souls.show({ count = 1, max = 3, gold = 0 })
    window.placeAll()
    -- The cursor on element's middle.
    local function clickOn(element, press)
      local r = layout.rect(element.layer, element.bounds)
      fake.mouse.x, fake.mouse.y = 855 + r.x + r.w // 2, 1041 + r.y + r.h // 2
      press(element)
      return { x = fake.mouse.x - 855, y = fake.mouse.y - 1041 }
    end
    local function plain(element)
      local tint = overlayOf(element)
      fake.hook(tint, "ONCLICK")
      fake.hook(tint, "ONRELEASE")
    end
    local function still(element)
      shift(true)
      plain(element)
      shift(false)
    end
    local at = clickOn(elements.player, plain)
    local anchor = popupBox("Player to Rotation")
    assert.are.same({}, covered(elements, anchor))
    assert.is_true(math.abs(anchor.x + anchor.w / 2 - at.x) < 200 and at.y - anchor.y - anchor.h < 200)
    clickOn(elements.stacks, still)
    local stacks = popupBox("Stack bars")
    assert.are.same({}, covered(elements, stacks))
    fake.fire("KeyDown", { gameKey = GameKey.CONTROL })
    clickOn(elements.major, still)
    assert.are.same({}, covered(elements, popupBox("Displays at the click")))
  end)

  it("opens a popup beside the cursor when the mouse reports physical pixels", function()
    enterEditMode()
    local button = fake.find(function(c, d)
      return d.height == 16 and fake.hasHook(c, "ONCLICK") and d.width == #"Rotation, left, 0" * 6 + 26
    end)
    button.xyGlobal = { x = 150, y = 150 }
    fake.mouse.x, fake.mouse.y = 300, 300
    fake.hook(button, "ONCLICK")
    local box = popupBox("Player to Rotation")
    assert.are.same({ 150 - 855 - 132, 150 - 1041 - 133 }, { box.x, box.y })
  end)

  it("cancels a pick on Esc and saves nothing", function()
    local elements, saved = enterEditMode()
    pickSmall(elements.major)
    fake.hook(overlayOf(elements.player), "ONCLICK")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_nil(saved.anchors().major)
    assert.is_false(shows("Major to Player"))
    assert.is_false(shows("Click the element to anchor Major to"))
    assert.is_true(shows("Edit mode"))
  end)

  it("shows a small element's Picking label in dark text on its white button", function()
    local elements = enterEditMode()
    pickSmall(elements.major)
    local label = fake.find(function(c, d)
      return d.content == "Picking" and fake.shown(c)
    end)
    assert.are.equal(draw.COLOURS.accentText, label.rgb)
  end)

  it("refuses a target anchored to the picking element and says why", function()
    local elements, saved = enterEditMode()
    pickSmall(elements.major)
    fake.hook(overlayOf(elements.rotation), "ONCLICK")
    assert.is_true(shows("Rotation is anchored to Major"))
    assert.is_false(shows("Major to Rotation"))
    assert.is_nil(saved.anchors().major)
  end)

  it("labels a cooldown bar by its title and gives an added bar not in use no overlay", function()
    local elements, saved = enterEditMode()
    saved.setCooldownBar("utility", "title", "Defensives")
    fake.press("Done")
    fake.press("Edit mode")
    fake.hook(overlayOf(elements.utility), "ONMOUSEOVER")
    assert.is_true(fake.shown(fake.find(function(_, d)
      return d.content == "Defensives"
    end)))
    local custom = fake.find(function(_, d)
      return d.content == "Buff bar 1"
    end)
    assert.is_false(custom ~= nil and fake.shown(custom))
  end)

  it("shows a small element's tag and Anchor button above it from hovering it until another is hovered", function()
    local elements, saved = enterEditMode()
    local combat = fake.find(function(c, d)
      return fake.hasHook(c, "ONRELEASE") and d.width == 36 and d.height == 36
    end)
    assert.is_false(shows("Combat buffs"))

    fake.hook(combat, "ONMOUSEOVER")
    fake.hook(combat, "ONMOUSELEAVE")
    local tag = fake.find(function(_, d)
      return d.content == "Combat buffs"
    end)
    assert.is_not_nil(tag)
    assert.are.equal(tag.parent.y + 18, combat.y)
    removeAnchor("Major, above, 10")
    assert.is_nil(saved.anchors().combatBuffs)

    fake.hook(overlayOf(elements.player), "ONMOUSEOVER")
    assert.is_false(shows("Combat buffs"))
    assert.is_true(shows("Player"))
  end)

  it("shows a new install's unit frame's anchor in the header above it while it is hovered", function()
    local elements, saved = enterEditMode(nil, {})
    assert.are.equal(38, elements.player.bounds.h)
    assert.has_error(function()
      removeAnchor("Rotation, left, 0")
    end)
    fake.hook(overlayOf(elements.player), "ONMOUSEOVER")
    removeAnchor("Rotation, left, 0")
    assert.is_nil(saved.anchors().player)
  end)

  it("removes an anchor from its popup, leaving the element where it is", function()
    local elements, saved = enterEditMode()
    local x = elements.player.layer.x
    local y = elements.player.layer.y
    removeAnchor("Rotation, left, 0")
    assert.is_nil(saved.anchors().player)
    assert.are.same({ x = x, y = y, anchorX = 0.5, anchorY = 1 }, saved.positions().player)
    assert.are.same({ x, y }, { elements.player.layer.x, elements.player.layer.y })
    assert.are.same({ false, false }, { shows("Rotation, left, 0"), shows("Player to Rotation") })
  end)

  -- Clicks element's overlay, the cursor wandering as far as a click may.
  local function click(element)
    local tint = overlayOf(element)
    fake.mouse.x, fake.mouse.y = 300, 300
    fake.hook(tint, "ONCLICK")
    fake.mouse.x = 303
    frame()
    fake.hook(tint, "ONRELEASE")
  end

  it("opens an element's anchor from a click, which moves nothing, until it is clicked again or Esc", function()
    local elements, saved, window = enterEditMode()
    local anchors = saved.anchors()
    local before = { table.unpack({ anchors.player.gap, anchors.player.offset }) }
    click(elements.player)
    assert.is_true(shows("Player to Rotation"))
    assert.are.same(before, { saved.anchors().player.gap, saved.anchors().player.offset })
    click(elements.target)
    assert.are.same({ false, true }, { shows("Player to Rotation"), shows("Target to Rotation") })
    click(elements.target)
    assert.is_false(shows("Target to Rotation"))
    click(elements.target)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ false, true }, { shows("Target to Rotation"), window.editing() })
  end)

  it("changes an anchor's spacing, slide and side in place, with the gap measured on the HUD", function()
    local elements, saved = enterEditMode()
    click(elements.player)
    local x, y = elements.player.layer.x, elements.player.layer.y
    fake.press("+", 2)
    fake.hook(field("Slide"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "-7")
    assert.are.same(
      { target = "rotation", side = "left", align = "center", gap = 1, offset = -7 },
      saved.anchors().player
    )
    assert.are.same({ x - 1, y - 7 }, { elements.player.layer.x, elements.player.layer.y })
    fake.hook(field("Spacing"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "12")
    local function measured()
      return fake.find(function(_, d)
        return d.texts ~= nil and d.texts[1].text == "12 px"
      end) ~= nil
    end
    assert.is_true(measured())
    chooseSpot("top", "left")
    assert.are.same({ target = "rotation", side = "top", align = "left", gap = 12, offset = 0 }, saved.anchors().player)
    assert.is_true(shows("Rotation, above, 12"))
    -- A nudge or drag of the element shows in the popup too.
    fake.hook(field("Spacing"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "0")
    assert.are.same({ "0", "0" }, { field("Spacing").content, field("Slide").content })
    assert.is_false(measured())
  end)

  it("measures the gap of a row that grows over its target from the icon it grows from", function()
    local elements = enterEditMode()
    local player = elements.player
    player.bounds.first = { x = 0, y = 0, w = 30, h = 30 }
    click(player)
    fake.hook(field("Spacing"), "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "60")
    local gauge = fake.find(function(_, d)
      return d.texts ~= nil and d.texts[1].text == "60 px"
    end)
    assert.are.same({ player.layer.x + 30, 60 }, { gauge.x, gauge.width })
    assert.are.equal(elements.rotation.layer.x, gauge.x + gauge.width)
  end)

  it("hands an anchor to another target with its side and spacing, or keeps it when that is cancelled", function()
    local elements, saved = enterEditMode()
    saved.setAnchor("player", { target = "rotation", side = "left", align = "top", gap = 6, offset = 3 })
    click(elements.player)
    fake.press("Change target")
    assert.is_true(shows("Click the element to anchor Player to"))
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.equal("rotation", saved.anchors().player.target)
    click(elements.player)
    fake.press("Change target")
    fake.hook(overlayOf(elements.major), "ONCLICK")
    assert.are.same({ target = "major", side = "left", align = "top", gap = 6, offset = 3 }, saved.anchors().player)
    assert.is_true(shows("Player to Major"))
  end)

  it("moves an open popup clear of its element once a change puts that under it", function()
    local elements, saved = enterEditMode()
    click(elements.player)
    local box = popupBox("Player to Rotation")
    fake.press("+", 2)
    assert.are.same(box, popupBox("Player to Rotation"))
    local middle = box.x + box.w // 2
    local tint = grab(elements.player)
    fake.mouse.x = 300 + middle - elements.player.layer.x
    fake.mouse.y = 300 + box.y + box.h // 2 - elements.player.layer.y
    frame()
    fake.hook(tint, "ONRELEASE")
    shift(false)
    box = popupBox("Player to Rotation")
    local r = layout.rect(elements.player.layer, elements.player.bounds)
    assert.is_false(layout.touches(box.x, box.y, box.w, box.h, r, 0))
    assert.are.equal(tostring(saved.anchors().player.gap), field("Spacing").content)
  end)

  it(
    "keeps an anchor closed up under Adrenaline there as its spacing changes, with the stack bars dragged away",
    function()
      local elements, saved, window = enterEditMode()
      elements.familiarLife.inUse = true
      elements.familiarLife.show({ fill = 0.5, text = "50%" })
      saved.setPosition("stacks", { x = 300, y = -700, anchorX = 0.5, anchorY = 1 })
      saved.setAnchor("stacks", nil)
      window.placeAll()
      local x, y = elements.familiarLife.layer.x, elements.familiarLife.layer.y
      click(elements.familiarLife)
      fake.press("+", 2)
      assert.are.same({ x, y + 1 }, { elements.familiarLife.layer.x, elements.familiarLife.layer.y })
    end
  )

  it("drops a number out of range that the field reports after the popup has closed", function()
    local elements, saved = enterEditMode()
    click(elements.player)
    local spacing = field("Spacing")
    fake.hook(spacing, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, "3000")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    fake.hook(spacing, "ONCONTENTCHANGED", ui.InputFieldActionResult.SUBMIT_ON_FOCUS_LOSS, "3000")
    assert.are.same({ 0, "0" }, { saved.anchors().player.gap, spacing.content })
  end)

  it("puts a dragged element back on Esc and stays in edit mode, with its popup still open", function()
    local elements, saved, window = enterEditMode()
    click(elements.player)
    local x = elements.player.layer.x
    local tint = grab(elements.player)
    fake.mouse.x = 200
    frame()
    assert.are.equal(x - 100, elements.player.layer.x)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    fake.mouse.x = 190
    frame()
    fake.hook(tint, "ONRELEASE")
    assert.are.same({ x, 0 }, { elements.player.layer.x, saved.anchors().player.gap })
    assert.are.same({ true, true }, { shows("Player to Rotation"), window.editing() })
  end)

  it("keeps the popup clear of every part as choosing a first spot makes it taller", function()
    local elements, saved, window = enterEditMode()
    for _, side in ipairs({ "left", "right", "top", "bottom" }) do
      saved.setAnchor("target", nil)
      window.placeAll()
      click(elements.target)
      local at = layout.rect(elements.major.layer, elements.major.bounds)
      fake.mouse.x, fake.mouse.y = 855 + at.x + at.w // 2, 1041 + at.y + at.h // 2
      fake.hook(overlayOf(elements.major), "ONCLICK")
      assert.are.same({}, covered(elements, popupBox("Target to Major")))
      chooseSpot(side, "center")
      assert.are.same({}, covered(elements, popupBox("Target to Major")), side)
      fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    end
  end)

  it("gives a locked element its header back as another's popup closes", function()
    local elements = enterEditMode()
    shiftClick(elements.major)
    click(elements.player)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_true(shows("Major locked"))
  end)

  it("brings an open popup back into a window made smaller", function()
    local elements, _, window, root = enterEditMode()
    click(elements.player)
    root:SetSize(500, 400)
    window.placeAll()
    local box = popupBox("Player to Rotation")
    assert.is_true(box.x >= -250 and box.x + box.w <= 250 and box.y >= -400 and box.y + box.h <= 0)
  end)

  it("opens an anchor beside the button pressed for it, from another's popup", function()
    local elements = enterEditMode()
    local function pressButton()
      fake.mouse.x, fake.mouse.y = 1200, 700
      fake.press("Rotation, right, 0")
      return popupBox("Target to Rotation")
    end
    local wanted = pressButton()
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    click(elements.player)
    assert.are.same(wanted, pressButton())
  end)

  it("closes an element's popup as the overlap panel hides it", function()
    local elements = enterEditMode()
    click(elements.player)
    ctrlShiftClick(elements.player)
    assert.is_true(shows("Player to Rotation"))
    fake.tick(panelTicks()[1])
    assert.is_false(shows("Player to Rotation"))
  end)

  it("ends a pick whose element has gone out of use, and opens the next popup beside its click", function()
    local elements, _, window = enterEditMode()
    click(elements.player)
    local wanted = popupBox("Player to Rotation")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    click(elements.target)
    fake.press("Change target")
    elements.target.inUse = false
    window.placeAll()
    assert.is_false(shows("Click the element to anchor Target to"))
    click(elements.player)
    assert.are.same(wanted, popupBox("Player to Rotation"))
  end)

  it("drags an element's whole chain and saves only the dragged position", function()
    local elements, saved = enterEditMode()
    local before = {}
    for name, element in pairs(elements) do
      before[name] = element.layer.x
    end
    local start = saved.positions().major.x
    local tint = grab(elements.major)
    fake.mouse.x = 350
    frame()
    for name, element in pairs(elements) do
      -- The boss frame stands on its own.
      assert.are.equal(before[name] + (name == "boss" and 0 or 50), element.layer.x, name)
    end
    fake.hook(tint, "ONRELEASE")

    assert.are.equal(start + 50, saved.positions().major.x)
    assert.are.same(savedlayout.DEFAULT_POSITIONS.player, saved.positions().player)
    assert.are.same(BARS.anchors(), saved.anchors())
    assert.is_false(shows("Major locked"))
  end)

  it("saves a dragged anchored element's new gap and offset", function()
    local elements, saved = enterEditMode()
    local tint = grab(elements.player)
    fake.mouse.x = 280
    fake.mouse.y = 310
    frame()
    fake.hook(tint, "ONRELEASE")
    assert.are.same(
      { target = "rotation", side = "left", align = "center", gap = 20, offset = 10 },
      saved.anchors().player
    )
  end)

  it("drops a row that grows from one icon where the cursor leaves it, anchored by that icon", function()
    local elements, saved = enterEditMode()
    local player = elements.player
    player.bounds.first = { x = 100, y = 0, w = 30, h = 30 }
    local x, y = player.layer.x, player.layer.y
    local tint = grab(player)
    fake.mouse.x, fake.mouse.y = 280, 310
    frame()
    fake.hook(tint, "ONRELEASE")
    assert.are.same({ x - 20, y + 10 }, { player.layer.x, player.layer.y })
    assert.are_not.equal(20, saved.anchors().player.gap)
  end)

  it("snaps a drop 1 px from the rotation row's bottom edge flush with it, unless Shift is held", function()
    for _, held in ipairs({ false, true }) do
      fake.reset()
      local elements, saved = enterEditMode()
      removeAnchor("Rotation, left, 0")
      local tint = grab(elements.player)
      shift(held)
      -- Out past a Shift click's slop and back, so a Shift press makes a drag.
      fake.mouse.y = 280
      frame()
      fake.mouse.y = 299
      frame()
      fake.hook(tint, "ONRELEASE")
      local bottom = saved.positions().player.y + elements.player.bounds.h
      assert.are.equal(held and -313 or -312, bottom)
    end
  end)

  it("keeps a dragged element under the cursor when a row's tiles change mid-drag", function()
    local elements, _, window = enterEditMode()
    grab(elements.rotation)
    fake.mouse.x = 350
    frame()
    local x = elements.rotation.layer.x
    elements.rotation.update({ { key = "A", name = "A", initials = "A", ready = true } })
    window.placeAll()
    assert.are.equal(x, elements.rotation.layer.x)
  end)

  it("saves whole-unit positions when the cursor scale is fractional", function()
    local elements, saved = enterEditMode()
    removeAnchor("Rotation, left, 0")
    local tint = overlayOf(elements.player)
    tint.xyGlobal = { x = 149, y = 150 }
    fake.mouse.x = 300
    fake.mouse.y = 300
    shift(true)
    fake.hook(tint, "ONCLICK")
    fake.mouse.x = 401
    frame()
    fake.hook(tint, "ONRELEASE")
    assert.are.equal("integer", math.type(saved.positions().player.x))
  end)

  it("snaps a dragged group's center onto the window's center line before a nearer grid line", function()
    local elements = enterEditMode()
    local tint = overlayOf(elements.major)
    fake.mouse.x = 300
    fake.mouse.y = 300
    fake.hook(tint, "ONCLICK")
    fake.mouse.x = 303
    frame()
    assert.are.equal(-110, elements.major.layer.x)
  end)

  it("draws the grid out from two middle lines, spaced as the player has it, and only as that changes", function()
    local _, saved, window = enterEditMode()
    local canvas = fake.find(function(c)
      return c.rects ~= nil and c.rects[1].h == c.height and #c.rects > 20
    end)
    local w, h = canvas.width, canvas.height
    -- How wide the line x right of the window's middle is, or nil where there is none.
    local function line(x)
      for _, r in ipairs(canvas.rects) do
        if r.h == h and r.x == w // 2 + x then
          return r.w
        end
      end
    end
    assert.are.same({ 2, 1 }, { line(-1), line(16) })
    local across = canvas.rects[#canvas.rects]
    assert.are.same({ 0, h // 2 - 1, w, 2 }, { across.x, across.y, across.w, across.h })
    local clears = canvas.clears
    window.placeAll()
    assert.are.equal(clears, canvas.clears)
    fake.press("+")
    assert.are.equal(20, saved.gridStep())
    assert.is_nil(line(16))
    assert.are.equal(1, line(20))
    fake.press("Snap on")
    assert.is_false(fake.shown(canvas))
  end)

  it("snaps a drag onto the nearest line of a tight grid, counted from the middle of the window", function()
    local elements, saved = enterEditMode()
    removeAnchor("Rotation, left, 0")
    saved.setGridStep(8)
    local tint = grab(elements.player)
    shift(false)
    local layer = elements.player.layer
    local x, y = layer.x, layer.y
    fake.mouse.x, fake.mouse.y = 300 - 241, 300 - 243
    frame()
    -- Its left edge goes 1 px further to a line, and its bottom edge to one of those counted from halfway up.
    local bottom = layer.y + elements.player.bounds.h
    assert.are.same({ -242, -244, 0 }, { layer.x - x, layer.y - y, (bottom + rig.H // 2) % 8 })
    fake.hook(tint, "ONRELEASE")
  end)

  it("builds edit mode on entering it and destroys it with its handlers on leaving", function()
    local _, _, window, root = openOptions()
    fake.press("Done")
    local before = fake.live(root)
    fake.press("Options")
    fake.press("Edit mode")
    assert.is_true(fake.live(root) > before)
    assert.is_not_nil(fake.handlers.KeyDown.runeuiEditModeKeys)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.configuring())
    assert.are.equal(before, fake.live(root))
    assert.is_nil(fake.handlers.KeyDown.runeuiEditModeKeys)
  end)

  it("places the HUD from the saved positions while edit mode is not built, as edit mode places it", function()
    local elements, saved, window = openOptions()
    saved.setPosition("major", { x = 40, y = -300, anchorX = 0.5, anchorY = 1 })
    window.placeAll()
    local layer = elements.major.layer
    assert.are.same({ 40, -300 }, { layer.x, layer.y })
    fake.press("Edit mode")
    assert.are.same({ 40, -300 }, { layer.x, layer.y })
  end)

  -- Shows bar on the HUD with a stack, in use on its own.
  local function use(bar)
    bar.inUse = true
    bar.show({ count = 1, max = 3, gold = 0 })
  end

  it(
    "opens the stack bars panel as the group or a bar out of it is locked, and closes it as either is let go",
    function()
      local elements, saved, window = enterEditMode()
      elements.stacks.inUse = true
      elements.souls.show({ count = 1, max = 3, gold = 0 })
      window.placeAll()
      assert.is_nil(window.stackStyle())
      shiftClick(elements.stacks)
      assert.are.same({ true, true }, { shows("Stack bars locked"), shows("Per style") })
      assert.are.equal("necromancy", window.stackStyle())
      fake.press("Magic")
      assert.are.equal("magic", window.stackStyle())
      fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
      assert.is_nil(window.stackStyle())
      saved.setStackAlone("souls", true)
      use(elements.souls)
      window.placeAll()
      ctrlShiftClick(elements.major)
      shiftClick(elements.souls)
      assert.are.same({ true, false }, { shows("Residual souls locked"), shows("Displays at the click") })
      saved.setStackAlone("souls", false)
      elements.souls.inUse = false
      window.placeAll()
      assert.are.same({ false, true }, { shows("Residual souls locked"), shows("Stack bars locked") })
      ctrlShiftClick(elements.major)
      assert.are.same({ true, false }, { shows("Displays at the click"), shows("Per style") })
    end
  )

  it("puts back a stack bar dragged as a weapon swap takes it off the HUD", function()
    local elements, saved, window = enterEditMode()
    saved.setStackAlone("souls", true)
    use(elements.souls)
    window.placeAll()
    local layer = elements.souls.layer
    local x = layer.x
    grab(elements.souls)
    fake.mouse.x = 400
    frame()
    assert.are.equal(x + 100, layer.x)
    elements.souls.inUse = false
    window.placeAll()
    fake.mouse.x = 500
    frame()
    assert.are.equal(x, layer.x)
  end)

  it("hides the group's bars with its row in the overlap panel, and shows them again on leaving", function()
    local elements, _, window = enterEditMode()
    elements.stacks.inUse = true
    elements.souls.show({ count = 1, max = 3, gold = 0 })
    window.placeAll()
    ctrlShiftClick(elements.stacks)
    fake.tick(panelTicks()[1])
    assert.is_true(elements.souls.layer.hidden)
    fake.press("Done")
    assert.is_false(elements.souls.layer.hidden)
  end)

  it("shows again on leaving a bar hidden with the group that has left it since", function()
    local elements, saved, window = enterEditMode()
    elements.stacks.inUse = true
    elements.souls.show({ count = 1, max = 3, gold = 0 })
    window.placeAll()
    ctrlShiftClick(elements.stacks)
    fake.tick(panelTicks()[1])
    saved.setStackAlone("souls", true)
    fake.press("Done")
    assert.is_false(elements.souls.layer.hidden)
  end)

  it("puts what is anchored under the group from its button there, wherever the group is", function()
    local elements, saved, window = enterEditMode()
    elements.stacks.inUse = true
    elements.souls.show({ count = 1, max = 3, gold = 0 })
    saved.setPosition("stacks", { x = -500, y = -600, anchorX = 0.5, anchorY = 1 })
    saved.setAnchor("stacks", nil)
    window.placeAll()
    removeAnchor("Rotation, left, 0")
    pressLast("Anchor")
    fake.hook(overlayOf(elements.stacks), "ONCLICK")
    chooseSpot("bottom", "left")
    local under = { elements.stacks.layer.x, elements.stacks.layer.y + elements.stacks.bounds.h }
    assert.are.same(under, { elements.player.layer.x, elements.player.layer.y })
  end)

  -- Hovers element, which shows the shared header over it.
  local function hover(element)
    fake.hook(overlayOf(element), "ONMOUSEOVER")
  end

  -- Has element follow choice from the list on its Width button, which reads now.
  local function follow(element, now, choice)
    hover(element)
    fake.press("Width: " .. now)
    pressLast(choice)
  end

  it("has a part follow another's width from the list on its Width button, and go back to its own", function()
    local elements, saved = enterEditMode()
    local player, own = elements.player, elements.player.bounds.w
    follow(player, "Off", "Rotation")
    assert.are.same({ "rotation", elements.rotation.bounds.w }, { saved.matchOf("player"), player.bounds.w })
    assert.is_true(shows("Width: Rotation"))
    follow(player, "Rotation", "Off")
    assert.are.same({ false, own }, { saved.matchOf("player"), player.bounds.w })
    follow(elements.rotation, "Off", "Player")
    assert.are.same({ own, own }, { elements.rotation.bounds.w, player.bounds.w })
  end)

  it("lists the parts that are on for a width to follow, and none whose width comes from it", function()
    local elements, saved = enterEditMode()
    saved.setMatch("target", "player")
    hover(elements.player)
    fake.press("Width: Off")
    local function listed(label)
      local count = 0
      for _, c in ipairs(fake.created) do
        count = count + (c.content == label and fake.shown(c) and 1 or 0)
      end
      return count
    end
    -- Each part on the HUD has its name on its overlay as well.
    assert.are.same({ 2, 1, 0 }, { listed("Rotation"), listed("Target"), listed("Residual souls") })
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.same({ 1, true }, { listed("Rotation"), shows("Done") })
  end)

  it("gives every bar of the stack bars group what the group's list picks, and says when they differ", function()
    local elements, saved, window = enterEditMode()
    elements.stacks.inUse = true
    elements.souls.show({ count = 1, max = 3, gold = 0 })
    saved.setMatch("souls", false)
    window.placeAll()
    follow(elements.stacks, "Mixed", "Rotation")
    assert.are.same({ "rotation", "rotation" }, { saved.matchOf("souls"), saved.matchOf("corruption") })
    assert.are.equal(elements.rotation.bounds.w, elements.souls.bounds.w)
  end)

  it("has a part go on following the same width as its anchor is cleared", function()
    local elements, saved, window = enterEditMode()
    saved.setMatch("player", "anchor")
    window.placeAll()
    local wide = elements.rotation.bounds.w
    assert.are.equal(wide, elements.player.bounds.w)
    removeAnchor("Rotation, left, 0")
    assert.are.same({ "rotation", wide }, { saved.matchOf("player"), elements.player.bounds.w })
    elements.stacks.inUse = true
    window.placeAll()
    shiftClick(elements.stacks)
    removeAnchor("Adrenaline, below, 2")
    assert.are.same({ "resource", "resource" }, { saved.matchOf("souls"), saved.matchOf("corruption") })
  end)

  it("names the group for the style in hand where each has its own place, and says when it has no bars", function()
    local elements, saved, window = enterEditMode()
    elements.stacks.inUse = true
    elements.stacks.reserve(true)
    saved.useStackStyle("magic")
    window.placeAll()
    shiftClick(elements.stacks)
    assert.is_true(shows("Stack bars, empty locked"))
    fake.press("Per style")
    assert.is_true(shows("Magic bars, empty locked"))
  end)

  it("puts each overlay over its element on entering, where an anchor places it over a saved position", function()
    local elements, saved = openOptions()
    saved.setPosition("player", { x = 500, y = -100, anchorX = 0.5, anchorY = 1 })
    fake.press("Edit mode")
    local layer = elements.player.layer
    local overlay = overlayOf(elements.player)
    assert.are.same({ layer.x, layer.y }, { overlay.x, overlay.y })
  end)

  it("outlines the bars in use again as one is deleted or added while it is open", function()
    local elements, saved, window, root = enterEditMode()
    elements.custom1.destroy()
    elements.custom1 = nil
    saved.deleteCooldownBar("custom1")
    window.placeAll()
    assert.is_true(window.editing())
    local name = saved.addCooldownBar()
    elements[name] = group(root, view.tooltip(root), "major")
    window.placeAll()
    assert.is_not_nil(overlayOf(elements[name]))
    fake.press("Done")
    assert.is_false(window.editing())
  end)

  it(
    "outlines an added buff row once it is on the HUD, labelled by its title, and saves where it is dropped",
    function()
      local elements, saved, window, root = enterEditMode()
      local name = saved.addBuffRow()
      saved.setBuffRow(name, "title", "Defensives up")
      saved.setInBuffRow(name, 14228, true)
      local def = { name = name, align = "left", kind = "Buff", added = saved.addedBuffRow(name) }
      elements[name] = view.buffRow(root, def, view.tooltip(root), function() end)
      window.placeAll()
      local overlay = overlayOf(elements[name])
      assert.is_not_nil(overlay)
      fake.hook(overlay, "ONMOUSEOVER")
      assert.is_true(fake.shown(fake.find(function(_, d)
        return d.content == "Defensives up"
      end)))
      local before = saved.positions()[name]
      local tint = grab(elements[name])
      fake.mouse.x, fake.mouse.y = 340, 320
      frame()
      fake.hook(tint, "ONRELEASE")
      assert.are.same({ before.x + 40, before.y + 20 }, { saved.positions()[name].x, saved.positions()[name].y })
    end
  )

  it("gathers the displays touching or within the gap of each other, from the one clicked", function()
    local rects = {
      { name = "a", x = 0, y = 0, w = 10, h = 10 },
      { name = "far", x = 100, y = 0, w = 10, h = 10 },
      { name = "b", x = 15, y = 0, w = 10, h = 10 },
      { name = "c", x = 20, y = 5, w = 30, h = 4 },
    }
    assert.are.same({ "a", "b", "c" }, overlappanel.cluster(rects, "a", 8))
  end)

  it("lists the displays a Ctrl and Shift click lands among, to hide each until edit mode closes", function()
    local elements = enterEditMode()
    ctrlShiftClick(elements.major)
    assert.are.same({ true, false }, { shows("Displays at the click"), shows("Major locked") })
    local function concealed()
      return elements.major.layer.hidden == true
    end
    local grip = overlayOf(elements.major)
    fake.tick(panelTicks()[1])
    assert.are.same(
      { true, false, true, false },
      { shows("Major, hidden"), shows("Major"), concealed(), fake.shown(grip) }
    )
    fake.press("Select all")
    assert.are.same({ false, false }, { shows("Major, hidden"), concealed() })
    local listed = panelTicks()
    fake.press("Deselect all")
    for i, check in ipairs(listed) do
      assert.are.same({ i, false }, { i, check.value })
    end
    assert.are.same({ true, true }, { shows("Major, hidden"), concealed() })
    fake.press("Select all")
    fake.tick(panelTicks()[1])
    fake.press("Done")
    assert.is_false(concealed())
  end)

  it("takes no press on the damage meter while the overlap panel hides it", function()
    local presses = 0
    local function count()
      presses = presses + 1
    end
    local _, saved = openOptions(function(root)
      local drags = { start = count, by = count, finish = count, cancel = count }
      return { meter = meterOn(root, { move = drags, moved = count, resized = count }, { meterLocked = false }) }
    end)
    saved.setPosition("meter", { x = 500, y = 300, anchorX = 0, anchorY = 0 })
    fake.press("Edit mode")
    fake.fire("KeyDown", { gameKey = GameKey.CONTROL })
    shift(true)
    mouse.drag(620, 380, 620, 380, frame)
    shift(false)
    fake.fire("KeyUp", { gameKey = GameKey.CONTROL })
    fake.tick(panelTicks()[1])
    -- The middle of the meter, then the corner that sizes it.
    mouse.drag(620, 380, 720, 430, frame, 40)
    mouse.drag(768, 467, 860, 520, frame, 40)
    assert.are.equal(0, presses)
    -- The options open again, and close.
    fake.press("Done")
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    mouse.drag(620, 380, 720, 430, frame, 40)
    assert.is_true(presses > 0)
  end)

  it("outlines a hidden display under every overlay and tag", function()
    local elements = enterEditMode()
    ctrlShiftClick(elements.major)
    fake.tick(panelTicks()[1])
    local at, b = elements.major.layer, elements.major.bounds
    -- The player's overlay is the first built.
    local firstOverlay = overlayOf(elements.player)
    local outline, overlay
    for i, c in ipairs(fake.created) do
      local first = c.rects and c.rects[1]
      if fake.shown(c) and first and first.x == 1710 // 2 + at.x + b.x and first.y == 1041 + at.y + b.y then
        outline = i
      elseif c == firstOverlay then
        overlay = i
      end
    end
    assert.is_true(outline < overlay)
  end)

  it("shows every hidden display again as Esc closes the overlap panel, staying in edit mode", function()
    local elements, _, window = enterEditMode()
    local function hidden()
      local names = {}
      for name, element in pairs(elements) do
        names[name] = element.layer.hidden or nil
      end
      return names
    end
    local before = hidden()
    ctrlShiftClick(elements.major)
    fake.tick(panelTicks()[1])
    fake.tick(panelTicks()[2])
    assert.are_not.same(before, hidden())
    local function clears()
      local n = 0
      for _, c in ipairs(fake.created) do
        n = n + (c.clears or 0)
      end
      return n
    end
    local drawn = clears()
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.are.equal(drawn, clears())
    assert.are.same({ false, true }, { shows("Displays at the click"), window.editing() })
    assert.are.same(before, hidden())
  end)

  it("drops a small display's floating tag as it is hidden", function()
    local elements = enterEditMode()
    fake.hook(overlayOf(elements.combatBuffs), "ONMOUSEOVER")
    assert.is_true(shows("Combat buffs"))
    ctrlShiftClick(elements.combatBuffs)
    fake.tick(panelTicks()[1])
    assert.are.same({ true, false }, { shows("Combat buffs, hidden"), shows("Combat buffs") })
  end)

  it("leaves edit mode cleanly once a hidden bar is deleted", function()
    local elements, saved, window, root = enterEditMode()
    local name = saved.addCooldownBar()
    elements[name] = group(root, view.tooltip(root), "major")
    window.placeAll()
    ctrlShiftClick(elements[name])
    fake.tick(panelTicks()[1])
    assert.is_true(elements[name].layer.hidden)
    elements[name].destroy()
    elements[name] = nil
    saved.deleteCooldownBar(name)
    window.placeAll()
    fake.press("Done")
    assert.are.same({ false, false }, { window.editing(), shows("Displays at the click") })
  end)

  it("lets go of a bar deleted while it is held, with the displays it overlaps listed, and leaves cleanly", function()
    local elements, saved, window, root = enterEditMode()
    local name = saved.addCooldownBar()
    elements[name] = group(root, view.tooltip(root), "major")
    window.placeAll()
    ctrlShiftClick(elements[name])
    grab(elements[name])
    fake.mouse.x = 340
    frame()
    elements[name].destroy()
    elements[name] = nil
    saved.deleteCooldownBar(name)
    window.placeAll()
    fake.press("Done")
    assert.are.same({ false, false }, { window.editing(), shows("Displays at the click") })
  end)

  it("puts back a row held in the stack bars panel as edit mode is built again", function()
    local elements, saved, window = openOptions(nil, {})
    elements.stacks.inUse = true
    fake.press("Edit mode")
    shiftClick(elements.stacks)
    local order = saved.stackOrder()
    rig.holdRow("Necrosis", -24)
    assert.are_not.same(order, saved.stackOrder())
    elements.custom1.destroy()
    elements.custom1 = nil
    saved.deleteCooldownBar("custom1")
    window.placeAll()
    assert.are.same({ order, true }, { saved.stackOrder(), window.editing() })
    fake.press("Done")
    assert.is_false(window.editing())
  end)

  it("locks onto an element from a Shift click, which moves nothing, keeping its header over it", function()
    local elements, saved = enterEditMode()
    local x = elements.major.layer.x
    shiftClick(elements.major)
    assert.are.same(BARS.positions(), saved.positions())
    assert.are.equal(x, elements.major.layer.x)
    assert.is_true(shows("Major locked"))

    fake.hook(overlayOf(elements.player), "ONMOUSEOVER")
    assert.is_true(shows("Major locked"))
    pressLast("Anchor")
    assert.is_true(shows("Click the element to anchor Major to"))
  end)

  it("outlines the locked element in white over every other overlay until it is unlocked", function()
    local elements = enterEditMode()
    local function onTop()
      local lastOverlay, edge = 0, 0
      for i, c in ipairs(fake.created) do
        if fake.hasHook(c, "ONRELEASE") then
          lastOverlay = i
        elseif fake.shown(c) and c.rgb == 0xffffff and c.width == elements.major.bounds.w and c.height == 2 then
          edge = i
        end
      end
      return edge > lastOverlay
    end
    assert.is_false(onTop())
    shiftClick(elements.major)
    assert.is_true(onTop())
    shiftClick(elements.major)
    assert.is_false(onTop())
  end)

  it(
    "nudges the locked element 1 px per H, J, K or L press and repeat, saving it and moving what hangs from it",
    function()
      local elements, saved = enterEditMode()
      local major = saved.positions().major
      local rotationX = elements.rotation.layer.x
      fake.fire("KeyDown", { gameKey = GameKey.L })
      assert.are.same(major, saved.positions().major)

      shiftClick(elements.major)
      fake.fire("KeyDown", { gameKey = GameKey.L })
      fake.fire("KeyDown", { gameKey = GameKey.L, isRepeat = true })
      fake.fire("KeyDown", { gameKey = GameKey.K })
      assert.are.same({ major.x + 2, major.y - 1 }, { saved.positions().major.x, saved.positions().major.y })
      assert.are.equal(rotationX + 2, elements.rotation.layer.x)
      assert.is_true(shows("Major locked"))
    end
  )

  it("nudges nothing while chat holds typed text, and drops Shift when the window loses focus", function()
    local typed = 0
    local elements, saved = enterEditMode(nil, nil, function()
      return typed
    end)
    local major = saved.positions().major
    shiftClick(elements.major)
    typed = 3
    fake.fire("KeyDown", { gameKey = GameKey.L })
    assert.are.same(major, saved.positions().major)
    typed = 0
    fake.fire("KeyDown", { gameKey = GameKey.L })
    assert.are.equal(major.x + 1, saved.positions().major.x)
    -- Shift's release went to another window: a still click after it is a plain click, which locks nothing.
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    shift(true)
    fake.fire("WindowFocusChanged", { hasFocus = false })
    local tint = overlayOf(elements.rotation)
    fake.hook(tint, "ONCLICK")
    frame()
    fake.hook(tint, "ONRELEASE")
    assert.is_false(shows("Rotation locked"))
  end)

  it("nudges a locked anchored element by saving its new gap and offset", function()
    local elements, saved = enterEditMode()
    shiftClick(elements.player)
    fake.fire("KeyDown", { gameKey = GameKey.H })
    fake.fire("KeyDown", { gameKey = GameKey.J })
    assert.are.same(
      { target = "rotation", side = "left", align = "center", gap = 1, offset = 1 },
      saved.anchors().player
    )
  end)

  it("moves a bar by what it is nudged or dragged, in and out of the border it shares", function()
    local MOVES = { { 0, 40 }, { -5, 0 }, { 0, -31 }, { 5, 6 }, { 0, -52 } }
    for _, name in ipairs({ "resource", "globalbar", "castbar" }) do
      fake.reset()
      local elements, saved, window = enterEditMode()
      saved.setTheme("gilded")
      window.placeAll()
      local layer = elements[name].layer
      local function moves(across, down, move)
        local x, y = layer.x, layer.y
        move()
        assert.are.same({ x + across, y + down }, { layer.x, layer.y }, name)
      end
      shiftClick(elements[name])
      for _, each in ipairs({ { GameKey.J, 0, 1, 36 }, { GameKey.K, 0, -1, 40 }, { GameKey.L, 1, 0, 5 } }) do
        for _ = 1, each[4] do
          moves(each[2], each[3], function()
            fake.fire("KeyDown", { gameKey = each[1] })
          end)
        end
      end
      fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
      for _, by in ipairs(MOVES) do
        local tint = grab(elements[name])
        moves(by[1], by[2], function()
          fake.mouse.x, fake.mouse.y = 300 + by[1], 300 + by[2]
          frame()
          -- As on a tick where a part's size changes meanwhile.
          window.placeAll()
        end)
        moves(0, 0, function()
          fake.hook(tint, "ONRELEASE")
        end)
      end
    end
  end)

  it("nudges an element hanging from a bar turned off, or an empty buff group, by 1 and back", function()
    local elements, saved = openOptions()
    local addedBuffRow = saved.addBuffRow()
    saved.setAnchor("utility", { target = addedBuffRow, side = "bottom", align = "center", gap = 0, offset = 0 })
    fake.press("Edit mode")
    -- The cast bar hangs from Familiar points, which is turned off.
    local castbar = saved.anchors().castbar
    shiftClick(elements.castbar)
    fake.fire("KeyDown", { gameKey = GameKey.L })
    fake.fire("KeyDown", { gameKey = GameKey.H })
    assert.are.same(castbar, saved.anchors().castbar)
    shiftClick(elements.castbar)
    shiftClick(elements.utility)
    fake.fire("KeyDown", { gameKey = GameKey.L })
    assert.are.same({ addedBuffRow, 0, 1 }, {
      saved.anchors().utility.target,
      saved.anchors().utility.gap,
      saved.anchors().utility.offset,
    })
  end)

  it("unlocks on a Shift click on the element again, a click on empty space or Esc, before Esc leaves", function()
    local elements, _, window = enterEditMode()
    shiftClick(elements.major)
    shiftClick(elements.major)
    assert.is_false(shows("Major locked"))

    shiftClick(elements.major)
    local empty = fake.find(function(c, d)
      return fake.hasHook(c, "ONCLICK") and not fake.hasHook(c, "ONRELEASE") and d.width == 1710 and d.height == 1041
    end)
    fake.hook(empty, "ONCLICK")
    assert.is_false(shows("Major locked"))
    assert.is_false(fake.shown(empty))

    shiftClick(elements.major)
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(shows("Major locked"))
    assert.is_true(window.editing())
    fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
    assert.is_false(window.editing())
  end)

  it("shows nothing of Cancel but while picking, and then nothing of the buttons under it", function()
    local elements = enterEditMode()
    local layer = fake.parentOf(fake.find(function(_, d)
      return d.content == "Cancel" or d.content == "Done"
    end))
    -- What of the toolbar shows from x across, by its place and size.
    local function from(x)
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.parentOf(c) == layer and fake.shown(c) and c.x >= x then
          out[#out + 1] = (c.content or "box") .. " " .. c.x
        end
      end
      return out
    end
    local buttons = { "box 720", "box 721", "Tour 720", "box 574", "Reset positions 574", "box 701", "Done 701" }
    assert.are.same(buttons, from(540))
    pickSmall(elements.major)
    assert.are.same({ "box 689", "Cancel 689" }, from(540))
    fake.press("Cancel")
    assert.are.same(buttons, from(540))
  end)

  it("shows a one line hint under the toolbar, hidden while picking", function()
    local elements = enterEditMode()
    local hint = "Drag to move. Click to anchor. Shift click: H J K L nudges or stack bars. Ctrl Shift click: overlaps."
    assert.is_true(shows(hint))
    pickSmall(elements.major)
    assert.is_false(shows(hint))
  end)
end)
