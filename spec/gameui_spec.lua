_G.log = function() end
_G.var = { VarPlayer = {} }
local actionbars = require("src/game/actionbars")
local adapter = require("src/game/adapter")
local bookfilter = require("src/game/bookfilter")
local bossparts = require("src/game/bossparts")
local gameribbon = require("src/game/gameribbon")
local gameui = require("src/game/gameui")
local groupwindow = require("src/game/groupwindow")
local interfaces = require("src/game/interfaces")
local windowskin = require("src/game/windowskin")

-- Appearance settings that leave the game's windows and action bars alone.
local LOOK = { restyleWindows = false }

-- Runs n rendered frames, 1 when nil, at fps a second, 30 when nil.
local function frames(n, fps)
  for _ = 1, n or 1 do
    gameui.onFrame({ timeDeltaSecs = 1 / (fps or 30) })
  end
end

-- Interface 1490 as the client builds it: static components, :26 holding a dynamic border sprite and :25 a
-- dynamic background sprite. rebuild() replaces both sprites with new opaque ones, as the client does.
local function loadTargetPanel()
  local border = { alpha = 1, categoryID = 0, dynamicID = 0 }
  local background = { alpha = 1, categoryID = 0, dynamicID = 0 }
  local panel = {
    [0] = { alpha = 1 },
    [21] = { alpha = 1 },
    [25] = {
      alpha = 1,
      IterateDynamicComponents = function(_, fn)
        fn(background)
      end,
    },
    [29] = { alpha = 1 },
    [26] = {
      alpha = 0.5,
      IterateDynamicComponents = function(_, fn)
        fn(border)
      end,
    },
  }
  _G.ui = {
    Interfaces = {
      lookups = 0,
      GetComponent = function(self, interfaceID, staticID, categoryID)
        self.lookups = self.lookups + 1
        if interfaceID ~= 1490 then
          return nil
        end
        if categoryID == nil then
          return panel[staticID]
        end
        if staticID == 25 then
          return background
        end
      end,
    },
  }
  local function rebuild()
    border = { alpha = 1, categoryID = 0, dynamicID = 0 }
    background = { alpha = 1, categoryID = 0, dynamicID = 0 }
    return border, background
  end
  return panel, border, rebuild
end

describe("gameui.apply holding the target panel", function()
  it("makes every panel component transparent, again after a reload, and restores original alphas", function()
    local panel, border = loadTargetPanel()
    gameui.apply(LOOK, nil, { targetPanel = true })
    assert.are.same({ 0, 0, 0, 0 }, { panel[0].alpha, panel[21].alpha, panel[26].alpha, border.alpha })

    panel = loadTargetPanel()
    gameui.apply(LOOK, nil, { targetPanel = true })
    assert.are.equal(0, panel[21].alpha)

    gameui.apply(LOOK, nil, { targetPanel = false })
    assert.are.same({ 1, 1, 0.5 }, { panel[0].alpha, panel[21].alpha, panel[26].alpha })
  end)

  it("puts every other part back when one fails to go back", function()
    local parts, restores, back = { groupwindow, actionbars, gameribbon, windowskin, bookfilter }, {}, 0
    for i, part in ipairs(parts) do
      restores[i] = part.restore
      function part.restore()
        back = back + 1
        error("gone")
      end
    end
    finally(function()
      for i, part in ipairs(parts) do
        part.restore = restores[i]
      end
    end)
    gameui.restore()
    assert.are.equal(#parts, back)
  end)

  it("makes rebuilt border and background sprites transparent on the next frame", function()
    local panel, _, rebuild = loadTargetPanel()
    gameui.apply(LOOK, nil, { targetPanel = true })
    local border, background = rebuild()
    frames()
    assert.are.same({ 0, 0, 0 }, { panel[21].alpha, border.alpha, background.alpha })
    gameui.apply(LOOK, nil, { targetPanel = false })
  end)

  it("leaves the padlock as the game shows it while asked, and holds it with the rest once not", function()
    local panel = loadTargetPanel()
    local function alphas(hides)
      gameui.apply(LOOK, nil, hides)
      return { panel[0].alpha, panel[26].alpha, panel[29].alpha }
    end
    assert.are.same({ 0, 0, 1 }, alphas({ targetPanel = true, targetLock = false }))
    assert.are.same({ 0, 0, 0 }, alphas({ targetPanel = true, targetLock = true }))
    assert.are.same({ 0, 0, 1 }, alphas({ targetPanel = true, targetLock = false }))
    assert.are.same({ 1, 0.5, 1 }, alphas({ targetPanel = false, targetLock = true }))
  end)

  it("makes no client reads on a frame while the panel is shown", function()
    loadTargetPanel()
    frames()
    assert.are.equal(0, ui.Interfaces.lookups)
  end)

  it("hides a dynamic child whose ids cannot be read", function()
    local panel, border = loadTargetPanel()
    setmetatable(border, {
      __index = function(_, field)
        error("no field " .. field)
      end,
    })
    border.categoryID = nil
    border.dynamicID = nil
    gameui.apply(LOOK, nil, { targetPanel = true })
    assert.are.equal(0, border.alpha)
    gameui.apply(LOOK, nil, { targetPanel = false })
    assert.are.equal(1, panel[0].alpha)
  end)
end)

describe("gameui.apply over the game's windows", function()
  it("hands them the look, their own styles, the worn weapon's style and which it holds transparent", function()
    loadTargetPanel()
    local apply, given = windowskin.apply, nil
    windowskin.apply = function(...)
      given = { ... }
    end
    local styles = {}
    gameui.apply(LOOK, styles, { bossTimer = true }, "magic")
    windowskin.apply = apply
    assert.are.same({ LOOK, styles, "magic", { GROUP_LIST_WINDOW = false, BOSS_TIMER_WINDOW = true } }, given)
    gameui.apply(LOOK, styles, {})
  end)
end)

-- Interface 764 as the client builds it: the root, the time label :5 and the spark's glow :19.
local function loadCastBar()
  local bar = { [0] = { alpha = 1 }, [5] = { alpha = 1 }, [19] = { alpha = 1, hidden = false } }
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, categoryID)
        if interfaceID == 764 and categoryID == nil then
          return bar[staticID]
        end
      end,
    },
  }
  return bar
end

describe("gameui.apply holding the cast bar", function()
  it("hides the spark's glow, whose alpha the client animates, and restores it", function()
    local bar = loadCastBar()
    gameui.apply(LOOK, nil, { castBar = true })
    bar[19].alpha = 1
    frames()
    assert.are.same({ 0, true }, { bar[0].alpha, bar[19].hidden })
    gameui.apply(LOOK, nil, { castBar = false })
    assert.are.same({ 1, false }, { bar[0].alpha, bar[19].hidden })
  end)

  it("shows a glow again that the client had hidden at first and showed while it was held", function()
    local bar = loadCastBar()
    bar[19].hidden = true
    gameui.apply(LOOK, nil, { castBar = true })
    bar[0].alpha, bar[5].alpha, bar[19].hidden = 1, 1, false
    frames()
    assert.is_true(bar[19].hidden)
    gameui.apply(LOOK, nil, { castBar = false })
    assert.is_false(bar[19].hidden)
  end)
end)

-- Interface 284 with a static root and a buff in slot :19, as the client builds it. fill(staticID) gives a
-- slot new shown, opaque children holding a buff, as the client does when a buff fills it.
local function loadBuffBar()
  local bar = { root = { alpha = 1 }, slots = {} }
  local statics = { [0] = bar.root }
  function bar.fill(staticID)
    local children = {}
    for dynamic = 0, 3 do
      children[dynamic] = { alpha = 1, hidden = false, categoryID = 0, dynamicID = dynamic }
    end
    children[0].spriteID, children[1].content = 30093, "6m"
    bar.slots[staticID] = children
    statics[staticID] = statics[staticID]
      or {
        alpha = 1,
        IterateDynamicComponents = function(_, fn)
          for dynamic = 0, 3 do
            fn(bar.slots[staticID][dynamic])
          end
        end,
      }
    return children
  end
  bar.fill(19)
  bar.interfaces = {
    lookups = 0,
    GetComponent = function(self, interfaceID, staticID, _, dynamicID)
      self.lookups = self.lookups + 1
      if interfaceID ~= 284 then
        return nil
      end
      if dynamicID == nil then
        return statics[staticID]
      end
      return bar.slots[staticID] and bar.slots[staticID][dynamicID]
    end,
  }
  _G.ui = { Interfaces = bar.interfaces }
  return bar
end

describe("gameui.apply holding the buff bars", function()
  it("hides slot icons, makes the rest transparent, and restores both when turned off", function()
    local bar = loadBuffBar()
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    local slot = bar.slots[19]
    assert.are.same(
      { 0, true, false, 0, true, 0 },
      { bar.root.alpha, slot[0].hidden, slot[1].hidden, slot[1].alpha, slot[2].hidden, slot[3].alpha }
    )
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
    assert.are.same(
      { 1, false, 1, false, 1 },
      { bar.root.alpha, slot[0].hidden, slot[1].alpha, slot[2].hidden, slot[3].alpha }
    )
  end)

  it("holds each bar on its own, leaving the buff bar shown while only the debuff bar is held", function()
    local bar = loadBuffBar()
    gameui.apply(LOOK, nil, { buffs = false, debuffs = true })
    assert.are.same({ 1, false }, { bar.root.alpha, bar.slots[19][0].hidden })
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    gameui.apply(LOOK, nil, { buffs = false, debuffs = true })
    assert.are.same({ 1, false }, { bar.root.alpha, bar.slots[19][0].hidden })
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
  end)

  it("leaves an icon the client hid hidden when restoring", function()
    local bar = loadBuffBar()
    local slot = bar.fill(20)
    slot[0].hidden, slot[2].hidden = true, true
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
    assert.are.same({ true, true, false }, { slot[0].hidden, slot[2].hidden, bar.slots[19][0].hidden })
  end)

  it("hides a slot again once the client fills it up to 0.2 s or 4 frames after a tick, at any frame rate", function()
    for _, fps in ipairs({ 10, 30, 60, 144 }) do
      local bar = loadBuffBar()
      gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
      frames(fps, fps)
      gameui.watch()
      frames(math.max(4, fps // 5), fps)
      local slot = bar.fill(19)
      frames(1, fps)
      assert.are.same({ true, 0, true, 0 }, { slot[0].hidden, slot[1].alpha, slot[2].hidden, slot[3].alpha })
      gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
    end
  end)

  it("says once that a held bar filled a slot, and not for one it left as it was", function()
    local bar = loadBuffBar()
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    gameui.watch()
    frames()
    assert.is_false(gameui.filled())
    bar.fill(20)
    frames()
    assert.are.same({ true, false }, { gameui.filled(), gameui.filled() })
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
  end)

  it("hides a slot a potion fills several slots past the last buff", function()
    local bar = loadBuffBar()
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    adapter.buffReads()
    gameui.watch()
    local slot = bar.fill(26)
    frames()
    assert.is_true(slot[0].hidden)
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
  end)

  it("makes no client reads on a frame while the bars are shown or long after a tick", function()
    local bar = loadBuffBar()
    gameui.watch()
    frames()
    assert.are.equal(0, bar.interfaces.lookups)
    gameui.apply(LOOK, nil, { buffs = true, debuffs = true })
    frames(20)
    bar.interfaces.lookups = 0
    frames()
    assert.are.equal(0, bar.interfaces.lookups)
    gameui.apply(LOOK, nil, { buffs = false, debuffs = false })
  end)
end)

describe("gameui.apply holding every interface RuneUI stands in for", function()
  local ALL = { targetPanel = true, bossBar = true, buffs = true, debuffs = true, castBar = true }
  -- The interfaces those hold, each with its highest static.
  local HELD = {
    [1490] = 80,
    [764] = interfaces.CAST_BAR_LAST_STATIC,
    [284] = 80,
    [291] = 60,
    [bossparts.MAIN.id] = bossparts.MAIN.last,
    [bossparts.SECOND.id] = bossparts.SECOND.last,
    [bossparts.ICON_BAR.id] = bossparts.ICON_BAR.lastStatic,
  }
  for _, overlay in ipairs(bossparts.OVERLAYS) do
    HELD[overlay.id] = overlay.last
  end

  -- Loads them all in full, each static with a dynamic child no hold watches. Returns the statics and children by
  -- interface and static, with writes counting what is written to them and lookups the statics asked for.
  local function loadAll()
    local all = { statics = {}, children = {}, writes = 0, lookups = 0 }
    local function part(fields)
      return setmetatable({}, {
        __index = fields,
        __newindex = function(_, field, value)
          all.writes = all.writes + 1
          fields[field] = value
        end,
      })
    end
    for interfaceID, last in pairs(HELD) do
      all.statics[interfaceID], all.children[interfaceID] = {}, {}
      for staticID = 0, last do
        local child = part({ alpha = 1, categoryID = 0, dynamicID = 7 })
        all.children[interfaceID][staticID] = child
        all.statics[interfaceID][staticID] = part({
          alpha = 1,
          hidden = false,
          visibleGlobal = true,
          IterateDynamicComponents = function(_, fn)
            fn(child)
          end,
        })
      end
    end
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, categoryID)
          all.lookups = all.lookups + 1
          return categoryID == nil and all.statics[interfaceID] and all.statics[interfaceID][staticID] or nil
        end,
      },
    }
    return all
  end

  after_each(function()
    gameui.apply(LOOK, nil, {})
  end)

  -- Shows the last static of each interface and a child of the one before, which no hold watches, and runs ticks server
  -- ticks. Returns the interfaces that still show either.
  local function shownAfter(all, ticks)
    for interfaceID, last in pairs(HELD) do
      all.statics[interfaceID][last].alpha = 1
      all.children[interfaceID][last - 1].alpha = 1
    end
    for _ = 1, ticks do
      gameui.apply(LOOK, nil, ALL)
    end
    local shown = {}
    for interfaceID, last in pairs(HELD) do
      if all.statics[interfaceID][last].alpha ~= 0 or all.children[interfaceID][last - 1].alpha ~= 0 then
        shown[#shown + 1] = interfaceID
      end
    end
    return shown
  end

  it("fades what the game draws on one once it has loaded, or loaded again, on the next tick", function()
    local all = loadAll()
    gameui.apply(LOOK, nil, ALL)
    gameui.onFrame({ timeDeltaSecs = 0.03 })
    assert.are.same({}, shownAfter(all, 1))
    for interfaceID, last in pairs(HELD) do
      for staticID = 0, last do
        all.statics[interfaceID][staticID].alpha = 1
      end
    end
    gameui.onFrame({ timeDeltaSecs = 0.03 })
    assert.are.same({}, shownAfter(all, 1))
  end)

  it(
    "fades what the game shows on one later within 10 ticks, reading a few parts and writing nothing on each",
    function()
      local all = loadAll()
      for _ = 1, 3 do
        gameui.apply(LOOK, nil, ALL)
      end
      assert.are.same({}, shownAfter(all, 10))
      all.writes, all.lookups = 0, 0
      gameui.apply(LOOK, nil, ALL)
      assert.are.equal(0, all.writes)
      -- Ten statics of each of the 11 interfaces, and those each has watched.
      assert.is_true(all.lookups < 150, all.lookups .. " lookups")
    end
  )
end)
