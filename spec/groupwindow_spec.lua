_G.log = function() end
_G.var = { VarPlayer = {} }
local groupwindow = require("src/game/groupwindow")

-- The group window 1519 with its base :11 and its member list :3 holding the title and two rows' lifepoints
-- labels, in the window frame 1477 from :523 to :532 with a background :524 holding a sprite.
local function loadGroupWindow()
  local function child(dynamicID)
    return { alpha = 1, categoryID = 0, dynamicID = dynamicID }
  end
  local labels = { [0] = child(0), [23] = child(23), [46] = child(46) }
  local fill = child(0)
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
        if interfaceID == 1519 and staticID == 1 then
          return areas[dynamicID]
        end
        return interfaceID == 1519 and staticID == 3 and labels[dynamicID] or nil
      end,
    },
  }
  return window, frame, labels, fill, areas
end

describe("groupwindow.placeRows", function()
  -- The group window's click area layer at 104, 250 with two rows' click areas, counting SetPos calls.
  local function loadRows()
    local moves = 0
    local function area(y)
      return {
        x = 5,
        y = y,
        width = 247,
        height = 38,
        SetPos = function(self, x, to)
          moves = moves + 1
          self.x, self.y = x, to
        end,
        SetSize = function(self, w, h)
          self.width, self.height = w, h
        end,
      }
    end
    local rows = { [0] = area(17), [1] = area(55) }
    _G.ui = {
      Interfaces = {
        GetComponent = function(_, interfaceID, staticID, categoryID, dynamicID)
          if interfaceID ~= 1519 or staticID ~= 1 then
            return nil
          end
          if categoryID == nil then
            return { xyGlobal = { x = 104, y = 250 } }
          end
          return rows[dynamicID]
        end,
      },
    }
    return rows, function()
      return moves
    end
  end

  it("puts each row's click area on its box, writes nothing once there, and puts it back", function()
    local rows, moves = loadRows()
    local boxes = { { x = 300, y = 500, w = 84, h = 40 }, false }
    groupwindow.place(boxes, 2)
    assert.are.same({ 196, 250, 84, 40 }, { rows[0].x, rows[0].y, rows[0].width, rows[0].height })
    assert.are.same({ 5, 55 }, { rows[1].x, rows[1].y })
    groupwindow.place(boxes, 2)
    assert.are.equal(1, moves())
    -- The client puts the row back, as on a rebuild.
    rows[0].x = 5
    groupwindow.place(boxes, 2)
    assert.are.equal(196, rows[0].x)
    groupwindow.place(nil, 0)
    assert.are.same({ 5, 17, 247, 38 }, { rows[0].x, rows[0].y, rows[0].width, rows[0].height })
    groupwindow.place(nil, 0)
    assert.are.equal(3, moves())
  end)

  it(
    "puts a row the client lays out again back on its box on the next frame, reading one value while it holds",
    function()
      local rows = loadRows()
      groupwindow.place({ { x = 300, y = 500, w = 84, h = 40 }, false }, 2)
      groupwindow.keep()
      assert.are.equal(196, rows[0].x)
      -- The client lays the window out again between server ticks.
      rows[0].x, rows[0].y = 5, 17
      groupwindow.keep()
      assert.are.same({ 196, 250 }, { rows[0].x, rows[0].y })
      groupwindow.place(nil, 0)
    end
  )
end)

-- Serves frame as interface 1477's statics and window as 1519's.
local function serve(frame, window)
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, categoryID)
        return categoryID == nil and (interfaceID == 1477 and frame or interfaceID == 1519 and window or {})[staticID]
          or nil
      end,
    },
  }
end

local function boxOf(c)
  return { c.x, c.y, c.width, c.height }
end

-- A game component the client lays out in parent: pos is { x, y, xParentPc, yParentPc, xSelfPc, ySelfPc } and
-- size { width, height, widthParentPc, heightParentPc }, offsets plus shares of the parent's size, less shares
-- of its own, 0 when left out. Its x, y, width, height and xyGlobal resolve on each read, so it follows its
-- parent. SetPos adds to moves.n.
local function laid(parent, pos, size, moves)
  local c = {}
  function c.SetPos(self, x, y, xParentPc, yParentPc, xSelfPc, ySelfPc)
    moves.n = moves.n + 1
    self.position = {
      x = x,
      y = y,
      xParentPc = xParentPc or 0,
      yParentPc = yParentPc or 0,
      xSelfPc = xSelfPc or 0,
      ySelfPc = ySelfPc or 0,
    }
  end
  function c.SetSize(self, width, height, widthParentPc, heightParentPc)
    self.size =
      { width = width, height = height, widthParentPc = widthParentPc or 0, heightParentPc = heightParentPc or 0 }
  end
  c:SetPos(pos[1], pos[2], pos[3], pos[4], pos[5], pos[6])
  c:SetSize(size[1], size[2], size[3], size[4])
  moves.n = 0
  return setmetatable(c, {
    __index = function(self, key)
      local at, box = rawget(self, "position"), rawget(self, "size")
      if box == nil then
        return nil
      elseif key == "width" then
        return math.floor(box.width + box.widthParentPc * parent.width)
      elseif key == "height" then
        return math.floor(box.height + box.heightParentPc * parent.height)
      elseif key == "x" then
        return math.floor(at.x + at.xParentPc * parent.width - at.xSelfPc * self.width)
      elseif key == "y" then
        return math.floor(at.y + at.yParentPc * parent.height - at.ySelfPc * self.height)
      elseif key == "xyGlobal" then
        return { x = parent.xyGlobal.x + self.x, y = parent.xyGlobal.y + self.y }
      end
    end,
  })
end

describe("groupwindow.spread", function()
  -- The window frame and the group window's layers, strips, two buttons and a list tab on a 1710 by 1041 screen,
  -- laid out as the client does: each layer fills its parent, strip 10 sits on the bottom edge and the buttons
  -- along the bottom of strip 18.
  local function loadLayers(moves)
    local screen = { width = 1710, height = 1041, xyGlobal = { x = 0, y = 0 } }
    local fill = { 0, 0, 1, 1 }
    local frame, window = {}, {}
    frame[523] = laid(screen, { 0, 511 }, { 262, 175 }, moves)
    frame[525] = laid(frame[523], { 4, 16 }, { -8, -20, 1, 1 }, moves)
    window[11] = laid(frame[525], { 0, 0 }, fill, moves)
    window[9] = laid(window[11], { 0, 0 }, fill, moves)
    window[5] = laid(window[9], { 0, 0 }, { 0, -33, 1, 1 }, moves)
    window[1] = laid(window[5], { 0, 0 }, fill, moves)
    window[10] = laid(window[9], { 0, 0, 0, 1, 0, 1 }, { 0, 30, 1, 0 }, moves)
    window[18] = laid(window[10], { 0, 0 }, fill, moves)
    window[20] = laid(window[18], { 3, -3, 0, 1, 0, 1 }, { 24, 24 }, moves)
    window[23] = laid(window[18], { 161, -3, 0, 1, 0, 1 }, { 24, 24 }, moves)
    window[30] = laid(window[10], { 215, 7 }, { 17, 17 }, moves)
    serve(frame, window)
    return frame, window
  end

  it("sizes each layer above the rows round the cells, taking in the column while it is hovered", function()
    local moves = { n = 0 }
    local frame, window = loadLayers(moves)
    local boxes = { { x = 300, y = 500, w = 84, h = 40 }, false, { x = 386, y = 500, w = 84, h = 40 } }
    local column = { x = 0, y = 316, w = 64, h = 120, tiles = {} }
    groupwindow.place(boxes, 3, column, true)
    assert.are.same({ -24, 292, 518, 272 }, boxOf(frame[523]))
    for _, c in ipairs({ frame[525], window[11], window[9], window[5], window[1] }) do
      assert.are.same({ 0, 0, 518, 272 }, boxOf(c))
    end
    -- A layer that fills its parent is there once the parent is, and keeps its own layout.
    assert.are.equal(3, moves.n)
    groupwindow.place(boxes, 3, column, true)
    assert.are.equal(3, moves.n)
    -- The client lays the window out again.
    frame[523]:SetSize(262, 175)
    groupwindow.place(boxes, 3, column, true)
    assert.are.equal(518, frame[523].width)
    -- A cell moves, then the cursor leaves the column.
    boxes[1].x = 600
    groupwindow.place(boxes, 3, column, true)
    assert.are.same({ -24, 292, 732, 272 }, boxOf(frame[523]))
    groupwindow.place(boxes, 3, column, false)
    assert.are.same({ 362, 476, 346, 88 }, boxOf(frame[523]))
    -- With no cell to go round it stays round the column.
    groupwindow.place({ false }, 1, column, false)
    assert.are.same({ -24, 292, 112, 168 }, boxOf(frame[523]))
    groupwindow.place(nil, 0)
    assert.are.same({ 0, 511, 262, 175 }, boxOf(frame[523]))
  end)

  it("leaves the window alone while a part's layout does not read, as it could not be put back", function()
    local moves = { n = 0 }
    local frame, window = loadLayers(moves)
    window[10].size = nil
    groupwindow.place(nil, 0, { x = 0, y = 0, w = 64, h = 64, tiles = {} })
    assert.are.equal(0, moves.n)
    assert.are.equal(262, frame[523].width)
  end)

  it("puts each layer, strip and button back as the client laid it out, still following its parent", function()
    local moves = { n = 0 }
    local frame, window = loadLayers(moves)
    local column = {
      x = 0,
      y = 300,
      w = 64,
      h = 68,
      band = { x = 0, y = 316, w = 64, h = 52 },
      tiles = {
        { text = "2/50", x = 6, y = 300, w = 52, h = 16 },
        { static = 20, x = 6, y = 316, w = 24, h = 24 },
        { static = 23, x = 34, y = 316, w = 24, h = 24 },
      },
    }
    groupwindow.place(nil, 0, column)
    local function screen(c)
      return { c.xyGlobal.x, c.xyGlobal.y, c.width, c.height }
    end
    assert.are.same({ 6, 316, 24, 24 }, screen(window[20]))
    assert.are.same({ 34, 316, 24, 24 }, screen(window[23]))
    groupwindow.place(nil, 0)
    assert.are.same({ 0, 511, 262, 175 }, boxOf(frame[523]))
    assert.are.same({ 4, 16, 254, 155 }, boxOf(frame[525]))
    assert.are.same({ 0, 125, 254, 30 }, boxOf(window[10]))
    assert.are.same({ 0, 0, 254, 30 }, boxOf(window[18]))
    assert.are.same({ 3, 3, 24, 24 }, boxOf(window[20]))
    assert.are.same({ 161, 3, 24, 24 }, boxOf(window[23]))
    local restored = moves.n
    groupwindow.place(nil, 0)
    assert.are.equal(restored, moves.n)
    -- The player resizes the window.
    frame[523]:SetSize(400, 300)
    assert.are.same({ 0, 250, 392, 30 }, boxOf(window[10]))
    assert.are.same({ 0, 0, 392, 30 }, boxOf(window[18]))
  end)

  it("sends a button whose tile goes back to the client's row, so none is left under another's tile", function()
    local moves = { n = 0 }
    local _, window = loadLayers(moves)
    local function screen(c)
      return { c.xyGlobal.x, c.xyGlobal.y, c.width, c.height }
    end
    local unfolded = {
      x = 0,
      y = 300,
      w = 64,
      h = 72,
      band = { x = 0, y = 316, w = 64, h = 56 },
      tiles = { { static = 20, x = 34, y = 316, w = 24, h = 24 }, { static = 23, x = 6, y = 344, w = 24, h = 24 } },
    }
    -- The folded column: Leave Group's tile alone, where the other button would land as its strip moves.
    local folded = {
      x = 0,
      y = 300,
      w = 36,
      h = 40,
      band = { x = 0, y = 306, w = 36, h = 28 },
      tiles = { { static = 23, x = 6, y = 306, w = 24, h = 24 } },
    }
    groupwindow.place(nil, 0, unfolded)
    assert.are.same({ 34, 316, 24, 24 }, screen(window[20]))
    groupwindow.place(nil, 0, folded)
    assert.are.same({ 6, 306, 24, 24 }, screen(window[23]))
    assert.is_true(window[20].xyGlobal.x + window[20].width <= window[10].xyGlobal.x)
    local placed = moves.n
    groupwindow.place(nil, 0, folded)
    assert.are.equal(placed, moves.n)
    groupwindow.place(nil, 0, unfolded)
    assert.are.same({ 34, 316, 24, 24 }, screen(window[20]))
    groupwindow.place(nil, 0)
  end)

  it("keeps the icon strip at the game's width with only the band inside strip 10, leaving its row outside", function()
    local moves = { n = 0 }
    local _, window = loadLayers(moves)
    local column = {
      x = 300,
      y = 316,
      w = 64,
      h = 52,
      band = { x = 300, y = 316, w = 64, h = 52 },
      tiles = {
        { static = 20, x = 306, y = 316, w = 24, h = 24 },
        { static = 23, x = 334, y = 316, w = 24, h = 24 },
      },
    }
    groupwindow.place(nil, 0, column)
    assert.are.same(
      { 300, 316, 64, 52 },
      { window[10].xyGlobal.x, window[10].xyGlobal.y, window[10].width, window[10].height }
    )
    assert.are.same({ -190, 0, 254, 52 }, boxOf(window[18]))
    assert.are.same({ 306, 316 }, { window[20].xyGlobal.x, window[20].xyGlobal.y })
    -- The client puts its buttons back in its own row along the strip's bottom.
    window[20]:SetPos(3, -3, 0, 1, 0, 1)
    window[23]:SetPos(161, -3, 0, 1, 0, 1)
    for _, button in ipairs({ window[20], window[23] }) do
      assert.is_true(button.xyGlobal.x + button.width <= window[10].xyGlobal.x)
    end
    groupwindow.place(nil, 0, column)
    assert.are.same({ 334, 316 }, { window[23].xyGlobal.x, window[23].xyGlobal.y })
    groupwindow.place(nil, 0)
  end)

  -- A column of two buttons' tiles one above the other, at 306, 316 and 306, 344.
  local function pair()
    return {
      x = 300,
      y = 316,
      w = 64,
      h = 56,
      band = { x = 300, y = 316, w = 64, h = 56 },
      tiles = {
        { static = 20, x = 306, y = 316, w = 24, h = 24 },
        { static = 23, x = 306, y = 344, w = 24, h = 24 },
      },
    }
  end

  local function place(c)
    return { c.xyGlobal.x, c.xyGlobal.y }
  end

  it("has the client's own layout leave the button under the cursor where it is, once it has seen one", function()
    local moves = { n = 0 }
    local _, window = loadLayers(moves)
    local column = pair()
    -- The client puts both buttons in its own row along the bottom of their strip.
    local function layOut()
      window[20]:SetPos(3, -3, 0, 1, 0, 1)
      window[23]:SetPos(161, -3, 0, 1, 0, 1)
    end
    groupwindow.place(nil, 0, column, true)
    layOut()
    groupwindow.keep()
    assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
    for static, at in pairs({ [20] = { 306, 316 }, [23] = { 306, 344 } }) do
      groupwindow.point(static)
      assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
      layOut()
      assert.are.same(at, place(window[static]))
      groupwindow.keep()
      assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
    end
    local placed = moves.n
    groupwindow.keep()
    groupwindow.place(nil, 0, column, true)
    assert.are.equal(placed, moves.n)
    -- With the cursor gone the client's row lies outside the column again.
    groupwindow.place(nil, 0, column, false)
    layOut()
    assert.is_true(place(window[23])[1] + 24 <= 300)
    groupwindow.place(nil, 0)
  end)

  it("moves no button the game is not showing, whose place on the screen reads as it last was", function()
    local moves = { n = 0 }
    local _, window = loadLayers(moves)
    local column = pair()
    groupwindow.place(nil, 0, column)
    window[20].visibleGlobal = false
    local x = window[20].x
    groupwindow.place(nil, 0, column)
    assert.are.equal(x, window[20].x)
    window[20].visibleGlobal = true
    groupwindow.place(nil, 0, column)
    assert.are.equal(306, window[20].xyGlobal.x)
    groupwindow.place(nil, 0)
  end)
end)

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

  it("fades what the client builds in the list of a window that lists no one, on the next tick", function()
    local _, _, labels = loadGroupWindow()
    groupwindow.hold(true, {}, true, true)
    -- The client builds its text for a player in no group.
    labels[0].alpha = 1
    groupwindow.hold(true, {}, true, true)
    assert.are.equal(0, labels[0].alpha)
    groupwindow.hold(false)
    assert.are.equal(1, labels[0].alpha)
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
