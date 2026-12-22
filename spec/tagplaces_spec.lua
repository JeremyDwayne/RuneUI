local party = require("src/track/party")
local tagplaces = require("src/data/tagplaces")

-- tags on a 120 by 60 cell from the place with id, with changes to the default settings.
local function arrange(tags, id, changes, w, h, labels)
  local settings = {}
  for field, value in pairs(party.TAG_DEFAULTS) do
    settings[field] = changes and changes[field] or value
  end
  return tagplaces.arrange(tags, settings, id, w or 120, h or 60, labels or "both")
end

-- Each tag of a set as "text x,y".
local function spots(set)
  local out = {}
  for i, tag in ipairs(set) do
    out[i] = string.format("%s %d,%d", tag.text, tag.x, tag.y)
  end
  return out
end

describe("tagplaces", function()
  it("holds nine places inside the cell and three along each side, each named once", function()
    local inside, outside, labels = 0, 0, {}
    for _, place in ipairs(tagplaces.PLACES) do
      assert.is_nil(labels[place.label])
      labels[place.label] = true
      inside = inside + (place.side == nil and 1 or 0)
      outside = outside + (place.side ~= nil and 1 or 0)
    end
    assert.are.same({ 9, 12 }, { inside, outside })
    assert.are.equal("Right of the cell, at the top", tagplaces.find("right1").label)
    assert.are.same({ "in3", "in4", "in8" }, {
      tagplaces.inside("right1"),
      tagplaces.inside("left2"),
      tagplaces.inside("bottom2"),
    })
  end)

  it("names the row way and the column way tags grow from each place, away from its edge", function()
    local function labels(id)
      return { tagplaces.growLabels(id) }
    end
    assert.are.same({ "Right", "Up" }, labels("in7"))
    assert.are.same({ "Left", "Down" }, labels("in3"))
    assert.are.same({ "Left and right", "Up and down" }, labels("in5"))
    assert.are.same({ "Right", "Down" }, labels("right1"))
    assert.are.same({ "Left", "Up and down" }, labels("left2"))
    assert.are.same({ "Left", "Up" }, labels("top3"))
  end)

  it("puts the first tag at the place and grows a row away from it, starting a line past the most in one", function()
    assert.are.same(
      { "BT 1,46", "NT 22,46", "PT 43,46", "Vi 1,32" },
      spots(arrange({ "BT", "NT", "PT", "Vi" }, "in7", { tagMost = 4 }, 150))
    )
    assert.are.same({ "BT 99,1", "NT 78,1" }, spots(arrange({ "BT", "NT" }, "in3")))
    assert.are.same({ "BT 39,-15", "NT 60,-15" }, spots(arrange({ "BT", "NT" }, "top2")))
  end)

  it("stretches a column's tags to its widest, outside the cell where the place is", function()
    local set = arrange({ "BT", "Bomb", "PT" }, "right1", { tagGrow = "column", tagLine = 2 })
    assert.are.same({ "BT 122,0", "Bomb 122,14", "PT 157,0" }, spots(set))
    assert.are.same({ 34, 34, 20 }, { set[1].w, set[2].w, set[3].w })
    assert.are.same({ 122, 0, 55, 27, 2 }, { set.x, set.y, set.w, set.h, set.tall })
    assert.are.same({ "BT 122,47", "NT 122,33" }, spots(arrange({ "BT", "NT" }, "right3", { tagGrow = "column" })))
  end)

  it("counts the tags past the most shown, and those a cell has no room for, but always keeps the first", function()
    local four = { "BT", "NT", "PT", "SC" }
    assert.are.same({ "BT 122,0", "NT 143,0", "+2 164,0" }, spots(arrange(four, "right1", { tagMost = 2 })))
    -- A narrow cell keeps a line short beside its labels, and holds two lines.
    assert.are.same({ "BT 1,26", "+3 1,12" }, spots(arrange(four, "in7", nil, 84, 40)))
    assert.are.same({ "Chinn 1,2" }, spots(arrange({ "Chinner", "NT" }, "in7", nil, 84, 16)))
    assert.are.same({ "BT 1,4", "NT 18,4" }, spots(arrange({ "BT", "NT" }, "in4", nil, 68, 22, "beside")))
  end)

  it("keeps tags under a name alone to one line, clear of the leader's icon, however they grow", function()
    local four = { "NT", "CPR", "PT", "Vit" }
    for _, grow in ipairs({ "row", "column" }) do
      local set = arrange(four, "in7", { tagGrow = grow }, 92, 32, "name")
      assert.are.same({ "NT 1,18", "CPR 22,18", "+2 50,18" }, spots(set))
      assert.is_true(set.tall == 1 and set.x + set.w <= 92 - 15)
    end
  end)

  it("marks the tags shown and not the count of the rest", function()
    local set = arrange({ "BT", "NT" }, "right1", { tagMost = 1 })
    assert.are.same({ "BT", nil }, { set[1].tag, set[2].tag })
  end)
end)
