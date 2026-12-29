_G.log = function() end
local actionbars = require("src/game/actionbars")

-- Action bars as the client builds them: every static of each bar, a child under each stat bar and each window frame
-- static, and the main bar's root in window 1477 at :72. Writes and lookups count every alpha or
-- hidden write and component lookup. load(interfaceID) opens a bar, or rebuilds it at its first alphas. With
-- roundAlpha set, an alpha written is held in a byte, as the client holds it.
local BAR_LAYOUTS = {
  [1430] = { last = 282, content = 72 },
  [1670] = { last = 198, content = 77 },
  [1671] = { last = 198, content = 82 },
}

local function loadActionBars(...)
  local stub = { writes = 0, lookups = 0, bars = {}, window = {}, mouse = { x = 100, y = 100 } }
  local function component(fields)
    local data = fields or {}
    data.alpha = data.alpha or 1
    data.hidden = data.hidden == true
    data.hooks = {}
    data.children = data.children or {}
    function data.IterateDynamicComponents(_, fn)
      for _, child in ipairs(data.children) do
        fn(child)
      end
    end
    function data.Subscribe(_, hook, _, fn)
      data.hooks[hook] = fn
    end
    function data.Unsubscribe(_, hook)
      data.hooks[hook] = nil
    end
    return setmetatable({}, {
      __index = data,
      __newindex = function(_, key, value)
        stub.writes = stub.writes + 1
        if key == "alpha" and stub.roundAlpha then
          value = math.floor(value * 255) / 255
        end
        data[key] = value
      end,
    }),
      data
  end
  stub.top, stub.topData = component()
  function stub.load(interfaceID)
    local layout = BAR_LAYOUTS[interfaceID]
    local bar = {}
    for staticID = 0, layout.last do
      bar[staticID] = component()
    end
    rawset(getmetatable(bar[0]).__index, "parentStatic", { interfaceID = 1477, staticID = layout.content })
    getmetatable(bar[62]).__index.alpha = 0.5
    getmetatable(bar[72]).__index.hidden = true
    for _, staticID in ipairs({ 9, 16, 22, 57 }) do
      bar[staticID] = component({ children = { component({ categoryID = 0, dynamicID = 8 }) } })
    end
    for _, staticID in ipairs({ layout.content - 2, layout.content - 1, layout.content + 1 }) do
      stub.window[staticID] = component({ children = { component({ categoryID = 0, dynamicID = 0 }) } })
    end
    stub.bars[interfaceID] = bar
    return bar
  end
  -- Loads bar and window again as they were when unloaded, but with new children.
  function stub.open(interfaceID, bar, window)
    local fresh = { [bar] = stub.load(interfaceID), [window] = stub.window }
    for old, new in pairs(fresh) do
      for staticID, c in pairs(old) do
        getmetatable(c).__index.children = new[staticID].children
      end
    end
    stub.bars[interfaceID], stub.window = bar, window
  end
  -- What each static of a bar and its window draws, as text: its alpha, hidden state and count mode, and its children's
  -- alphas.
  function stub.looks(interfaceID)
    local looks = {}
    for at, statics in pairs({ bar = stub.bars[interfaceID], window = stub.window }) do
      for staticID, c in pairs(statics) do
        local seen = { ("%g %s %s"):format(c.alpha, c.hidden, c.associatedObjectQuantityMode) }
        for _, child in ipairs(c.children) do
          seen[#seen + 1] = ("%g"):format(child.alpha)
        end
        looks[at .. staticID] = table.concat(seen, " ")
      end
    end
    return looks
  end
  -- Fires hook on a bar's static, its root unless given, and sets its isMouseOver, as the client does on mouse over.
  function stub.hook(interfaceID, hook, staticID)
    local data = getmetatable(stub.bars[interfaceID][staticID or 0]).__index
    data.isMouseOver = hook == "ONMOUSEOVER"
    data.hooks[hook]()
  end
  for _, interfaceID in ipairs({ ... }) do
    stub.load(interfaceID)
  end
  _G.Mouse = {
    GetX = function()
      return stub.mouse.x
    end,
    GetY = function()
      return stub.mouse.y
    end,
  }
  _G.ui = {
    ObjectQuantityDisplayMode = { NEVER = 0, ALWAYS = 1, MULTIPLE = 2 },
    Hook = { ONMOUSEOVER = "ONMOUSEOVER", ONMOUSELEAVE = "ONMOUSELEAVE", ONCLICK = "ONCLICK", ONRESIZE = "ONRESIZE" },
    Interfaces = {
      GetComponent = function(_, ...)
        stub.lookups = stub.lookups + 1
        -- The client refuses a nil in any argument given, such as a top-level layer looked up with a nil static.
        for i = 1, select("#", ...) do
          if select(i, ...) == nil then
            error("sol: no matching function call takes this number of arguments and the specified types")
          end
        end
        local interfaceID, staticID, categoryID, dynamicID = ...
        if interfaceID == require("src/game/interfaces").PLUGIN_LAYER then
          return stub.top
        end
        local static = (interfaceID == 1477 and stub.window or stub.bars[interfaceID] or {})[staticID]
        if static == nil or dynamicID == nil then
          return static
        end
        for _, child in ipairs(static.children) do
          if child.categoryID == categoryID and child.dynamicID == dynamicID then
            return child
          end
        end
      end,
    },
  }
  stub.writes = 0
  return stub
end

-- Appearance settings with every action bar at 25% and unfaded, then fields.
local function look(fields)
  local appearance = {}
  for bar = 1, 5 do
    appearance["barOpacity" .. bar] = 25
    appearance["fadeBar" .. bar] = false
    appearance["hoverBar" .. bar] = true
  end
  for field, value in pairs(fields or {}) do
    appearance[field] = value
  end
  return appearance
end

-- Has draw change the main bar's window, as src/game/windowskin does, and returns what it returns.
local function redraw(draw)
  return actionbars.redraw(draw, { background = 1477 << 16 | 70 })
end

-- The module as RuneUI loads it the next time it starts.
local function freshRun()
  package.loaded["src/game/actionbars"] = nil
  local run = require("src/game/actionbars")
  package.loaded["src/game/actionbars"] = actionbars
  return run
end

-- Runs the Draw handler for the frames after a server tick in which the client lights prayer glows.
local function framesAfterTick()
  for _ = 1, 3 do
    actionbars.keepFaded()
  end
end

describe("actionbars.fade", function()
  after_each(function()
    actionbars.restore()
  end)

  it("fades each bar and its window frame to its own opacity, and restores what the client drew", function()
    local stub = loadActionBars(1430, 1670)
    local main = stub.bars[1430]
    actionbars.fade(look({ fadeBar1 = true, fadeBar2 = true, barOpacity2 = 50 }))
    -- Main bar slot 0: frame :63, flash :68, queue holder :70, highlight :72 and keybind :73.
    assert.are.same({ 0.125, true, true, true, true, 0.25, 0.25, 0.5 }, {
      main[62].alpha,
      main[73].hidden,
      main[63].hidden,
      main[68].hidden,
      main[70].hidden,
      stub.window[71].alpha,
      stub.window[71].children[1].alpha,
      stub.bars[1670][1].alpha,
    })
    actionbars.fade(look())
    assert.are.same({ 0.5, false, false, false, true, 1, 1 }, {
      main[62].alpha,
      main[73].hidden,
      main[63].hidden,
      main[68].hidden,
      main[72].hidden,
      stub.window[71].alpha,
      stub.bars[1670][1].alpha,
    })
  end)

  it("draws nothing at 0%, and reads only the watched window frame and stat bars in the frames after a tick", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true, barOpacity1 = 0 }))
    local shown = {}
    for _, statics in ipairs({ stub.bars[1430], stub.window }) do
      for staticID, static in pairs(statics) do
        for _, c in ipairs({ static, table.unpack(static.children) }) do
          shown[#shown + 1] = not c.hidden and c.alpha > 0 and staticID or nil
        end
      end
    end
    assert.are.same({}, shown)
    stub.lookups = 0
    framesAfterTick()
    assert.are.equal(3 * 5, stub.lookups)
  end)

  it("fades what RuneUI draws on a faded bar's window, and gives it its own alpha back", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true }))
    local wash = { categoryID = 0, dynamicID = 9, alpha = 0.2 }
    table.insert(stub.window[71].children, wash)
    redraw(function() end)
    assert.are.same({ 0.05, 0.25 }, { wash.alpha, stub.window[71].children[1].alpha })
    -- Drawn anew at the very alpha it had faded to.
    redraw(function()
      wash.alpha = 0.05
    end)
    assert.are.equal(0.0125, wash.alpha)
    actionbars.fade(look())
    assert.are.equal(0.05, wash.alpha)
  end)

  it("fades what was drawn while the bar showed at full once it fades again", function()
    local stub = loadActionBars(1430)
    local on = look({ fadeBar1 = true })
    local wash = { categoryID = 0, dynamicID = 9, alpha = 0.2 }
    table.insert(stub.window[71].children, wash)
    actionbars.fade(on)
    stub.hook(1430, "ONMOUSEOVER")
    redraw(function()
      stub.window[71].children[2] = { categoryID = 0, dynamicID = 9, alpha = 0.4 }
    end)
    stub.hook(1430, "ONMOUSELEAVE")
    assert.are.equal(0.1, stub.window[71].children[2].alpha)
  end)

  it("shows a redraw the alphas of an unfaded bar's window, and fades and restores the ones it leaves", function()
    local stub = loadActionBars(1430)
    local background, border = stub.window[70].children[1], stub.window[71].children[1]
    border.alpha = 0.8
    actionbars.fade(look({ fadeBar1 = true, barOpacity1 = 0 }))
    -- The client draws the background again before the redraw.
    background.alpha = 1
    local seen = redraw(function()
      local alphas = { background.alpha, border.alpha }
      background.alpha = 0.5
      return alphas
    end)
    assert.are.same({ 1, 0.8 }, seen)
    assert.are.same({ 0, 0 }, { background.alpha, border.alpha })
    actionbars.fade(look())
    assert.are.same({ 0.5, 0.8 }, { background.alpha, border.alpha })
  end)

  it("puts a closed bar's window frame back on shutdown", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true }))
    stub.bars[1430] = nil
    actionbars.restore()
    assert.are.same({ 1, 1 }, { stub.window[71].alpha, stub.window[71].children[1].alpha })
  end)

  it("reads nothing of a bar that opened and closed while the mouse showed every bar", function()
    local stub = loadActionBars(1430)
    local on = look({ fadeBar1 = true, fadeBar2 = true, hoverAllBars = true })
    actionbars.fade(on)
    stub.hook(1430, "ONMOUSEOVER")
    stub.load(1670)
    actionbars.fade(on)
    stub.bars[1670] = nil
    stub.hook(1430, "ONMOUSELEAVE")
    assert.has_no.errors(actionbars.keepFaded)
  end)

  it("hides each item's stack count, again on the frame after the client shows it, and restores it", function()
    local stub = loadActionBars(1430)
    -- A vulnerability bomb in slot 2, whose icon is :79, beside an ability in slot 1.
    local bomb, ability = stub.bars[1430][79], stub.bars[1430][66]
    bomb.associatedObjectID, bomb.associatedObjectQuantityMode = 48951, 2
    ability.associatedObjectID, ability.associatedObjectQuantityMode = -1, 2
    local on = look({ fadeBar1 = true })
    actionbars.fade(on)
    assert.are.same({ 0, 2 }, { bomb.associatedObjectQuantityMode, ability.associatedObjectQuantityMode })
    framesAfterTick()
    local writes = stub.writes
    actionbars.keepFaded()
    assert.are.equal(writes, stub.writes)
    bomb.associatedObjectQuantityMode = 2
    actionbars.keepFaded()
    assert.are.equal(0, bomb.associatedObjectQuantityMode)
    stub.hook(1430, "ONMOUSEOVER")
    assert.are.equal(2, bomb.associatedObjectQuantityMode)
    stub.hook(1430, "ONMOUSELEAVE")
    assert.are.equal(0, bomb.associatedObjectQuantityMode)
    actionbars.restore()
    assert.are.equal(2, bomb.associatedObjectQuantityMode)
  end)

  it("keeps the glow the client lights under an active prayer hidden at 0%, and at the bar's opacity above", function()
    local stub = loadActionBars(1430)
    local glow = stub.bars[1430][64]
    glow.alpha = 0
    actionbars.fade(look({ fadeBar1 = true, barOpacity1 = 0 }))
    glow.alpha = 1
    framesAfterTick()
    assert.is_true(glow.hidden)
    actionbars.fade(look({ fadeBar1 = true }))
    assert.are.same({ false, 0.25 }, { glow.hidden, glow.alpha })
    glow.alpha = 1
    framesAfterTick()
    assert.are.equal(0.25, glow.alpha)
    -- The prayer goes off, and the mouse reaches the bar before the next tick.
    glow.alpha = 0
    stub.hook(1430, "ONMOUSEOVER")
    assert.are.equal(0, glow.alpha)
  end)

  it("shows every bar at full while the game's windows are unlocked, and fades them again once locked", function()
    local stub = loadActionBars(1430, 1670)
    local faded = look({ fadeBar1 = true, barOpacity1 = 0, fadeBar2 = true, hoverBar2 = false })
    local function shown()
      local main = stub.bars[1430]
      return { main[1].alpha, main[63].hidden, stub.window[71].alpha, stub.bars[1670][1].alpha }
    end
    actionbars.fade(faded)
    assert.are.same({ 0, true, 0, 0.25 }, shown())
    actionbars.fade(faded, true)
    assert.are.same({ 1, false, 1, 1 }, shown())
    stub.writes = 0
    actionbars.fade(faded, true)
    framesAfterTick()
    assert.are.equal(0, stub.writes)
    actionbars.fade(faded, false)
    assert.are.same({ 0, true, 0, 0.25 }, shown())
  end)

  for _, opacity in ipairs({ 0, 25 }) do
    it("shows a bar in full once unlocked that an earlier run left faded at " .. opacity .. "%", function()
      local stub = loadActionBars(1430)
      local bar, window = stub.bars[1430], stub.window
      local bomb = bar[79]
      -- The client draws every part at full, but for the glow of a prayer that is off and the highlights.
      bar[62].alpha, bar[64].alpha = 1, 0
      for slot = 0, 13 do
        bar[72 + slot * 13].hidden = true
      end
      bomb.associatedObjectID, bomb.associatedObjectQuantityMode = 48951, 2
      local before = stub.looks(1430)
      local on = look({ fadeBar1 = true, barOpacity1 = opacity })
      actionbars.fade(on)
      -- The game unloads the bar, so none of it can be put back as RuneUI stops, and loads it again for the next run.
      stub.bars[1430], stub.window = nil, {}
      actionbars.restore()
      stub.open(1430, bar, window)
      local nextRun = freshRun()
      nextRun.fade(on)
      assert.is_true(bar[1].alpha < 1)
      nextRun.fade(on, true)
      assert.are.same(before, stub.looks(1430))
    end)
  end

  it("leaves a bar as it is when only the client hid or faded parts of it", function()
    local stub = loadActionBars(1430)
    local bar = stub.bars[1430]
    bar[63].hidden, bar[66].alpha = true, 0
    stub.writes = 0
    freshRun().fade(look())
    assert.are.equal(0, stub.writes)
    bar[66].alpha = 1
    for slot = 0, 13 do
      bar[63 + slot * 13].hidden = true
    end
    stub.writes = 0
    freshRun().fade(look())
    assert.are.equal(0, stub.writes)
  end)

  it("shows a hovered bar at full while Show on hover is on, and fades it again on leave", function()
    local stub = loadActionBars(1430, 1670)
    actionbars.fade(look({ fadeBar1 = true, fadeBar2 = true, hoverBar2 = false }))
    stub.hook(1430, "ONMOUSEOVER")
    stub.hook(1670, "ONMOUSEOVER")
    assert.are.same(
      { 1, false, 0.25 },
      { stub.bars[1430][1].alpha, stub.bars[1430][63].hidden, stub.bars[1670][1].alpha }
    )
    stub.hook(1430, "ONMOUSELEAVE")
    assert.are.same({ 0.25, true }, { stub.bars[1430][1].alpha, stub.bars[1430][63].hidden })
  end)

  it(
    "shows every faded bar with Show on hover on while the mouse is over any, once Hover shows all bars is on",
    function()
      local stub = loadActionBars(1430, 1670, 1671)
      local faded = look({ fadeBar1 = true, fadeBar2 = true, fadeBar3 = true, hoverBar3 = false, hoverAllBars = true })
      actionbars.fade(faded)
      stub.hook(1670, "ONMOUSEOVER", 20)
      local alphas = function()
        return { stub.bars[1430][1].alpha, stub.bars[1670][1].alpha, stub.bars[1671][1].alpha }
      end
      assert.are.same({ 1, 1, 0.25 }, alphas())
      stub.hook(1670, "ONMOUSELEAVE", 20)
      assert.are.same({ 0.25, 0.25, 0.25 }, alphas())
      -- Action bar 2 closes with the mouse over it, so its leave never comes.
      stub.hook(1670, "ONMOUSEOVER", 20)
      framesAfterTick()
      stub.bars[1670] = nil
      actionbars.fade(faded)
      assert.are.equal(0.25, stub.bars[1430][1].alpha)
    end
  )

  it(
    "shows a bar at full while the mouse is over a slot button reaching past its root, until it leaves both",
    function()
      local stub = loadActionBars(1430)
      actionbars.fade(look({ fadeBar1 = true }))
      -- Slot 0's button :65 takes the mouse first, then the root, which the mouse leaves before the button.
      stub.hook(1430, "ONMOUSEOVER", 65)
      assert.are.equal(1, stub.bars[1430][1].alpha)
      stub.hook(1430, "ONMOUSEOVER")
      stub.hook(1430, "ONMOUSELEAVE")
      assert.are.equal(1, stub.bars[1430][1].alpha)
      stub.hook(1430, "ONMOUSELEAVE", 65)
      assert.are.equal(0.25, stub.bars[1430][1].alpha)
    end
  )

  it("keeps a bar shown for three ticks after a press on a slot, so a drag off it can finish", function()
    local stub = loadActionBars(1430)
    local main = stub.bars[1430]
    actionbars.fade(look({ fadeBar1 = true }))
    stub.hook(1430, "ONMOUSEOVER")
    stub.hook(1430, "ONCLICK", 65)
    stub.mouse.y = stub.mouse.y - 40
    stub.hook(1430, "ONMOUSELEAVE")
    assert.are.equal(1, main[1].alpha)
    for _ = 1, 3 do
      actionbars.fade(look({ fadeBar1 = true }))
      assert.are.equal(1, main[1].alpha)
    end
    actionbars.fade(look({ fadeBar1 = true }))
    assert.are.equal(0.25, main[1].alpha)
  end)

  it("keeps a bar shown after a click with the mouse moving on it, which the client takes for a leave", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true }))
    stub.hook(1430, "ONMOUSEOVER")
    stub.hook(1430, "ONCLICK", 65)
    stub.mouse.x = stub.mouse.x + 20
    stub.hook(1430, "ONMOUSELEAVE")
    framesAfterTick()
    framesAfterTick()
    assert.are.equal(1, stub.bars[1430][1].alpha)
    -- The client finds the mouse on the bar again before the hold ends.
    stub.hook(1430, "ONMOUSEOVER")
    for _ = 1, 5 do
      actionbars.fade(look({ fadeBar1 = true }))
      framesAfterTick()
    end
    assert.are.equal(1, stub.bars[1430][1].alpha)
  end)

  it("keeps a bar shown when the client drops its hover under a still mouse, until the mouse moves off it", function()
    local stub = loadActionBars(1430)
    local main, faded = stub.bars[1430], look({ fadeBar1 = true })
    actionbars.fade(faded)
    -- A press on a slot can come as soon as the mouse is on it. Without one, the mouse has rested there first.
    for _, cause in ipairs({ "press", "rest" }) do
      stub.mouse.x = stub.mouse.x + 1
      stub.hook(1430, "ONMOUSEOVER")
      if cause == "press" then
        stub.hook(1430, "ONCLICK", 65)
      else
        framesAfterTick()
      end
      stub.hook(1430, "ONMOUSELEAVE")
      for _ = 1, 5 do
        actionbars.fade(faded)
        framesAfterTick()
      end
      assert.are.equal(1, main[1].alpha)
      stub.mouse.x = stub.mouse.x + 1
      actionbars.fade(faded)
      assert.are.equal(0.25, main[1].alpha)
    end
  end)

  it("fades a bar the mouse left for another right after a click, with the mouse at rest on the other", function()
    local stub = loadActionBars(1430, 1670)
    local faded = look({ fadeBar1 = true, fadeBar2 = true })
    actionbars.fade(faded)
    stub.hook(1430, "ONMOUSEOVER")
    stub.hook(1430, "ONCLICK", 65)
    stub.mouse.y = stub.mouse.y - 40
    stub.hook(1430, "ONMOUSELEAVE")
    stub.hook(1670, "ONMOUSEOVER")
    for _ = 1, 4 do
      framesAfterTick()
      actionbars.fade(faded)
    end
    assert.are.same({ 0.25, 1 }, { stub.bars[1430][1].alpha, stub.bars[1670][1].alpha })
  end)

  it("fades a bar the mouse flicked off and stopped beside, with the client a frame late to say so", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true }))
    stub.hook(1430, "ONMOUSEOVER")
    framesAfterTick()
    stub.mouse.x = stub.mouse.x + 400
    actionbars.keepFaded()
    stub.hook(1430, "ONMOUSELEAVE")
    assert.are.equal(0.25, stub.bars[1430][1].alpha)
  end)

  it("fades a hovered bar again on the tick after the mouse left it without a leave hook", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true }))
    stub.hook(1430, "ONMOUSEOVER", 65)
    actionbars.fade(look({ fadeBar1 = true }))
    assert.are.equal(1, stub.bars[1430][1].alpha)
    getmetatable(stub.bars[1430][65]).__index.isMouseOver = false
    actionbars.fade(look({ fadeBar1 = true }))
    assert.are.equal(0.25, stub.bars[1430][1].alpha)
  end)

  it(
    "keeps the main bar shown while the mouse stays on its lock, which the root stops reporting once clicked",
    function()
      local stub = loadActionBars(1430)
      actionbars.fade(look({ fadeBar1 = true }))
      stub.hook(1430, "ONMOUSEOVER")
      stub.hook(1430, "ONMOUSEOVER", 270)
      getmetatable(stub.bars[1430][0]).__index.isMouseOver = false
      actionbars.fade(look({ fadeBar1 = true }))
      assert.are.equal(1, stub.bars[1430][1].alpha)
    end
  )

  it("fades the window frame and stat bars again from the alpha the client gives them on lock and unlock", function()
    local stub = loadActionBars(1430)
    local background, border, stat = stub.window[70].children[1], stub.window[71].children[1], stub.bars[1430][9]
    actionbars.fade(look({ fadeBar1 = true, barOpacity1 = 0 }))
    framesAfterTick()
    -- The client sets the frame opaque between server ticks, as locking the interface does.
    background.alpha, border.alpha, stat.children[1].alpha = 0.8, 1, 1
    actionbars.keepFaded()
    assert.are.same({ 0, 0, 0 }, { background.alpha, border.alpha, stat.children[1].alpha })
    stub.hook(1430, "ONMOUSEOVER")
    assert.are.same({ 0.8, 1, 1 }, { background.alpha, border.alpha, stat.children[1].alpha })
  end)

  it("fades the main bar's stat bars again after a window resize rebuilds them", function()
    local stub = loadActionBars(1430)
    local main = stub.bars[1430]
    actionbars.fade(look({ fadeBar1 = true }))
    framesAfterTick()
    main[9].children[1].alpha = 1
    stub.topData.hooks.ONRESIZE()
    actionbars.keepFaded()
    assert.are.equal(0.25, main[9].children[1].alpha)
  end)

  it("fades a stat bar again on the frame after a click on it, which has the client build it again", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true, barOpacity1 = 0, hoverBar1 = false }))
    framesAfterTick()
    for _, staticID in ipairs({ 9, 16, 22, 57 }) do
      local built = stub.bars[1430][staticID].children[1]
      built.alpha = 1
      actionbars.keepFaded()
      assert.are.equal(0, built.alpha)
    end
  end)

  it("holds a bar at 0% while the client keeps alphas in a byte, shows it at full on hover and restores it", function()
    local stub = loadActionBars(1430)
    stub.roundAlpha = true
    local main = stub.bars[1430]
    local faded = look({ fadeBar1 = true, barOpacity1 = 0 })
    actionbars.fade(faded)
    framesAfterTick()
    actionbars.fade(faded)
    framesAfterTick()
    stub.writes = 0
    actionbars.fade(faded)
    framesAfterTick()
    assert.are.equal(0, stub.writes)
    local half = math.floor(0.5 * 255) / 255
    stub.hook(1430, "ONMOUSEOVER")
    assert.are.same({ 1, half, false }, { main[1].alpha, main[62].alpha, main[63].hidden })
    stub.hook(1430, "ONMOUSELEAVE")
    actionbars.fade(look())
    assert.are.same({ 1, half, false }, { main[1].alpha, main[62].alpha, main[63].hidden })
  end)

  it("fades the rest of a bar from their own alphas when the client resets only its root", function()
    local stub = loadActionBars(1430)
    local main = stub.bars[1430]
    actionbars.fade(look({ fadeBar1 = true }))
    getmetatable(main[0]).__index.alpha = 1
    actionbars.fade(look({ fadeBar1 = true }))
    assert.are.same({ 0.25, 0.125, true }, { main[0].alpha, main[62].alpha, main[63].hidden })
    actionbars.fade(look())
    assert.are.same({ 1, 0.5, false }, { main[0].alpha, main[62].alpha, main[63].hidden })
  end)

  it("keeps a bar's fade while its interface is unreadable and restores it once it is read again", function()
    local stub = loadActionBars(1430)
    local main = stub.bars[1430]
    actionbars.fade(look({ fadeBar1 = true }))
    stub.bars[1430] = nil
    actionbars.fade(look({ fadeBar1 = true }))
    stub.bars[1430] = main
    actionbars.fade(look())
    assert.are.same({ 1, 0.5, false }, { main[0].alpha, main[62].alpha, main[63].hidden })
  end)

  it("skips a bar that is not open, and fades a bar on the tick it opens or after the client rebuilds it", function()
    local stub = loadActionBars(1430)
    actionbars.fade(look({ fadeBar1 = true, fadeBar2 = true }))
    stub.load(1670)
    local main = stub.load(1430)
    actionbars.fade(look({ fadeBar1 = true, fadeBar2 = true }))
    assert.are.same({ 0.25, 0.25, true }, { stub.bars[1670][1].alpha, main[1].alpha, main[63].hidden })
  end)

  it(
    "makes no writes on a steady tick, reads five components on frames long after it, and none while no bar fades",
    function()
      local stub = loadActionBars(1430)
      actionbars.fade(look())
      actionbars.keepFaded()
      assert.are.same({ 0, 0 }, { stub.lookups, stub.writes })
      actionbars.fade(look({ fadeBar1 = true }))
      framesAfterTick()
      stub.writes = 0
      actionbars.fade(look({ fadeBar1 = true }))
      framesAfterTick()
      assert.are.equal(0, stub.writes)
      stub.lookups = 0
      actionbars.keepFaded()
      assert.are.equal(5, stub.lookups)
    end
  )
end)
