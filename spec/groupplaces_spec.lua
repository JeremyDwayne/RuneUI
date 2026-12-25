_G.log = function() end
_G.var = { VarPlayer = {} }
local groupplaces = require("src/game/groupplaces")

describe("groupplaces, moving member rows", function()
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
    groupplaces.place(boxes, 2)
    assert.are.same({ 196, 250, 84, 40 }, { rows[0].x, rows[0].y, rows[0].width, rows[0].height })
    assert.are.same({ 5, 55 }, { rows[1].x, rows[1].y })
    groupplaces.place(boxes, 2)
    assert.are.equal(1, moves())
    -- The client puts the row back, as on a rebuild.
    rows[0].x = 5
    groupplaces.place(boxes, 2)
    assert.are.equal(196, rows[0].x)
    groupplaces.place(nil, 0)
    assert.are.same({ 5, 17, 247, 38 }, { rows[0].x, rows[0].y, rows[0].width, rows[0].height })
    groupplaces.place(nil, 0)
    assert.are.equal(3, moves())
  end)

  it(
    "puts a row the client lays out again back on its box on the next frame, reading one value while it holds",
    function()
      local rows = loadRows()
      groupplaces.place({ { x = 300, y = 500, w = 84, h = 40 }, false }, 2)
      groupplaces.keep()
      assert.are.equal(196, rows[0].x)
      -- The client lays the window out again between server ticks.
      rows[0].x, rows[0].y = 5, 17
      groupplaces.keep()
      assert.are.same({ 196, 250 }, { rows[0].x, rows[0].y })
      groupplaces.place(nil, 0)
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

describe("groupplaces, moving the window and its buttons", function()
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
    groupplaces.place(boxes, 3, column, true)
    assert.are.same({ -24, 292, 518, 272 }, boxOf(frame[523]))
    for _, c in ipairs({ frame[525], window[11], window[9], window[5], window[1] }) do
      assert.are.same({ 0, 0, 518, 272 }, boxOf(c))
    end
    -- A layer that fills its parent is there once the parent is, and keeps its own layout.
    assert.are.equal(3, moves.n)
    groupplaces.place(boxes, 3, column, true)
    assert.are.equal(3, moves.n)
    -- The client lays the window out again.
    frame[523]:SetSize(262, 175)
    groupplaces.place(boxes, 3, column, true)
    assert.are.equal(518, frame[523].width)
    -- A cell moves, then the cursor leaves the column.
    boxes[1].x = 600
    groupplaces.place(boxes, 3, column, true)
    assert.are.same({ -24, 292, 732, 272 }, boxOf(frame[523]))
    groupplaces.place(boxes, 3, column, false)
    assert.are.same({ 362, 476, 346, 88 }, boxOf(frame[523]))
    -- With no cell to go round it stays round the column.
    groupplaces.place({ false }, 1, column, false)
    assert.are.same({ -24, 292, 112, 168 }, boxOf(frame[523]))
    groupplaces.place(nil, 0)
    assert.are.same({ 0, 511, 262, 175 }, boxOf(frame[523]))
  end)

  it("leaves the window alone while a part's layout does not read, as it could not be put back", function()
    local moves = { n = 0 }
    local frame, window = loadLayers(moves)
    window[10].size = nil
    groupplaces.place(nil, 0, { x = 0, y = 0, w = 64, h = 64, tiles = {} })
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
    groupplaces.place(nil, 0, column)
    local function screen(c)
      return { c.xyGlobal.x, c.xyGlobal.y, c.width, c.height }
    end
    assert.are.same({ 6, 316, 24, 24 }, screen(window[20]))
    assert.are.same({ 34, 316, 24, 24 }, screen(window[23]))
    groupplaces.place(nil, 0)
    assert.are.same({ 0, 511, 262, 175 }, boxOf(frame[523]))
    assert.are.same({ 4, 16, 254, 155 }, boxOf(frame[525]))
    assert.are.same({ 0, 125, 254, 30 }, boxOf(window[10]))
    assert.are.same({ 0, 0, 254, 30 }, boxOf(window[18]))
    assert.are.same({ 3, 3, 24, 24 }, boxOf(window[20]))
    assert.are.same({ 161, 3, 24, 24 }, boxOf(window[23]))
    local restored = moves.n
    groupplaces.place(nil, 0)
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
    groupplaces.place(nil, 0, unfolded)
    assert.are.same({ 34, 316, 24, 24 }, screen(window[20]))
    groupplaces.place(nil, 0, folded)
    assert.are.same({ 6, 306, 24, 24 }, screen(window[23]))
    assert.is_true(window[20].xyGlobal.x + window[20].width <= window[10].xyGlobal.x)
    local placed = moves.n
    groupplaces.place(nil, 0, folded)
    assert.are.equal(placed, moves.n)
    groupplaces.place(nil, 0, unfolded)
    assert.are.same({ 34, 316, 24, 24 }, screen(window[20]))
    groupplaces.place(nil, 0)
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
    groupplaces.place(nil, 0, column)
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
    groupplaces.place(nil, 0, column)
    assert.are.same({ 334, 316 }, { window[23].xyGlobal.x, window[23].xyGlobal.y })
    groupplaces.place(nil, 0)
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
    groupplaces.place(nil, 0, column, true)
    layOut()
    groupplaces.keep()
    assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
    for static, at in pairs({ [20] = { 306, 316 }, [23] = { 306, 344 } }) do
      groupplaces.point(static)
      assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
      layOut()
      assert.are.same(at, place(window[static]))
      groupplaces.keep()
      assert.are.same({ { 306, 316 }, { 306, 344 } }, { place(window[20]), place(window[23]) })
    end
    local placed = moves.n
    groupplaces.keep()
    groupplaces.place(nil, 0, column, true)
    assert.are.equal(placed, moves.n)
    -- With the cursor gone the client's row lies outside the column again.
    groupplaces.place(nil, 0, column, false)
    layOut()
    assert.is_true(place(window[23])[1] + 24 <= 300)
    groupplaces.place(nil, 0)
  end)

  it("moves no button the game is not showing, whose place on the screen reads as it last was", function()
    local moves = { n = 0 }
    local _, window = loadLayers(moves)
    local column = pair()
    groupplaces.place(nil, 0, column)
    window[20].visibleGlobal = false
    local x = window[20].x
    groupplaces.place(nil, 0, column)
    assert.are.equal(x, window[20].x)
    window[20].visibleGlobal = true
    groupplaces.place(nil, 0, column)
    assert.are.equal(306, window[20].xyGlobal.x)
    groupplaces.place(nil, 0)
  end)
end)
