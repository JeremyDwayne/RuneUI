-- src/game reads the client's ids at load, before the fake client puts names in their place.
local actionbars = require("src/game/actionbars")
local colour = require("src/lib/colour")
local gameribbon = require("src/game/gameribbon")
require("src/data/windowframes")
require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local savedappearance = require("src/settings/savedappearance")
local savedwindows = require("src/settings/savedwindows")
local style = require("src/settings/style")
local windowtrim = require("src/ui/windowtrim")

-- The game's interfaces as the client builds them for nine windows from src/data/windowframes. Two are open: the
-- backpack, with sprites under its background :104, border :108 and tab strip :110 plus a label under the border, and
-- its tabs :111, a selected and an unselected tab's background with an icon between them, and the main action bar's
-- window, whose frame is other sprites. show(window) opens the rest: the loot window, which open() shows too, the
-- Metrics window, the Minigame one, Combat options, the minimap, the ribbon, and the Slayer counter, whose frame is in
-- an interface of its own, its statics counted from OWN. Every write and component lookup counts. A rectangle built on
-- a static or on a window joins its children until it is destroyed. Building one on a window's tabs raises, since the
-- game takes whatever is there for part of a tab, which leaves its tabs unable to switch.
-- The screen place of every window is stub.at. Its tabs start 2 across and 3 down from it, are 160 wide and scrolled
-- by stub.scrolled.
-- A border's line over what the window holds is one sprite with tabs and another without, and an action bar's frame
-- has no title bar over it. lock() replaces every child of a frame's statics with a new sprite in the game's look, as
-- locking the interface does, which takes the title bar off the rest.
local OWN = (1639 - 1477) << 16
local FRAMES = {
  { window = 103, background = 104, border = 108, strip = 110, tabs = 111 },
  { window = 634, background = 635, border = 637 },
  { window = 69, background = 70, border = 71, skin = "bar" },
  { window = 343, background = 344, border = 348, strip = 349, tabs = 350 },
  { window = 290, background = 291, border = 294, strip = 295, tabs = 297 },
  { window = 556, background = 557, border = 561, strip = 563, tabs = 564 },
  { window = 94, background = 95, border = 100 },
  { window = 63, background = 64, border = 65, skin = "small" },
  { window = OWN + 5, background = OWN + 7, border = OWN + 9, skin = "small" },
}
-- Each static's sprites as { sprite, y, x } each, x 0 when nil.
local SPRITES = {
  background = { { 18035, 28 }, { 18026, 0 }, { 18026, 0 } },
  border = { { 18002, 0 }, { 18025, 12 }, { 18032, 16 } },
  tabbedBorder = { { 18002, 0 }, { 20456, 12 }, { 18032, 44 } },
  bareBorder = { { -1, 0 }, { 18025, 0 }, { 18032, 4 } },
  bareTabbedBorder = { { -1, 0 }, { 20456, 0 }, { 18032, 32 } },
  strip = { { 18027, 0 }, { 18028, 0 }, { 18038, 24 } },
  tabs = {
    { id.Sprite.RS3_CHILD_TAB_SELECTED, 6, 4 },
    { 18772, 9, 14 },
    { id.Sprite.RS3_CHILD_TAB_UNSELECTED, 6, 48 },
  },
}
-- The sprites of an action bar's frame and of a small window's, which have no title bar.
local SKINS = {
  bar = { background = { { 18198, 0 } }, border = { { 32993, 0 }, { 32991, 2 }, { 32994, 0 } } },
  small = { background = { { 18198, 0 } }, border = { { 18196, 0 }, { 18194, 4 }, { 18197, 0 } } },
}

local function loadWindows()
  local stub = { writes = 0, lookups = 0, statics = {}, windows = {}, at = { x = 300.4, y = 200.4 }, scrolled = 0 }
  local function proxy(data)
    return setmetatable({}, {
      __index = function(_, key)
        if key == "xyGlobal" then
          return { x = stub.at.x + 2 + data.x - stub.scrolled, y = stub.at.y + 3 + data.y }
        end
        return data[key]
      end,
      __newindex = function(_, key, value)
        stub.writes = stub.writes + 1
        data[key] = value
      end,
    })
  end
  local function children(part, frame, locked)
    local list, set = {}, part
    if part == "border" then
      set = (frame.strip and "tabbedBorder") or "border"
      if locked then
        set = (frame.strip and "bareTabbedBorder") or "bareBorder"
      end
    end
    for i, sprite in ipairs(frame.skin and SKINS[frame.skin][part] or SPRITES[set]) do
      list[i] = proxy({
        categoryID = 0,
        dynamicID = i - 1,
        spriteID = sprite[1],
        rgb = 0xffffff,
        alpha = 1,
        y = sprite[2],
        x = sprite[3] or 0,
        width = 44,
        height = 28,
        position = { x = 0, y = sprite[2], xParentPc = 0, yParentPc = 0, xSelfPc = 0, ySelfPc = 0 },
        size = { width = 0, height = -sprite[2], widthParentPc = 1, heightParentPc = 1 },
      })
    end
    if part == "border" then
      list[#list + 1] = proxy({ categoryID = 0, dynamicID = 3, rgb = 0xffffff })
    end
    return list
  end
  function stub.lock()
    for _, data in pairs(stub.statics) do
      data.children = children(data.part, data.frame, true)
    end
  end
  -- Gives the frame of window new sprites in the game's look, as the game does when it loads the window.
  function stub.rebuild(window)
    for _, data in pairs(stub.statics) do
      if data.frame.window == window then
        data.children = children(data.part, data.frame)
      end
    end
  end
  -- Leaves window on its own, with no tab but its own, which the game keeps though it does not show it.
  function stub.undock(window)
    for _, data in pairs(stub.statics) do
      if data.frame.window == window and data.part == "tabs" then
        data.children = { data.children[1], data.children[2] }
      end
    end
  end
  -- Builds the tabs of window and their strip anew, the first tab x further along, as docking another window with it
  -- does, which leaves the rest of the frame alone.
  function stub.dock(window, x)
    for _, data in pairs(stub.statics) do
      if data.frame.window == window and (data.part == "strip" or data.part == "tabs") then
        data.children = children(data.part, data.frame)
        data.children[1].x = data.children[1].x + x
      end
    end
  end
  for _, frame in ipairs(FRAMES) do
    local open = frame.window == 103 or frame.window == 69
    stub.windows[frame.window] = { visibleGlobal = open, children = {}, xyGlobal = stub.at }
    stub.windows[frame.window].interfaceID = 1477 + (frame.window >> 16)
    stub.windows[frame.window].parent = { interfaceID = 1477 }
    for part in pairs(SPRITES) do
      if frame[part] ~= nil then
        local data = { part = part, frame = frame, children = children(part, frame), width = 160 }
        data.xyGlobal = { x = stub.at.x + 2, y = stub.at.y + 3 }
        function data.IterateDynamicComponents(_, fn)
          for _, child in ipairs(data.children) do
            fn(child)
          end
        end
        stub.statics[frame[part]] = data
      end
    end
  end
  function stub.show(window)
    stub.windows[window].visibleGlobal = true
  end
  function stub.open()
    stub.show(634)
  end
  -- Every child's field, rgb unless given, under staticID, in order, without the rectangles.
  function stub.rgbs(staticID, field)
    local out = {}
    for _, child in ipairs(stub.statics[staticID].children) do
      if child.fill == nil then
        out[#out + 1] = child[field or "rgb"]
      end
    end
    return out
  end
  -- The rectangles drawn on staticID, a static or a window, in order, each one's fields.
  function stub.drawn(staticID, ...)
    local out = {}
    for _, child in ipairs((stub.statics[staticID] or stub.windows[staticID]).children) do
      if child.fill ~= nil then
        local row = {}
        for i, field in ipairs({ ... }) do
          row[i] = child[field]
        end
        out[#out + 1] = row
      end
    end
    return out
  end
  _G.ui = {
    Rectangle = {
      new = function(static)
        assert(static.part ~= "tabs", "the game counts what is on a window's tabs")
        local data = { categoryID = 0, dynamicID = 0 }
        for _, child in ipairs(static.children) do
          data.dynamicID = math.max(data.dynamicID, child.dynamicID + 1)
        end
        function data.SetPos(_, ...)
          stub.writes = stub.writes + 1
          data.pos = { ... }
        end
        function data.SetSize(_, ...)
          stub.writes = stub.writes + 1
          data.box = { ... }
        end
        local c = proxy(data)
        function data.Destroy()
          for i, child in ipairs(static.children) do
            if child == c then
              table.remove(static.children, i)
              return
            end
          end
          error("the game destroyed it")
        end
        table.insert(static.children, c)
        return c
      end,
    },
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, _, dynamicID)
        stub.lookups = stub.lookups + 1
        -- A plugin layer, looked up by its combined id alone.
        if staticID == nil then
          return nil
        end
        staticID = (interfaceID - 1477 << 16) + staticID
        local data = stub.statics[staticID] or stub.windows[staticID]
        if data and dynamicID ~= nil then
          for _, child in ipairs(data.children) do
            if child.dynamicID == dynamicID then
              return child
            end
          end
          return nil
        end
        return data
      end,
    },
  }
  package.loaded["src/game/windowskin"] = nil
  local windowskin = require("src/game/windowskin")
  windowskin.drawWith(windowtrim)
  return stub, windowskin
end

-- The default appearance restyling the game's windows, with changes made to it.
local function look(changes)
  local appearance = savedappearance.defaults()
  appearance.restyleWindows = true
  appearance.windowFrameBrightness, appearance.windowBackgroundBrightness = 100, 30
  for field, value in pairs(changes or {}) do
    appearance[field] = value
  end
  return appearance
end

local GAME = look({ windowFrameColour = "game", windowBackgroundColour = "game" })
local BLUE, GREY, WHITE = 0x3a8dde, 0x404040, 0xffffff
-- A coloured frame's and a coloured background's sprites.
local FRAME, BACK = 0x606060, 0x808080
local SKIN = look({ windowFrameColour = "blue", windowBackgroundColour = GREY })

-- The windows with a style of their own as the settings give them, from windows, { [name] = what each sets }.
local function ownStyles(windows)
  return savedwindows.load(fakeStore({ windows = windows })).windowStyles()
end

-- The rgb of a coloured edge's middle line.
local function middle(rgb)
  return colour.mix(0, rgb, 0.8)
end

describe("windowskin", function()
  it("darkens an open window's own sprites, leaving labels, tabs and closed windows alone", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    assert.are.same({ BACK, BACK, BACK }, stub.rgbs(104))
    assert.are.same({ FRAME, FRAME, FRAME, WHITE }, stub.rgbs(108))
    assert.are.same({ FRAME, FRAME, FRAME }, stub.rgbs(110))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(111))
    assert.are.same({ WHITE, WHITE, WHITE, WHITE }, stub.rgbs(637))
    assert.are.same({}, stub.drawn(637))
    stub.windows[343].visibleGlobal = true
    windowskin.apply(SKIN)
    assert.are.same({ FRAME, FRAME, FRAME, WHITE }, stub.rgbs(348))
  end)

  it("draws the colour along the edges the game draws, and over the background behind the content", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    local dim = middle(BLUE)
    -- Down both sides of the window, across its top, under its title bar and across its bottom.
    assert.are.same({
      { BLUE, true, { 1, 1 }, { 1, -2, 0, 1 } },
      { BLUE, true, { -1, 1, 1, 0, 1, 0 }, { 1, -2, 0, 1 } },
      { BLUE, true, { 1, 1 }, { -2, 1, 1, 0 } },
      { BLUE, true, { 1, 13 }, { -2, 1, 1, 0 } },
      { BLUE, true, { 1, -1, 0, 1, 0, 1 }, { -2, 1, 1, 0 } },
      { dim, true, { 2, 2 }, { 1, -4, 0, 1 } },
      { dim, true, { -2, 2, 1, 0, 1, 0 }, { 1, -4, 0, 1 } },
      { dim, true, { 2, 2 }, { -4, 1, 1, 0 } },
      { dim, true, { 2, 14 }, { -4, 1, 1, 0 } },
      { dim, true, { 2, -2, 0, 1, 0, 1 }, { -4, 1, 1, 0 } },
    }, stub.drawn(108, "rgb", "fill", "pos", "box"))
    -- Down both sides of the tab strip, and across it under the tabs.
    assert.are.same({
      { BLUE, { 1, 0 }, { 1, 0, 0, 1 } },
      { BLUE, { -1, 0, 1, 0, 1, 0 }, { 1, 0, 0, 1 } },
      { BLUE, { 1, 25 }, { -2, 1, 1, 0 } },
    }, { table.unpack(stub.drawn(110, "rgb", "pos", "box"), 1, 3) })
    assert.are.same({ { GREY, { 0, 28, 0, 0, 0, 0 }, { 0, -28, 1, 1 } } }, stub.drawn(104, "rgb", "pos", "box"))
    stub.lock()
    windowskin.onFrame()
    -- A locked window has no title bar, so nothing goes under one.
    assert.are.same({
      { { 1, 1 } },
      { { -1, 1, 1, 0, 1, 0 } },
      { { 1, 1 } },
      { { 1, -1, 0, 1, 0, 1 } },
    }, { table.unpack(stub.drawn(108, "pos"), 1, 4) })
    assert.are.equal(8, #stub.drawn(108))
  end)

  it(
    "draws round a window without tabs, a locked one and an action bar, with a line under a title bar alone",
    function()
      local stub, windowskin = loadWindows()
      stub.open()
      windowskin.apply(SKIN)
      assert.are.same({ { 1, 1 }, { 1, 13 } }, { stub.drawn(637, "pos")[3][1], stub.drawn(637, "pos")[4][1] })
      assert.are.same({ 10, 8 }, { #stub.drawn(637), #stub.drawn(71) })
      stub.lock()
      windowskin.onFrame()
      assert.are.same({ 8, 8, 8 }, { #stub.drawn(637), #stub.drawn(71), #stub.drawn(108) })
    end
  )

  it("draws a brighter line under the tab of the window that shows, unless the window has the game's look", function()
    local stub, windowskin = loadWindows()
    -- On the window, over the edge the tab's own sprite covers, 25 px down it and from one of its sides to the other.
    local place = { { 8, 34 }, { 40, 2 } }
    windowskin.apply(SKIN)
    assert.are.same({ { colour.brighter(BLUE), table.unpack(place) } }, stub.drawn(103, "rgb", "pos", "box"))
    -- With the game's colours it is brighter than the game's own frame.
    windowskin.apply(look({ windowFrameColour = "game", windowBackgroundColour = "game", windowOpacity = 60 }))
    assert.are.same(
      { { colour.brighter(style.GAME_WINDOW.frame), table.unpack(place) } },
      stub.drawn(103, "rgb", "pos", "box")
    )
    windowskin.apply(GAME)
    assert.are.same({}, stub.drawn(103))
  end)

  it("draws that line again as the game moves the tabs or builds them anew, with the lines on their strip", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    local strip = #stub.drawn(110)
    stub.dock(103, 20)
    windowskin.apply(SKIN)
    assert.are.same({ strip, { { { 28, 34 } } } }, { #stub.drawn(110), stub.drawn(103, "pos") })
    -- Another tab of the window goes, so this one takes its place, or the third tab shows in place of the first.
    local tabs = stub.statics[111].children
    tabs[1].x = 90
    windowskin.apply(SKIN)
    assert.are.same({ { { 94, 34 } } }, stub.drawn(103, "pos"))
    tabs[1].spriteID, tabs[3].spriteID = tabs[3].spriteID, tabs[1].spriteID
    windowskin.apply(SKIN)
    assert.are.same({ { { 52, 34 } } }, stub.drawn(103, "pos"))
    stub.writes = 0
    windowskin.apply(SKIN)
    assert.are.equal(0, stub.writes)
  end)

  it("draws that line on no window on its own, as the last one docked with it goes or before one is", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.undock(103)
    windowskin.apply(SKIN)
    assert.are.same({}, stub.drawn(103))
    stub.writes = 0
    windowskin.apply(SKIN)
    assert.are.equal(0, stub.writes)
    stub.dock(103, 0)
    windowskin.apply(SKIN)
    assert.are.equal(1, #stub.drawn(103))
    stub.undock(343)
    stub.show(343)
    windowskin.apply(SKIN)
    assert.are.same({}, stub.drawn(343))
  end)

  it("keeps that line within the tabs of a window too narrow for them, wherever they are scrolled to", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    -- The tab runs from 4 to 48 across them: with 20 scrolled away its first 20 px are out of sight.
    stub.scrolled = 20
    windowskin.apply(SKIN)
    assert.are.same({ { { 4, 34 }, { 24, 2 } } }, stub.drawn(103, "pos", "box"))
    -- With 44 there are only the 4 px of its side in sight.
    stub.scrolled = 44
    windowskin.apply(SKIN)
    assert.are.same({}, stub.drawn(103))
    stub.writes = 0
    windowskin.apply(SKIN)
    assert.are.equal(0, stub.writes)
    stub.scrolled = 0
    windowskin.apply(SKIN)
    stub.statics[111].width = 40
    windowskin.apply(SKIN)
    assert.are.same({ { { 8, 34 }, { 32, 2 } } }, stub.drawn(103, "pos", "box"))
  end)

  it("keeps that line through a lock on a window whose own sprites the skin leaves alone", function()
    local stub, windowskin = loadWindows()
    -- The Metrics window keeps the game's background, all this skin colours.
    stub.show(343)
    local backgroundOnly = look({ windowFrameColour = "game", windowBackgroundColour = GREY })
    windowskin.apply(backgroundOnly)
    assert.are.equal(1, #stub.drawn(343))
    -- The game clears a window as it builds it again.
    stub.lock()
    stub.windows[343].children = {}
    windowskin.apply(backgroundOnly)
    assert.are.equal(1, #stub.drawn(343))
  end)

  it("draws that line under the legacy interface's tabs, and under the Minigame and Combat options windows'", function()
    local stub, windowskin = loadWindows()
    stub.statics[111].children[1].spriteID = id.Sprite.RS3_LEGACY_CHILD_TAB_SELECTED
    stub.show(290)
    stub.show(556)
    windowskin.apply(SKIN)
    assert.are.same({ 1, 1, 1 }, { #stub.drawn(103), #stub.drawn(290), #stub.drawn(556) })
    assert.are.same({ #stub.drawn(108), #stub.drawn(104) }, { #stub.drawn(561), #stub.drawn(557) })
  end)

  it("draws a window's edges again as it opens, since a lock while it was closed takes them away", function()
    local stub, windowskin = loadWindows()
    stub.open()
    windowskin.apply(SKIN)
    stub.windows[634].visibleGlobal = false
    windowskin.apply(SKIN)
    stub.lock()
    stub.open()
    windowskin.apply(SKIN)
    assert.are.equal(8, #stub.drawn(637))
  end)

  it("draws nothing on a window the game shows without its frame, whatever it does to the frame's sprites", function()
    local changes = {
      { "spriteID", -1 },
      { "alpha", 0 },
      { "visible", false },
      { "size", { width = 0, height = 0, widthParentPc = 0, heightParentPc = 0 } },
    }
    for _, change in ipairs(changes) do
      local stub, windowskin = loadWindows()
      for _, staticID in ipairs({ 104, 108, 110 }) do
        for _, child in ipairs(stub.statics[staticID].children) do
          child[change[1]] = change[2]
        end
      end
      windowskin.apply(SKIN)
      assert.are.same({ {}, {}, {} }, { stub.drawn(104), stub.drawn(108), stub.drawn(110) }, change[1])
      assert.are.equal(8, #stub.drawn(71))
    end
  end)

  it("draws round an action bar and a window that draws its own frame, along the sprites of their own skins", function()
    local stub, windowskin = loadWindows()
    stub.show(OWN + 5)
    windowskin.apply(SKIN)
    for _, frame in ipairs({ { 70, 71 }, { OWN + 7, OWN + 9 } }) do
      assert.are.same({ { GREY, 0.15 } }, stub.drawn(frame[1], "rgb", "alpha"))
      assert.are.equal(8, #stub.drawn(frame[2]))
      assert.are.same({ FRAME, FRAME, FRAME }, { table.unpack(stub.rgbs(frame[2]), 1, 3) })
    end
    windowskin.restore()
    assert.are.same({ {}, {} }, { stub.drawn(OWN + 7), stub.drawn(OWN + 9) })
    assert.are.same({ WHITE, WHITE, WHITE }, { table.unpack(stub.rgbs(OWN + 9), 1, 3) })
  end)

  it("draws round the minimap while the game shows it as a rectangle, and follows a change of its shape", function()
    local stub, windowskin = loadWindows()
    stub.show(94)
    windowskin.apply(SKIN)
    assert.are.equal(10, #stub.drawn(100))
    -- As a circle the game builds the frame again without its pieces.
    local function shape(circle)
      stub.lock()
      for _, staticID in ipairs(circle and { 95, 100 } or {}) do
        for _, child in ipairs(stub.statics[staticID].children) do
          child.spriteID = -1
        end
      end
      windowskin.apply(SKIN)
    end
    shape(true)
    assert.are.same({ {}, {} }, { stub.drawn(95), stub.drawn(100) })
    shape(false)
    assert.are.same({ 1, 8 }, { #stub.drawn(95), #stub.drawn(100) })
  end)

  it("draws each colour at its own brightness, the background's at its window's opacity too", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(
      look({ windowFrameColour = "blue", windowBackgroundColour = GREY, windowBackgroundBrightness = 40 })
    )
    assert.are.same({ { BLUE, 1 } }, { stub.drawn(108, "rgb", "alpha")[1] })
    assert.are.same({ { GREY, 0.2 } }, stub.drawn(104, "rgb", "alpha"))
    local dim = look({ windowFrameColour = "blue", windowFrameBrightness = 50, windowBackgroundColour = GREY })
    windowskin.apply(dim, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 40 } }))
    local line = stub.drawn(108, "rgb", "alpha")[1]
    assert.are.same({ style.windowLook(dim), 1 }, line)
    assert.is_true(line[1] < BLUE)
    assert.are.same({ { 0.06 } }, stub.drawn(104, "alpha"))
  end)

  it("colours every window, open or closed, by the worn weapon's combat style, writing only the colour", function()
    local stub, windowskin = loadWindows()
    local styled = look({ windowFrameColour = "style", windowBackgroundColour = "style" })
    stub.open()
    windowskin.apply(styled, nil, nil)
    assert.are.same({ BLUE }, stub.drawn(108, "rgb")[1])
    stub.windows[634].visibleGlobal = false
    stub.writes = 0
    windowskin.apply(styled, nil, "melee")
    local melee = style.windowRgb("windowFrameColour", "style", "melee")
    assert.are.same({ { melee }, { melee }, { melee }, { melee } }, {
      stub.drawn(108, "rgb")[1],
      stub.drawn(104, "rgb")[1],
      stub.drawn(637, "rgb")[1],
      stub.drawn(635, "rgb")[1],
    })
    -- One write for each rectangle: ten lines and a wash on two frames, eight and a wash on the action bar's, which has
    -- no title bar, six lines on the tab strip and the bar under its tab.
    assert.are.equal(2 * 11 + 9 + 6 + 1, stub.writes)
    windowskin.apply(styled, nil, "melee")
    windowskin.onFrame()
    assert.are.equal(2 * 11 + 9 + 6 + 1, stub.writes)
  end)

  it("colours the border of the Metrics window alone, whose rows cover its background", function()
    local stub, windowskin = loadWindows()
    stub.windows[343].visibleGlobal = true
    windowskin.apply(SKIN)
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(344))
    assert.are.same({ {}, 10 }, { stub.drawn(344), #stub.drawn(348) })
    stub.lock()
    windowskin.apply(SKIN)
    assert.are.equal(8, #stub.drawn(348))
    local washed = look({ windowFrameColour = "game", windowBackgroundColour = GREY })
    windowskin.apply(washed)
    stub.writes = 0
    windowskin.apply(washed)
    assert.are.same({ 0, {}, {} }, { stub.writes, stub.drawn(344), stub.drawn(348) })
  end)

  it("puts the game's look back on every window once restyling is turned off", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    windowskin.apply(look({ restyleWindows = false, windowFrameColour = "blue" }))
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(104))
    assert.are.same({ WHITE, WHITE, WHITE, WHITE }, stub.rgbs(108))
    assert.are.same({ {}, {}, {} }, { stub.drawn(104), stub.drawn(108), stub.drawn(110) })
  end)

  it("takes a custom colour and leaves the game's look for Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(look({ windowFrameColour = 0x123456, windowBackgroundColour = "game" }))
    assert.are.same({ 0x123456 }, stub.drawn(108, "rgb")[1])
    assert.are.same({ WHITE, WHITE, WHITE }, stub.rgbs(104))
    assert.are.same({}, stub.drawn(104))
  end)

  it(
    "restyles the sprites a lock replaced on the next rendered frame, then reads one sprite of theirs a frame",
    function()
      local stub, windowskin = loadWindows()
      windowskin.apply(SKIN)
      stub.lock()
      windowskin.onFrame()
      assert.are.same({ BACK, BACK, BACK }, stub.rgbs(104))
      assert.are.same({ FRAME, FRAME, FRAME, WHITE }, stub.rgbs(108))
      assert.are.same({ { GREY } }, stub.drawn(104, "rgb"))
      stub.writes, stub.lookups = 0, 0
      windowskin.onFrame()
      -- The probe sprite, the backpack's window layer, the one open window with tabs, and those of the six windows that
      -- draw their own frame.
      assert.are.same({ 0, 8 }, { stub.writes, stub.lookups })
    end
  )

  it("draws nothing on the frame of a window held transparent, and draws again after", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    windowskin.apply(SKIN, nil, nil, { INVENTORY_WINDOW = true })
    local held = { stub.drawn(104), stub.drawn(108), stub.drawn(110), stub.drawn(103) }
    windowskin.apply(SKIN, nil, nil, { INVENTORY_WINDOW = false })
    assert.are.same({ {}, {}, {}, {} }, held)
    assert.are.same({ { GREY, 0.15 } }, stub.drawn(104, "rgb", "alpha"))
  end)

  it("draws the ribbon's window at the ribbon's fade over the window's opacity, and once", function()
    local stub, windowskin = loadWindows()
    stub.show(63)
    local function tick()
      gameribbon.fade({ ribbon = "fade", ribbonOpacity = 40 })
      windowskin.apply(look({ windowFrameColour = "blue", windowBackgroundColour = "game", windowOpacity = 50 }))
      gameribbon.keep()
      windowskin.onFrame()
    end
    tick()
    assert.are.same({ 0.2, 0.4 }, { stub.rgbs(64, "alpha")[1], stub.drawn(65, "alpha")[1][1] })
    stub.writes = 0
    tick()
    assert.are.equal(0, stub.writes)
    gameribbon.restore()
    assert.are.same({ 0.5, 1 }, { stub.rgbs(64, "alpha")[1], stub.drawn(65, "alpha")[1][1] })
  end)

  it("draws an action bar's window at the bar's fade over the window's opacity, whatever changes either", function()
    local stub, windowskin = loadWindows()
    -- The main bar, whose root sits in the content of its window.
    stub.windows[1430 - 1477 << 16] = { alpha = 1, parentStatic = { interfaceID = 1477, staticID = 72 } }
    local function tick(barOpacity, changes)
      actionbars.fade({ fadeBar1 = true, barOpacity1 = barOpacity })
      windowskin.apply(look(changes))
    end
    local function frame()
      actionbars.keepFaded()
      windowskin.onFrame()
    end
    -- The alpha of the background's sprite, its wash and the border's sprite and first line.
    local function alphas()
      local wash, line = stub.drawn(70, "alpha")[1], stub.drawn(71, "alpha")[1]
      return { stub.rgbs(70, "alpha")[1], wash and wash[1], stub.rgbs(71, "alpha")[1], line and line[1] }
    end
    local colours = { windowFrameColour = "blue", windowBackgroundColour = GREY, windowBackgroundBrightness = 100 }
    local seeThrough = { windowFrameColour = "blue", windowBackgroundColour = GREY, windowOpacity = 50 }
    seeThrough.windowBackgroundBrightness = 100
    tick(50, colours)
    assert.are.same({ 0.5, 0.25, 0.5, 0.5 }, alphas())
    tick(50, seeThrough)
    assert.are.same({ 0.25, 0.125, 0.5, 0.5 }, alphas())
    tick(0, seeThrough)
    assert.are.same({ 0, 0, 0, 0 }, alphas())
    stub.lock()
    frame()
    assert.are.same({ 0, 0, 0, 0 }, alphas())
    stub.writes = 0
    frame()
    tick(0, seeThrough)
    assert.are.equal(0, stub.writes)
    tick(100, seeThrough)
    assert.are.same({ 0.5, 0.25, 1, 1 }, alphas())
    tick(0, seeThrough)
    actionbars.restore()
    windowskin.restore()
    assert.are.same({ 1, nil, 1, nil }, alphas())
  end)

  it("fades the window a tab switch shows with both colours at Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(GAME, ownStyles({ LOOT_WINDOW = { windowOpacity = 40 } }))
    stub.windows[103].visibleGlobal = false
    stub.open()
    windowskin.onFrame()
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(635, "alpha"))
  end)

  it("restyles the window a tab switch shows on the rendered frame it hides the last one", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.windows[103].visibleGlobal = false
    stub.open()
    windowskin.onFrame()
    assert.are.same({ FRAME, FRAME, FRAME, WHITE }, stub.rgbs(637))
    assert.are.same({ BACK, BACK, BACK }, stub.rgbs(635))
    assert.are.same({ { BLUE }, { GREY } }, { stub.drawn(637, "rgb")[1], stub.drawn(635, "rgb")[1] })
  end)

  it("restyles a window that opens on the next server tick", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.open()
    windowskin.apply(SKIN)
    assert.are.same({ FRAME, FRAME, FRAME, WHITE }, stub.rgbs(637))
    assert.are.same({ BACK, BACK, BACK }, stub.rgbs(635))
    assert.are.same({ { BLUE }, { GREY } }, { stub.drawn(637, "rgb")[1], stub.drawn(635, "rgb")[1] })
  end)

  it("restyles a window that draws its own frame on the rendered frame it opens or is built again", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN)
    stub.show(OWN + 5)
    windowskin.onFrame()
    assert.are.same({ 1, 8 }, { #stub.drawn(OWN + 7), #stub.drawn(OWN + 9) })
    stub.rebuild(OWN + 5)
    assert.are.same({ 0, 0 }, { #stub.drawn(OWN + 7), #stub.drawn(OWN + 9) })
    windowskin.onFrame()
    assert.are.same({ 1, 8 }, { #stub.drawn(OWN + 7), #stub.drawn(OWN + 9) })
    assert.are.same({ FRAME, FRAME, FRAME }, { table.unpack(stub.rgbs(OWN + 9), 1, 3) })
  end)

  it("leaves alone a window with its own frame that the game has closed, which still reads as shown", function()
    local stub, windowskin = loadWindows()
    stub.show(OWN + 5)
    windowskin.apply(SKIN)
    stub.windows[OWN + 5].parent = nil
    stub.rebuild(OWN + 5)
    windowskin.apply(SKIN)
    stub.writes, stub.lookups = 0, 0
    windowskin.onFrame()
    -- As many as with that window out of sight.
    assert.are.same({ 0, 8 }, { stub.writes, stub.lookups })
    for _, frame in ipairs(windowskin.windows().open) do
      assert.are_not.equal("SLAYER_COUNTER_WINDOW", frame.name)
    end
  end)

  it("makes no writes on a steady tick or frame", function()
    local stub, windowskin = loadWindows()
    stub.show(OWN + 5)
    windowskin.apply(SKIN)
    stub.writes = 0
    windowskin.apply(SKIN)
    windowskin.onFrame()
    assert.are.equal(0, stub.writes)
  end)

  it("makes no writes while an open window has a border and no background of the game's", function()
    local stub, windowskin = loadWindows()
    stub.show(OWN + 5)
    stub.statics[OWN + 7].children = {}
    windowskin.apply(SKIN)
    assert.are.equal(8, #stub.drawn(OWN + 9))
    stub.writes = 0
    windowskin.onFrame()
    windowskin.apply(SKIN)
    assert.are.equal(0, stub.writes)
  end)

  it("reads nothing with both colours at Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(GAME)
    windowskin.onFrame()
    assert.are.same({ 0, 0 }, { stub.writes, stub.lookups })
  end)

  it("writes the game's look back to every restyled frame on restore, closed ones too", function()
    local stub, windowskin = loadWindows()
    stub.open()
    windowskin.apply(SKIN)
    stub.windows[634].visibleGlobal = false
    windowskin.restore()
    for _, staticID in ipairs({ 104, 108, 110, 635, 637 }) do
      assert.are.same({ WHITE, WHITE, WHITE }, { table.unpack(stub.rgbs(staticID), 1, 3) })
      assert.are.same({}, stub.drawn(staticID))
    end
    stub.lookups = 0
    windowskin.onFrame()
    assert.are.equal(0, stub.lookups)
  end)

  it("fades a window's background sprites to its opacity, an action bar's too, leaving its border at full", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(
      SKIN,
      ownStyles({ INVENTORY_WINDOW = { windowOpacity = 40 }, ACTION_WINDOW = { windowOpacity = 40 } })
    )
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(108, "alpha"))
    assert.are.same({ 0.4 }, stub.rgbs(70, "alpha"))
  end)

  it("fades the background sprites a lock replaced, with both colours at Game", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(GAME, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 40 } }))
    stub.lock()
    windowskin.onFrame()
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 0xfffffe, 0xfffffe, 0xfffffe }, stub.rgbs(104))
  end)

  it("restyles a faded window after a lock while the game's own setting draws its background see-through", function()
    local stub, windowskin = loadWindows()
    local function seeThrough()
      for _, child in ipairs(stub.statics[104].children) do
        child.alpha = 0
      end
    end
    seeThrough()
    windowskin.apply(look({ windowFrameColour = "blue" }), ownStyles({ INVENTORY_WINDOW = { windowOpacity = 40 } }))
    stub.lock()
    seeThrough()
    windowskin.onFrame()
    assert.are.equal(8, #stub.drawn(108))
  end)

  it("puts each background sprite's own alpha back once its window is at 100 again", function()
    local stub, windowskin = loadWindows()
    stub.statics[104].children[1].alpha = 0.8
    windowskin.apply(SKIN, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 40 } }))
    windowskin.apply(SKIN, {})
    assert.are.same({ 0.8, 1, 1 }, stub.rgbs(104, "alpha"))
    stub.writes = 0
    windowskin.apply(SKIN, {})
    assert.are.equal(0, stub.writes)
  end)

  it("fades each background sprite from its own alpha, leaving a hidden one hidden", function()
    local stub, windowskin = loadWindows()
    stub.statics[104].children[1].alpha = 0.5
    stub.statics[104].children[3].alpha = 0
    windowskin.apply(SKIN, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 80 } }))
    assert.are.same({ 0.4, 0.8, 0 }, stub.rgbs(104, "alpha"))
    stub.writes = 0
    windowskin.onFrame()
    windowskin.apply(SKIN, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 80 } }))
    assert.are.equal(0, stub.writes)
  end)

  it("restyles a frame on a later tick when the client had built no sprite under it", function()
    local stub, windowskin = loadWindows()
    local built = stub.statics[104].children
    stub.statics[104].children = {}
    windowskin.apply(SKIN)
    stub.statics[104].children = built
    windowskin.apply(SKIN)
    assert.are.same({ BACK, BACK, BACK }, stub.rgbs(104))
  end)

  it("splits the windows the Windows page lists into open and closed, leaving out the group window", function()
    local stub, windowskin = loadWindows()
    stub.open()
    local split = windowskin.windows()
    local function names(frames)
      local out = {}
      for _, frame in ipairs(frames) do
        out[frame.name] = true
      end
      return out
    end
    assert.are.same({ LOOT_WINDOW = true, INVENTORY_WINDOW = true, ACTION_WINDOW = true }, names(split.open))
    local closed = names(split.closed)
    assert.are.same({ true, nil, nil }, { closed.WORN_WINDOW, closed.GROUP_LIST_WINDOW, closed.INVENTORY_WINDOW })
  end)

  it("fades every window's background and tab strip to the global opacity, and its tabs no lower than half", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(look({ windowOpacity = 40 }))
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(110, "alpha"))
    assert.are.same({ 0.5, 1, 0.5 }, stub.rgbs(111, "alpha"))
    assert.are.same({ 1, 1, 1 }, stub.rgbs(108, "alpha"))
    assert.are.same({ 0.4 }, stub.rgbs(70, "alpha"))
    windowskin.apply(look({ windowOpacity = 80 }))
    assert.are.same({ 0.7, 1, 0.7 }, stub.rgbs(111, "alpha"))
    windowskin.restore()
    assert.are.same({ 1, 1, 1 }, stub.rgbs(111, "alpha"))
  end)

  it("restores a faded tab whose sprite the client swapped, as for a hover", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(look({ windowOpacity = 40 }))
    stub.statics[111].children[3].spriteID = 18031
    windowskin.restore()
    assert.are.same({ 1, 1, 1 }, stub.rgbs(111, "alpha"))
  end)

  it("lets a window's own opacity win over the global one, at 100 too", function()
    local stub, windowskin = loadWindows()
    stub.open()
    windowskin.apply(
      look({ windowOpacity = 40 }),
      ownStyles({ INVENTORY_WINDOW = { windowOpacity = 100 }, LOOT_WINDOW = { windowOpacity = 20 } })
    )
    assert.are.same({ 1, 1, 1 }, stub.rgbs(104, "alpha"))
    assert.are.same({ 0.2, 0.2, 0.2 }, stub.rgbs(635, "alpha"))
  end)

  it("draws a window's own colours over those of all windows, following them for what it leaves alone", function()
    local stub, windowskin = loadWindows()
    stub.open()
    local styles = ownStyles({
      INVENTORY_WINDOW = { windowFrameColour = 0x00ff00, windowBackgroundColour = "game", windowOpacity = 40 },
    })
    windowskin.apply(look({ windowFrameColour = 0x0000ff }), styles)
    assert.are.same({ 0x00ff00, 0x0000ff }, { stub.drawn(108, "rgb")[1][1], stub.drawn(637, "rgb")[1][1] })
    assert.are.same({ 0, 1 }, { #stub.drawn(104), #stub.drawn(635) })
    assert.are.same({ 0.4, 0.4, 0.4 }, stub.rgbs(104, "alpha"))
    -- Brightness is left at that of all windows, and a new one reaches it.
    windowskin.apply(look({ windowFrameColour = 0x0000ff, windowFrameBrightness = 0 }), styles)
    assert.are.equal(stub.drawn(637, "rgb")[1][1], stub.drawn(108, "rgb")[1][1])
    windowskin.apply(look({ windowFrameColour = 0x0000ff }), {})
    assert.are.same({ 0x0000ff, 1 }, { stub.drawn(108, "rgb")[1][1], #stub.drawn(104) })
  end)

  it("restyles one window with all the others in the game's look, and writes nothing on a steady tick", function()
    local stub, windowskin = loadWindows()
    stub.open()
    local styles = ownStyles({ INVENTORY_WINDOW = { windowFrameColour = "blue" } })
    windowskin.apply(GAME, styles)
    assert.are.same({ true, 0 }, { #stub.drawn(108) > 0, #stub.drawn(637) })
    stub.writes = 0
    windowskin.apply(GAME, styles)
    windowskin.onFrame()
    assert.are.equal(0, stub.writes)
    windowskin.apply(GAME, {})
    assert.are.same({}, stub.drawn(108))
    stub.lookups = 0
    windowskin.apply(GAME, {})
    assert.are.equal(0, stub.lookups)
  end)

  it("takes an alpha the game writes over a fade as the sprite's own on the next tick", function()
    local stub, windowskin = loadWindows()
    windowskin.apply(SKIN, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 50 } }))
    stub.statics[104].children[1].alpha = 0.6
    windowskin.apply(SKIN, ownStyles({ INVENTORY_WINDOW = { windowOpacity = 50 } }))
    assert.are.equal(0.3, stub.statics[104].children[1].alpha)
    windowskin.apply(SKIN, {})
    assert.are.same({ 0.6, 1, 1 }, stub.rgbs(104, "alpha"))
  end)
end)
