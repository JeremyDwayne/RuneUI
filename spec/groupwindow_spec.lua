_G.log = function() end
_G.var = { VarPlayer = {} }
local groupwindow = require("src/game/groupwindow")

-- The group window 1519 with its base :11, its member list :3 holding the title and two rows' lifepoints labels, and
-- the line over its buttons :8, in the window frame 1477 from :523 to :532 with a background :524 holding a sprite.
local function loadGroupWindow()
  local function child(dynamicID)
    return { alpha = 1, categoryID = 0, dynamicID = dynamicID }
  end
  local labels = { [0] = child(0), [23] = child(23), [46] = child(46) }
  local fill, line = child(0), child(0)
  -- Each member row's click area, as the client has it.
  local areas = { [0] = { clickthrough = true }, [1] = { clickthrough = true } }
  local function holding(children)
    return {
      alpha = 1,
      IterateDynamicComponents = function(_, fn)
        for _, c in pairs(children) do
          fn(c)
        end
      end,
    }
  end
  local window = {
    [11] = { alpha = 1 },
    [3] = holding(labels),
    [8] = holding({ line }),
    [20] = { alpha = 0.5 },
    [18] = { alpha = 1, hidden = false },
    [30] = { alpha = 1, hidden = false },
  }
  local frame = { [523] = { alpha = 1 }, [524] = holding({ fill }), [528] = { alpha = 1 }, [533] = { alpha = 1 } }
  _G.ui = {
    Interfaces = {
      lookups = 0,
      GetComponent = function(self, interfaceID, staticID, categoryID, dynamicID)
        self.lookups = self.lookups + 1
        local statics = interfaceID == 1519 and window or interfaceID == 1477 and frame or {}
        if categoryID == nil then
          return statics[staticID]
        end
        local children = { [1] = areas, [3] = labels, [8] = { [0] = line } }
        return interfaceID == 1519 and children[staticID] and children[staticID][dynamicID] or nil
      end,
    },
  }
  return window, frame, labels, fill, areas, line
end

describe("groupwindow.hold", function()
  -- The rows of two members, as src/game/adapter reads them.
  local TWO = { { last = 23 }, { last = 46 } }

  it("makes the window, its rows and its frame transparent, and restores each one's alpha", function()
    local window, frame, labels, fill = loadGroupWindow()
    assert.is_false(groupwindow.isHeld())
    groupwindow.hold(true, TWO, true, true)
    assert.is_true(groupwindow.isHeld())
    assert.is_false(window[18].hidden)
    -- The list tabs, which the client places inside strip 10 wherever that is, are hidden throughout, and so
    -- are the frame's border and the parts beside its content.
    assert.is_true(window[30].hidden)
    assert.is_true(frame[528].hidden)
    assert.is_nil(frame[523].hidden)
    assert.is_nil(frame[533].hidden)
    groupwindow.hold(true, TWO, true)
    assert.are.same({ 0, 0, 0, 0 }, { window[11].alpha, window[20].alpha, labels[0].alpha, labels[46].alpha })
    assert.are.same({ 0, 0, 0, 1 }, { frame[523].alpha, frame[528].alpha, fill.alpha, frame[533].alpha })
    assert.is_true(window[18].hidden)
    assert.is_nil(window[3].hidden)
    groupwindow.hold(false)
    assert.is_false(window[18].hidden)
    assert.is_false(window[30].hidden)
    assert.is_false(frame[528].hidden)
    assert.are.same({ 1, 0.5, 1, 1 }, { window[11].alpha, window[20].alpha, labels[46].alpha, fill.alpha })
    assert.is_false(groupwindow.isHeld())
  end)

  it("leaves a closed window's frame parts shown, transparent only, as the client insets by them on opening", function()
    local _, frame = loadGroupWindow()
    groupwindow.hold(true, {}, false)
    assert.are.same({ false, 0 }, { frame[528].hidden == true, frame[528].alpha })
    groupwindow.hold(true, TWO, true, true)
    assert.is_true(frame[528].hidden)
    groupwindow.hold(true, {}, false)
    assert.are.same({ false, 0 }, { frame[528].hidden, frame[528].alpha })
    groupwindow.hold(false)
  end)

  it("hides the Ready button's strip, and the icon buttons' strips while the sidebar has no tile over them", function()
    local window = loadGroupWindow()
    window[0], window[10] = { hidden = false }, { hidden = false }
    local function hidden()
      return { window[0].hidden, window[10].hidden, window[18].hidden }
    end
    groupwindow.hold(true, TWO, true, true)
    assert.are.same({ true, false, false }, hidden())
    groupwindow.hold(true, {}, false, false)
    assert.are.same({ true, true, true }, hidden())
    groupwindow.hold(false)
    assert.are.same({ false, false, false }, hidden())
  end)

  it("shows a strip again that the client showed while it was held, such as on joining a group", function()
    local window = loadGroupWindow()
    window[0] = { hidden = true }
    groupwindow.hold(true, {}, true, true)
    window[0].hidden = false
    groupwindow.hold(true, TWO, true, true)
    assert.is_true(window[0].hidden)
    groupwindow.hold(false)
    assert.is_false(window[0].hidden)
  end)

  it("forgets a strip it hid once let go while the window is unloaded", function()
    local window = loadGroupWindow()
    window[0] = { hidden = false }
    groupwindow.hold(true, {}, true, true)
    window[0] = nil
    groupwindow.hold(false)
    -- The window loads again with the strip hidden by the client.
    window[0] = { hidden = true }
    groupwindow.hold(true, {}, true, true)
    groupwindow.hold(false)
    assert.is_true(window[0].hidden)
  end)

  it("fades the base, title and line the client shows in a window that lists no one, each on the next frame", function()
    local window, _, labels, _, _, line = loadGroupWindow()
    groupwindow.hold(true, {}, true, true)
    for _, drawn in ipairs({ labels[0], line, window[11] }) do
      drawn.alpha = 1
      groupwindow.keep()
      assert.are.equal(0, drawn.alpha)
    end
    groupwindow.hold(false)
    assert.are.same({ 1, 1 }, { labels[0].alpha, line.alpha })
  end)

  it("fades the sprites the client puts on the frame as the window opens, on the same frame", function()
    local _, frame, _, fill = loadGroupWindow()
    frame[523].visibleGlobal = false
    groupwindow.hold(true, {}, false)
    groupwindow.keep()
    fill.alpha = 1
    frame[523].visibleGlobal = true
    groupwindow.keep()
    assert.are.equal(0, fill.alpha)
    groupwindow.hold(false)
    assert.are.equal(1, fill.alpha)
  end)

  it("lets clicks pass the window's frame but not its rows or buttons, and puts each back", function()
    local window, frame, _, _, areas = loadGroupWindow()
    local function writes()
      local n = 0
      for _, c in ipairs({ frame[523], window[18], areas[0], areas[1] }) do
        n = n + c.writes
      end
      return n
    end
    -- Counts each clickthrough write on a component the client has at value.
    local function counted(c, value)
      local state = { clickthrough = value }
      c.writes = 0
      return setmetatable(c, {
        __index = state,
        __newindex = function(self, key, to)
          if key == "clickthrough" then
            rawset(self, "writes", self.writes + 1)
            state.clickthrough = to
          else
            rawset(self, key, to)
          end
        end,
      })
    end
    counted(frame[523], false)
    -- The strip that holds strip 18 is sized over the screen, so it has to go on passing clicks.
    window[10] = counted({}, true)
    counted(window[18], false)
    areas[0].clickthrough, areas[1].clickthrough = nil, nil
    counted(areas[0], true)
    counted(areas[1], true)
    groupwindow.hold(true, TWO, true, true)
    assert.are.same({ true, false, false, false }, {
      frame[523].clickthrough,
      window[18].clickthrough,
      areas[0].clickthrough,
      areas[1].clickthrough,
    })
    assert.are.equal(3, writes())
    assert.are.same({ true, 0 }, { window[10].clickthrough, window[10].writes })
    groupwindow.hold(true, TWO, true, true)
    assert.are.equal(3, writes())
    -- The client puts the frame back, as on a rebuild.
    frame[523].clickthrough = false
    groupwindow.hold(true, TWO, true, true)
    assert.is_true(frame[523].clickthrough)
    groupwindow.hold(false)
    assert.are.same({ false, false, true, true }, {
      frame[523].clickthrough,
      window[18].clickthrough,
      areas[0].clickthrough,
      areas[1].clickthrough,
    })
  end)

  it("makes a row transparent again on the frame after the client shows it, for any listed member", function()
    local window, _, labels = loadGroupWindow()
    groupwindow.hold(true, TWO)
    labels[46].alpha = 1
    window[20].alpha = 1
    groupwindow.keep()
    assert.are.same({ 0, 0 }, { labels[46].alpha, window[20].alpha })
    groupwindow.restore()
    assert.are.same({ 1, 0.5 }, { labels[46].alpha, window[20].alpha })
  end)

  it("sees a row the client shows again after a member goes offline, whose own row is shorter", function()
    local _, _, labels = loadGroupWindow()
    labels[39] = { categoryID = 0, dynamicID = 39, alpha = 1 }
    groupwindow.hold(true, TWO)
    groupwindow.hold(true, { { last = 16 }, { last = 39 } })
    labels[39].alpha = 1
    groupwindow.keep()
    assert.are.equal(0, labels[39].alpha)
    groupwindow.restore()
  end)

  it("writes only the parts the client showed again, leaving one already transparent alone", function()
    local window, _, labels = loadGroupWindow()
    groupwindow.hold(true, TWO)
    local base, writes = window[11], 0
    window[11] = setmetatable({}, {
      __index = base,
      __newindex = function(_, field, value)
        writes = writes + 1
        base[field] = value
      end,
    })
    labels[46].alpha = 1
    groupwindow.keep()
    assert.are.equal(0, labels[46].alpha)
    assert.are.equal(0, writes)
    groupwindow.restore()
    assert.are.same({ 1, 1 }, { base.alpha, labels[46].alpha })
  end)

  it("makes no client reads on a frame while the window is not held", function()
    loadGroupWindow()
    groupwindow.keep()
    assert.are.equal(0, ui.Interfaces.lookups)
  end)
end)
