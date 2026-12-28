local bosslayout = require("src/lib/bosslayout")

-- Lays out a text 60 by 12 at each of places, and count icons of 20, 3 apart, at iconPlace with up to per to a line, on
-- a 200 by 40 bar with changes. reach is how far a border goes round them. Returns each text as "x,y column", each icon
-- as "x,y" and the box round it all.
local function arrange(places, iconPlace, count, per, changes, reach)
  local bar = { w = 200, h = 40, foot = 43 }
  for field, value in pairs(changes or {}) do
    bar[field] = value
  end
  local texts, spots, at = {}, {}, {}
  for i, place in ipairs(places) do
    texts[i] = { place = place, w = 60, h = 12, dx = 0, dy = 0 }
  end
  local icons = iconPlace
    and { place = iconPlace, count = count, per = per or 10, size = 20, step = 23, reach = reach or 0 }
  local box = { bosslayout.arrange(bar, texts, icons) }
  for i, text in ipairs(texts) do
    spots[i] = string.format("%d,%d %d", text.x, text.y, text.column)
  end
  for i, icon in ipairs(icons or {}) do
    at[i] = string.format("%.0f,%.0f", icon.x, icon.y)
  end
  return spots, at, box
end

describe("bosslayout", function()
  it("puts a text at each place on and round the bar, aligned to it", function()
    local texts, _, box = arrange({ "in1", "in5", "in9", "top1", "bottom2", "left2", "right3" })
    assert.are.same({ "6,1 0", "70,14 1", "134,27 2", "0,-15 0", "70,43 1", "-66,14 2", "206,28 0" }, texts)
    assert.are.same({ -66, -15, 332, 70 }, box)
    assert.are.same({ 0, 0, 200, 40 }, select(3, arrange({ "in1" })))
  end)

  it("stacks the texts at one place, clear of the bar and of what is under it", function()
    assert.are.same({ "140,-27 2", "140,-15 2" }, (arrange({ "top3", "top3" })))
    assert.are.same({ "140,90 2", "140,102 2" }, (arrange({ "bottom3", "bottom3" }, nil, nil, nil, { foot = 90 })))
  end)

  it("wraps icons at an end of the bar beside the texts there", function()
    local _, icons = arrange({ "bottom3" }, "bottom1", 7)
    assert.are.same({ "0,43", "92,43", "0,66" }, { icons[1], icons[5], icons[6] })
    _, icons = arrange({ "bottom3" }, "bottom1", 3, 2)
    assert.are.same({ "0,43", "23,43", "0,66" }, icons)
  end)

  it("puts icons in the middle past the texts of their side unless one line fits between them", function()
    local ends = { "top1", "top3" }
    assert.are.same({ "67,-23", "90,-23", "113,-23" }, select(2, arrange(ends, "top2", 3)))
    assert.are.same({ "55,-35", "78,-35", "101,-35", "124,-35" }, select(2, arrange(ends, "top2", 4)))
    assert.are.same({ "0,-35" }, select(2, arrange({ "top1" }, "top1", 1)))
    assert.are.same({ "0,55" }, select(2, arrange({ "bottom1" }, "bottom1", 1)))
  end)

  it("keeps a line of icons no wider than the bar, and off a text in the middle of their side", function()
    local _, icons = arrange({}, "in1", 9, 10, { h = 60 })
    assert.are.same({ "6,1", "167,1", "6,24" }, { icons[1], icons[8], icons[9] })
    _, icons = arrange({ "bottom2" }, "bottom1", 4)
    assert.are.same({ "0,43", "23,43", "0,66", "23,66" }, icons)
  end)

  it("keeps the borders round the icons inside the box round it all", function()
    local _, icons, box = arrange({}, "right1", 2, 1, nil, 4)
    assert.are.same({ "210,4", "210,27" }, icons)
    assert.are.same({ 0, 0, 234, 51 }, box)
  end)

  it("puts icons beside the bar past the texts level with them, a short last line nearest the bar", function()
    assert.are.same({ "206,30" }, select(2, arrange({ "right1" }, "right2", 1, 1, { h = 80 })))
    assert.are.same({ "272,10" }, select(2, arrange({ "right2" }, "right2", 1)))
    assert.are.same({ "-92,10" }, select(2, arrange({ "left2" }, "left2", 1)))
    assert.are.same({ "-49,-2", "-26,-2", "-26,21" }, select(2, arrange({}, "left2", 3, 2)))
  end)
end)
