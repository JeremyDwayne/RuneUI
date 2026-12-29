require("spec/support/globals")
_G.log = function() end
local bookpack = require("src/game/bookpack")

-- The layers of a window by combined id, each with its children by number.
local ICONS, BORDERS, SCROLLER = 1 << 16, 1 << 16 | 1, 1 << 16 | 2
local WINDOW = { icons = ICONS, overlays = { BORDERS }, scroller = SCROLLER }
local layers
_G.ui = {
  Interfaces = {
    GetComponent = function(_, interfaceID, staticID, _, dynamicID)
      local layer = layers[interfaceID << 16 | staticID]
      return dynamicID == nil and layer or dynamicID ~= nil and layer.children[dynamicID] or nil
    end,
  },
}

-- A part of the book at x, y and a share of the width across.
local function part(x, y, share)
  return {
    hidden = false,
    position = { x = x, y = y, xParentPc = share or 0, yParentPc = 0, xSelfPc = 0, ySelfPc = 0 },
    SetPos = function(self, toX, toY, ...)
      local xParentPc, yParentPc, xSelfPc, ySelfPc = ...
      self.position =
        { x = toX, y = toY, xParentPc = xParentPc, yParentPc = yParentPc, xSelfPc = xSelfPc, ySelfPc = ySelfPc }
    end,
  }
end

-- A book four icons across as the game draws it, each row 34 under the last: rows is a list of an icon's numbers in
-- order, or the number of a title, which takes 18. Its borders sit 1 left of the icons. Returns every icon's number.
local function draw(rows)
  local icons, borders = {}, {}
  local all, y = {}, 0
  for _, row in ipairs(rows) do
    if type(row) == "number" then
      icons[row] = part(4, y)
      y = y + 18
    else
      for column, index in ipairs(row) do
        all[#all + 1] = index
        icons[index] = part(0, y, (column - 1) / 4)
        borders[index] = part(-1, y, (column - 1) / 4)
      end
      y = y + 34
    end
  end
  layers = {
    [ICONS] = { children = icons },
    [BORDERS] = { children = borders },
    [SCROLLER] = {
      scrollWidth = 0,
      scrollHeight = y,
      scrollX = 0,
      scrollY = 0,
      height = 40,
      SetScrollSize = function(self, w, h)
        self.scrollWidth, self.scrollHeight = w, h
      end,
      SetScrollPos = function(self, x, toY)
        self.scrollX, self.scrollY = x, toY
      end,
    },
  }
  return all
end

-- Where the part numbered index on layer is, as its share across and its offsets.
local function at(layer, index)
  local p = layers[layer].children[index].position
  return { p.xParentPc, p.x, p.y }
end

-- Closes the gaps with only the icons numbered in kept left, and those in out left out by the game itself.
local function close(all, kept, out)
  local hides, isOut = {}, {}
  for _, index in ipairs(all) do
    hides[index] = true
  end
  for _, index in ipairs(kept) do
    hides[index] = nil
  end
  for _, index in ipairs(out or {}) do
    isOut[index] = true
  end
  return bookpack.close(WINDOW, all, function(index)
    return not isOut[index]
  end, hides)
end

describe("bookpack", function()
  it("moves the icons left to the first free places, with their locks and what is drawn over them", function()
    local all = draw({ { 7, 3, 12, 5 }, { 4, 9 } })
    -- A lock is placed in pixels over its icon, here at the start of the second row.
    layers[ICONS].children[1004] = part(0, 34)
    close(all, { 12, 4 })
    assert.are.same({ { 0, 0, 0 }, { 0.25, 0, 0 } }, { at(ICONS, 12), at(ICONS, 4) })
    assert.are.same({ { 0, -1, 0 }, { 0.25, -1, 0 } }, { at(BORDERS, 12), at(BORDERS, 4) })
    assert.are.same({ 0.25, 0, 0 }, at(ICONS, 1004))
  end)

  it("goes by where the game has each icon, not by its number, also where that is in pixels", function()
    local all = draw({ { 1, 2, 3, 4 } })
    for index, x in ipairs({ 102, 0, 68, 34 }) do
      layers[ICONS].children[index] = part(x, 0)
    end
    close(all, { 1, 3 })
    assert.are.same({ { 0, 0, 0 }, { 0, 34, 0 } }, { at(ICONS, 3), at(ICONS, 1) })
  end)

  it("gives no icon the place of one the game leaves out itself", function()
    local all = draw({ { 1, 2, 3 } })
    layers[ICONS].children[1].position.x = 999
    close(all, { 3 }, { 1 })
    assert.are.same({ 0.25, 0, 0 }, at(ICONS, 3))
  end)

  it("closes each category's gaps, hides the title of an empty one, and moves those under it up", function()
    local all = draw({ 1501, { 1, 2, 3, 4 }, { 5 }, 1506, { 6, 7 }, 1508, { 8, 9 } })
    close(all, { 5, 9 })
    local icons = layers[ICONS].children
    assert.are.same({ false, true, false }, { icons[1501].hidden, icons[1506].hidden, icons[1508].hidden })
    -- The second row of the first category and the whole of the next are gone.
    assert.are.same({ { 0, 4, 0 }, { 0, 4, 52 } }, { at(ICONS, 1501), at(ICONS, 1508) })
    assert.are.same({ { 0, 0, 18 }, { 0, 0, 70 } }, { at(ICONS, 5), at(ICONS, 9) })
  end)

  it("scrolls no further than the last icon left, and over no less than the window shows", function()
    local all = draw({ { 1, 2, 3, 4 }, { 5, 6, 7, 8 }, { 9 } })
    local scroller = layers[SCROLLER]
    scroller.scrollY = 62
    close(all, { 1, 3, 5, 7, 9 })
    assert.are.same({ 68, 28 }, { scroller.scrollHeight, scroller.scrollY })
    draw({ { 1, 2, 3, 4 }, { 5, 6, 7, 8 }, { 9 } })
    close(all, { 9 })
    assert.are.equal(40, layers[SCROLLER].scrollHeight)
    close(draw({ 1501, { 1 }, 1502, { 2 }, 1503, { 3, 4 } }), { 2, 3 })
    assert.are.equal(104, layers[SCROLLER].scrollHeight)
  end)

  it("puts everything back where the game had it", function()
    local rows = { 1501, { 1, 2 }, 1503, { 3, 4, 5, 6 }, { 7 } }
    draw(rows)
    local places = {}
    for index in pairs(layers[ICONS].children) do
      places[index] = at(ICONS, index)
    end
    local all = draw(rows)
    bookpack.undo(WINDOW, close(all, { 7 }))
    for index, place in pairs(places) do
      assert.are.same(place, at(ICONS, index))
      assert.is_false(layers[ICONS].children[index].hidden)
    end
    assert.are.equal(138, layers[SCROLLER].scrollHeight)
  end)

  it("leaves a book as it is while a place in it does not read", function()
    local all = draw({ { 1, 2, 3 } })
    layers[ICONS].children[2].position = nil
    close(all, { 3 })
    assert.are.same({ 0.5, 0, 0 }, at(ICONS, 3))
  end)
end)
