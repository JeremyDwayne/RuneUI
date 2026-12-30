local party = require("src/track/party")
local samples = require("spec/support/samples")

local TIERS = samples.rowTiers()
local ME = { name = "Mirelle", lifepoints = 9372, max = 13200 }

-- A group window read listing names, the first as leader, each at 9400 of 12000 lifepoints with rank sprite 25847.
local function reads(...)
  local rows = {}
  for i, name in ipairs({ ... }) do
    rows[i] = { name = name, rank = 25847, lifepoints = "9400/12000" }
  end
  return { open = true, title = rows[1] and rows[1].name .. "'s group", rows = rows }
end

-- A tracker that read group with every member in view, and its model with every tier showing the player's cell.
local function shown(group, tiers)
  local tracker = party.tracker()
  for _, row in ipairs(group.rows or {}) do
    tracker.near(row.name, true)
  end
  tracker.read(group)
  return tracker.model(ME, tiers or samples.withSelf(TIERS)), tracker
end

local function names(model)
  local out = {}
  for i, cell in ipairs(model.cells) do
    out[i] = cell.name
  end
  return out
end

describe("party.tier", function()
  it("is Duo up to 2 members, Party to 5, Large to 7 and Raid above", function()
    local tiers = {}
    for _, size in ipairs({ 1, 2, 3, 5, 6, 7, 8, 30 }) do
      tiers[#tiers + 1] = party.tier(size)
    end
    assert.are.same({ "duo", "duo", "party", "party", "large", "large", "raid", "raid" }, tiers)
  end)
end)

describe("party model", function()
  it("shows one cell per member in the window's order, laid out in the tier's columns", function()
    local model = shown(reads("Oakhelm", "Mirelle", "Brunt", "Ysolde", "Tamsin", "Corwin"))
    assert.are.equal("large", model.tier)
    assert.are.same({ "Oakhelm", "Mirelle", "Brunt", "Ysolde", "Tamsin", "Corwin" }, names(model))
    assert.are.same({ 80, 38 }, { model.w, model.h })
    assert.are.same({ 0, 0 }, { model.cells[1].x, model.cells[1].y })
    assert.are.same({ 246, 0 }, { model.cells[4].x, model.cells[4].y })
    assert.are.same({ 0, 40 }, { model.cells[5].x, model.cells[5].y })
    assert.are.same({ 326, 78 }, { model.width, model.height })
    assert.are.same({ 0, 0, 428, 142 }, { model.x, model.y, model.boxW, model.boxH })
  end)

  it("fills a width with the cells of a line, each as tall as its group size says", function()
    local tracker = party.tracker()
    local function filled(tiers, ...)
      tracker.read(reads(...))
      local model = tracker.model(ME, tiers, 500)
      local last = model.cells[#model.cells]
      return { model.w, model.h, model.width, last.x + model.w }
    end
    -- Two cells and the 2 px between them, then four on a line of a size with 4 columns.
    assert.are.same({ 249, 46, 500, 500 }, filled(samples.withSelf(TIERS), "Oakhelm", "Mirelle"))
    local large = samples.withSelf(TIERS, { grow = "rightdown" })
    assert.are.same({ 123, 38 }, { table.unpack(filled(large, "A", "B", "C", "D", "E", "F"), 1, 2) })
    -- Down one column, each is as wide as all of it.
    assert.are.equal(500, filled(samples.withSelf(TIERS, { grow = "down" }), "Oakhelm", "Mirelle")[1])
  end)

  it("fills columns and grows left and up from the far corner of a box that fits every tier", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Mirelle", "Brunt", "Ysolde", "Tamsin", "Corwin"))
    local grid = { grow = "upleft" }
    local model = tracker.model(ME, samples.withSelf(TIERS, grid))
    assert.are.same({ 406, 208 }, { model.boxW, model.boxH })
    assert.are.same({ 326, 170 }, { model.cells[1].x, model.cells[1].y })
    assert.are.same({ 326, 130 }, { model.cells[2].x, model.cells[2].y })
    assert.are.same({ 244, 170 }, { model.cells[5].x, model.cells[5].y })
    assert.are.same({ 244, 50, 162, 158 }, { model.x, model.y, model.width, model.height })
  end)

  it("fills and grows each group size its own way, in a box that fits them all", function()
    local tiers = samples.withSelf(TIERS)
    tiers.party.grow = "downleft"
    local five = shown(reads("Oakhelm", "Mirelle", "Brunt"), tiers)
    local two = shown(reads("Oakhelm", "Mirelle"), tiers)
    assert.are.same({ five.boxW - 84, 42 }, { five.cells[2].x, five.cells[2].y })
    assert.are.same({ 114, 0, five.boxW }, { two.cells[2].x, two.cells[2].y, two.boxW })
  end)

  it("runs a size that grows one way past its limit in one line, its first cell staying still", function()
    for grow, step in pairs({ right = { 82, 0 }, left = { -82, 0 }, down = { 0, 40 }, up = { 0, -40 } }) do
      local tiers, first = samples.withSelf(TIERS), nil
      tiers.large.grow, tiers.large.columns, tiers.large.rows = grow, 2, 2
      for _, group in ipairs({ { "A", "B", "C", "D", "E", "Mirelle" }, { "A", "B", "C", "D", "E", "F", "Mirelle" } }) do
        local model = shown(reads(table.unpack(group)), tiers)
        local place = { model.cells[1].x - model.originX, model.cells[1].y - model.originY }
        first = first or place
        assert.are.same(first, place, grow)
        for i, c in ipairs(model.cells) do
          assert.are.equal(model.cells[1].x + (i - 1) * step[1], c.x, grow)
          assert.are.equal(model.cells[1].y + (i - 1) * step[2], c.y, grow)
          assert.is_true(c.x >= 0 and c.y >= 0 and c.x + model.w <= model.boxW and c.y + model.h <= model.boxH)
        end
      end
    end
  end)

  it("hides with no members listed, and with only the player's own cell turned off", function()
    assert.is_true(shown(reads()).hidden)
    assert.is_true(shown(reads("Mirelle"), TIERS).hidden)
    assert.is_false(shown(reads("Mirelle")).hidden)
  end)

  it("leaves the player's own cell out of a tier whose Show my frame is off, keeping the tier", function()
    local model = shown(reads("Oakhelm", "Mirelle", "Brunt"), TIERS)
    assert.are.equal("party", model.tier)
    assert.are.same({ "Oakhelm", "Brunt" }, names(model))
    assert.are.same({ 1, 3 }, { model.cells[1].row, model.cells[2].row })
    local raid = shown(reads("A", "B", "C", "D", "E", "F", "G", "Mirelle"), TIERS)
    assert.are.equal("raid", raid.tier)
    assert.are.equal(8, #raid.cells)
  end)

  it("shows a member's lifepoints from their row and the player's own from their own reads", function()
    local model = shown(reads("Oakhelm", "Mirelle"))
    local other, own = model.cells[1], model.cells[2]
    assert.is_near(9400 / 12000, other.fill, 1e-9)
    assert.are.equal("9,400", other.text)
    assert.are.equal("9,400 / 12,000", other.lifepoints)
    assert.is_near(9372 / 13200, own.fill, 1e-9)
    assert.are.equal("9,372", own.text)
  end)

  it("keeps the roster while the window is closed, with flat cells for everyone but the player", function()
    local model, tracker = shown(reads("Oakhelm", "Mirelle", "Brunt"))
    assert.is_false(model.closed)
    tracker.read({ open = false })
    model = tracker.model(ME, samples.withSelf(TIERS))
    assert.is_true(model.closed)
    assert.are.same({ "Oakhelm", "Mirelle", "Brunt" }, names(model))
    assert.is_nil(model.cells[1].fill)
    assert.are.equal("", model.cells[1].text)
    assert.is_nil(model.cells[1].lifepoints)
    assert.are.equal("9,372", model.cells[2].text)
    tracker.read(reads("Oakhelm", "Mirelle"))
    assert.are.same({ "Oakhelm", "Mirelle" }, names(tracker.model(ME, samples.withSelf(TIERS))))
  end)

  it("knows who is in the group whatever their name's case, until an open window lists them no more", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Mirelle"))
    tracker.read({ open = false })
    assert.are.same({ true, false }, { tracker.inGroup(party.key("OAKHELM")), tracker.inGroup(party.key("Brunt")) })
    tracker.read(reads("Mirelle"))
    assert.is_false(tracker.inGroup(party.key("Oakhelm")))
  end)

  it("marks a cell low under 30%, dead at 0 and far when its member is not in view", function()
    local group = reads("Oakhelm", "Brunt", "Ysolde", "Mirelle")
    group.rows[1].lifepoints = "3599/12000"
    group.rows[2].lifepoints = "0/12000"
    local tracker = party.tracker()
    tracker.near("Oakhelm", true)
    tracker.near("brunt", true)
    tracker.near("Ysolde", true)
    tracker.near("Ysolde", false)
    tracker.read(group)
    local cells = tracker.model(ME, samples.withSelf(TIERS)).cells
    assert.are.same({ "low", "3,599", false }, { cells[1].state, cells[1].text, cells[1].far })
    assert.are.same({ "dead", "Dead", false }, { cells[2].state, cells[2].text, cells[2].far })
    assert.are.same({ "Far", true }, { cells[3].text, cells[3].far })
    assert.is_false(cells[4].far)
  end)

  it("says a member is offline or names their world, seen or not, and Far of one the window says nothing of", function()
    local group = reads("Oakhelm", "Brunt", "Ysolde", "Mirelle")
    group.rows[1].status = "<col=ff0000>Offline. Last world: 205</col>"
    group.rows[2].status = "On world: 204"
    group.rows[1].lifepoints, group.rows[2].lifepoints = nil, nil
    local tracker = party.tracker()
    -- One who has just logged out stands in the world a while.
    tracker.near("Brunt", true)
    tracker.read(group)
    local cells = tracker.model(ME, samples.withSelf(TIERS)).cells
    assert.are.same({ "Offline", "Offline. Last world: 205", true }, { cells[1].text, cells[1].away, cells[1].far })
    assert.are.same({ nil, nil }, { cells[1].fill, cells[1].lifepoints })
    assert.are.same({ "W204", "On world: 204", true }, { cells[2].text, cells[2].away, cells[2].far })
    assert.are.same({ "Far", nil }, { cells[3].text, cells[3].away })
    tracker.read({ open = false })
    assert.are.equal("Far", tracker.model(ME, samples.withSelf(TIERS)).cells[1].text)
  end)

  it("gives Raid cells no number, and one line for their name and tags while under 28 px tall", function()
    local tiers = samples.withSelf(party.TIER_DEFAULTS)
    local group = reads("A", "B", "C", "D", "E", "F", "G", "Mirelle")
    local model = shown(group, tiers)
    assert.is_nil(model.cells[1].text)
    assert.is_near(9400 / 12000, model.cells[1].fill, 1e-9)
    local lines = {}
    for i, h in ipairs({ 32, 28, 27 }) do
      tiers.raid.h = h
      lines[i] = shown(group, tiers).oneLine
    end
    assert.are.same({ false, false, true }, lines)
  end)

  it("marks the member the title names as leader with their row's rank sprite", function()
    local group = reads("Oakhelm", "Mirelle", "Brunt")
    group.title = "Brunt's group"
    group.rows[3].rank = 25850
    local cells = shown(group).cells
    assert.are.same({ nil, nil, 25850 }, { cells[1].leader, cells[2].leader, cells[3].leader })
  end)

  it("shows each number as its group size's lifepoints format, with Far and Dead whichever is picked", function()
    local group = reads("Oakhelm", "Mirelle", "Tamsin")
    group.rows[3].lifepoints = "0/12000"
    local function texts(format)
      local tiers = samples.withSelf(TIERS)
      tiers.party.lifepoints = format
      local out = {}
      for i, c in ipairs(shown(group, tiers).cells) do
        out[i] = c.text
      end
      return out
    end
    assert.are.same({ "9,400", "9,372", "Dead" }, texts("amount"))
    assert.are.same({ "78%", "71%", "Dead" }, texts("percent"))
    assert.are.same({ "", "", "Dead" }, texts("none"))
  end)

  it("stops at 30 cells", function()
    local list = {}
    for i = 1, 34 do
      list[i] = "Member" .. i
    end
    assert.are.equal(30, #shown(reads(table.unpack(list))).cells)
  end)
end)
describe("party row model", function()
  it("puts a cell on each row with a box, the player's own and its number included, in layer places", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Mirelle", "Tamsin"))
    local boxes = { { x = 70, y = 107, w = 185, h = 34 }, { x = 70, y = 147, w = 185, h = 34 }, false }
    local model = tracker.rowModel(ME, TIERS, boxes, 10, 7)
    assert.are.same({ "Oakhelm", "Mirelle" }, names(model))
    local other, own = model.cells[1], model.cells[2]
    assert.are.same({ 60, 100, 1, "Far" }, { other.x, other.y, other.row, other.text })
    assert.are.same({ 60, 140, 2, "9,372" }, { own.x, own.y, own.row, own.text })
    assert.are.same({ false, false, 185, 34 }, { model.hidden, model.oneLine, model.w, model.h })
    assert.is_true(tracker.rowModel(ME, TIERS, { false, false }, 0, 0).hidden)
  end)
end)

describe("party tags", function()
  local BOXES = { { x = 0, y = 0, w = 185, h = 34 }, { x = 0, y = 40, w = 185, h = 34 } }

  -- The texts of a cell's tags in order.
  local function texts(cell)
    local out = {}
    for i, tag in ipairs(cell.tags or {}) do
      out[i] = tag.text
    end
    return out
  end

  it("gives a member several tags on both models, naming each on the hover, and takes one off again", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Brunt"))
    tracker.toggleTag("oakhelm", party.BASE_TANK)
    tracker.toggleTag("Oakhelm", "  NT ")
    local cells = tracker.model(ME, samples.withSelf(TIERS)).cells
    assert.are.same({ { "BT", "NT" }, "Base tank, NT" }, { texts(cells[1]), cells[1].role })
    assert.are.same({ {}, nil }, { texts(cells[2]), cells[2].role })
    assert.are.same({ "BT", "NT" }, texts(tracker.rowModel(ME, TIERS, BOXES, 0, 0).cells[1]))
    tracker.toggleTag("Oakhelm", party.BASE_TANK)
    assert.are.same({ "NT" }, tracker.tags("Oakhelm"))
    tracker.clearTags("Oakhelm")
    assert.are.same({}, tracker.tags("Oakhelm"))
    assert.is_nil(tracker.model(ME, samples.withSelf(TIERS)).cells[1].tags)
  end)

  it("holds as many tags as a member is given and refuses blank or long ones", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm"))
    for _, tag in ipairs({ "A", " ", "B", "ElevenChars", "C", "D", "E", "F" }) do
      tracker.toggleTag("Oakhelm", tag)
    end
    assert.are.same({ "A", "B", "C", "D", "E", "F" }, tracker.tags("Oakhelm"))
  end)

  it("starts a duo and a party in one column of 120 by 45 cells, three tags stacked left of each", function()
    local tiers = samples.withSelf(party.TIER_DEFAULTS)
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Mirelle", "Brunt"))
    for _, tag in ipairs({ "BT", "Bomb", "TL5", "NT" }) do
      tracker.toggleTag("Oakhelm", tag)
    end
    local model = tracker.model(ME, tiers)
    assert.are.same({ 120, 139 }, { model.width, model.height })
    local set = model.cells[1].tags
    local shownTags = {}
    for i, tag in ipairs(set) do
      shownTags[i] = tag.text
      assert.is_true(tag.x + tag.w <= -2)
    end
    assert.are.same({ "BT", "Bomb", "TL5", "+1" }, shownTags)
    assert.are.same({ 2, 16, 30 }, { set[1].y, set[2].y, set[3].y })
  end)

  it("keeps a member's arranged tags the same table until a tag or a setting changes", function()
    local tiers = samples.withSelf(TIERS)
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Brunt"))
    tracker.toggleTag("Oakhelm", "BT")
    local set = tracker.model(ME, tiers).cells[1].tags
    assert.are.equal(set, tracker.model(ME, tiers).cells[1].tags)
    tiers.duo.tagPlace = "in3"
    assert.are_not.equal(set, tracker.model(ME, tiers).cells[1].tags)
  end)

  it("never moves a cell for tags outside it, whichever side they are on and way the grid grows", function()
    -- Each cell's place from the point the grid is placed at, then the cells' box from there.
    local function places(model)
      local out = { model.x - model.originX, model.y - model.originY, model.width, model.height }
      for _, c in ipairs(model.cells) do
        out[#out + 1] = c.x - model.originX
        out[#out + 1] = c.y - model.originY
      end
      return out
    end
    for _, place in ipairs({ "left2", "right1", "top3", "bottom2" }) do
      for _, grow in ipairs({ "rightdown", "leftup", "left", "up" }) do
        local tiers = samples.withSelf(TIERS)
        local tier = tiers.party
        tier.tagPlace, tier.grow = place, grow
        local tracker = party.tracker()
        tracker.read(reads("Oakhelm", "Brunt", "Ysolde", "Tamsin", "Corwin"))
        local plain = places(tracker.model(ME, tiers))
        for _, tag in ipairs({ "BT", "Bomb", "TL5", "NT", "CPR" }) do
          tracker.toggleTag("Oakhelm", tag)
          tracker.toggleTag("Corwin", tag)
          local model = tracker.model(ME, tiers)
          assert.are.same(plain, places(model), place)
          -- The box holds every tag, which the layer drawn to it would cut off.
          for _, i in ipairs({ 1, 5 }) do
            local c = model.cells[i]
            assert.is_true(c.x + c.tags.x >= 0 and c.y + c.tags.y >= 0)
            assert.is_true(c.x + c.tags.x + c.tags.w <= model.boxW and c.y + c.tags.y + c.tags.h <= model.boxH)
          end
        end
      end
    end
  end)

  it("fits a preview by leaving out the cells there is no room for with their tags, but never the first", function()
    local tiers = samples.withSelf(party.TIER_DEFAULTS)
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Mirelle", "Brunt", "Ysolde"))
    tracker.toggleTag("Oakhelm", "BT")
    local model = tracker.model(ME, tiers)
    local box = party.fitCells(model, tiers.party, 300, 150)
    assert.are.same({ 3, 0, 0, 142, 139 }, { #model.cells, box.x, box.y, box.w, box.h })
    party.fitCells(model, tiers.party, 10, 10)
    assert.are.equal(1, #model.cells)
    -- A raid's two columns of five, cut to the four rows there is room for.
    tracker.read(reads("A", "B", "C", "D", "E", "F", "G", "H"))
    model = tracker.model(ME, tiers)
    party.fitCells(model, tiers.raid, 300, 146)
    assert.are.same({ "A", "B", "C", "D", "F", "G", "H" }, names(model))
  end)

  it("keeps outside tags inside the cells over the group window's rows", function()
    local tiers = samples.withSelf(TIERS)
    tiers.duo.tagPlace = "right1"
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Brunt"))
    tracker.toggleTag("Oakhelm", "BT")
    local tag = tracker.rowModel(ME, tiers, BOXES, 0, 0).cells[1].tags[1]
    assert.are.same({ 164, 1 }, { tag.x, tag.y })
  end)

  it("tags only a member of the roster", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm"))
    tracker.toggleTag("Brunt", "NT")
    assert.are.same({}, tracker.tags("Brunt"))
  end)

  it("keeps tags over a closed window and a short read, and drops a member's tag once they leave", function()
    local tracker = party.tracker()
    tracker.read(reads("Oakhelm", "Brunt"))
    tracker.toggleTag("Oakhelm", "BT")
    tracker.toggleTag("Brunt", "NT")
    tracker.read({ open = false })
    for _ = 1, party.LEFT_READS - 1 do
      tracker.read(reads("Oakhelm"))
    end
    tracker.read(reads("Oakhelm", "Brunt"))
    assert.are.same({ { "BT" }, { "NT" } }, { tracker.tags("Oakhelm"), tracker.tags("Brunt") })
    for _ = 1, party.LEFT_READS do
      tracker.read(reads("Oakhelm"))
    end
    tracker.read(reads("Oakhelm", "Brunt"))
    assert.are.same({ { "BT" }, {} }, { tracker.tags("Oakhelm"), tracker.tags("Brunt") })
  end)
end)

describe("party.key", function()
  it("matches a name whatever its case or kind of space", function()
    assert.are.equal(party.key("Iron Oak"), party.key("iron\u{A0}oak"))
    assert.are.equal(party.key("Iron Oak"), party.key("IRON\xA0OAK"))
    assert.are.equal(party.key("Iron Oak"), party.key("Iron_Oak"))
  end)
end)
