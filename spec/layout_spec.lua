local bardefs = require("src/settings/bardefs")
local grows = require("src/lib/grows")
local layout = require("src/lib/layout")
local savedlayout = require("src/settings/savedlayout")

-- Shown bounds inside each element's layer in a template with full first rows: 9 major, 9 rotation, 4 utility, 10
-- Defensives and 3 Conjures tiles, 8 on each bar added after them, no stacks or familiar, 10 buff tiles, the party
-- grid's row of five and the damage meter before a fight.
local function fullBounds()
  local function row(size, count, gap)
    return layout.grid(count, size, gap or 2, count, "centerdown", 20).bounds
  end
  local none = { x = 0, y = 0, w = 0, h = 0 }
  return {
    player = { x = 0, y = 0, w = 220, h = 40 },
    target = { x = 0, y = 0, w = 220, h = 40 },
    combatMode = { x = 0, y = 0, w = 24, h = 49 },
    globalbar = { x = 0, y = 0, w = 376, h = 4 },
    resource = { x = 0, y = 0, w = 376, h = 14 },
    stacks = none,
    souls = none,
    necrosis = none,
    sparks = none,
    reave = none,
    ice = none,
    corruption = none,
    bloodlust = none,
    bow = none,
    ammoStacks = none,
    wenStacks = none,
    familiarLife = none,
    familiarPoints = none,
    castbar = { x = 0, y = 0, w = 376, h = 20 },
    major = row(35, 9),
    rotation = row(40, 9, 2),
    utility = row(30, 4),
    custom1 = row(30, 10),
    custom2 = row(40, 3),
    custom3 = row(36, 8),
    custom4 = row(36, 8),
    targetDebuffs = { x = 3, y = 3, w = 318, h = 30 },
    playerDebuffs = { x = 3, y = 3, w = 318, h = 30 },
    upkeepBuffs = { x = 3, y = 3, w = 318, h = 30 },
    combatBuffs = { x = 3, y = 3, w = 338, h = 32 },
    party = { x = 0, y = 0, w = 428, h = 40 },
    meter = { x = 0, y = 0, w = 272, h = 64 },
    sidebar = { x = 0, y = 0, w = 64, h = 88 },
    boss = { x = 0, y = 0, w = 300, h = 40 },
    ammoIcon = none,
    ammoText = none,
  }
end

local function at(x, y)
  return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
end

describe("layout", function()
  it("reproduces the default positions from the default anchors with a full rotation row", function()
    local positions = layout.resolve(savedlayout.DEFAULT_POSITIONS, savedlayout.DEFAULT_ANCHORS, fullBounds())
    assert.are.same(savedlayout.DEFAULT_POSITIONS, positions)
  end)

  it("moves the frames in to stay beside 4 shown rotation tiles", function()
    local bounds = fullBounds()
    bounds.rotation = layout.grid(4, 40, 2, 9, "centerdown", 20).bounds
    local positions = layout.resolve(savedlayout.DEFAULT_POSITIONS, savedlayout.DEFAULT_ANCHORS, bounds)
    assert.are.same({ -83 - 220, 83, -357 }, { positions.player.x, positions.target.x, positions.player.y })
  end)

  it("pushes everything below a major group that wraps to a second row", function()
    local bounds = fullBounds()
    bounds.major = layout.grid(10, 35, 2, 9, "centerdown", 20).bounds
    local positions = layout.resolve(savedlayout.DEFAULT_POSITIONS, savedlayout.DEFAULT_ANCHORS, bounds)
    local defaults = savedlayout.DEFAULT_POSITIONS
    assert.are.same(
      { defaults.rotation.y + 37, defaults.target.y + 37, defaults.utility.y + 37 },
      { positions.rotation.y, positions.target.y, positions.utility.y }
    )
  end)

  it("pushes utility down by the stack bars that show", function()
    local bounds = fullBounds()
    bounds.stacks = { x = 0, y = 0, w = 278, h = 8 }
    local positions = layout.resolve(savedlayout.DEFAULT_POSITIONS, savedlayout.DEFAULT_ANCHORS, bounds)
    assert.are.same(
      { savedlayout.DEFAULT_POSITIONS.castbar.y + 10, savedlayout.DEFAULT_POSITIONS.utility.y + 10 },
      { positions.castbar.y, positions.utility.y }
    )
  end)

  it("hangs the familiar's bars under Defensives, moving nothing above them", function()
    local bounds, defaults = fullBounds(), savedlayout.DEFAULT_POSITIONS
    local bar = { x = 0, y = 0, w = 318, h = 10 }
    bounds.familiarLife, bounds.familiarPoints = bar, bar
    local positions = layout.resolve(defaults, savedlayout.DEFAULT_ANCHORS, bounds)
    local under = defaults.custom1.y + 30 + 2
    assert.are.same({ at(defaults.custom1.x, under), at(defaults.custom1.x, under + 12) }, {
      positions.familiarLife,
      positions.familiarPoints,
    })
    for _, name in ipairs({ "castbar", "utility", "custom1" }) do
      assert.are.same(defaults[name], positions[name])
    end
    assert.are.equal(under + 12 + 10 + 6, positions.custom3.y)
  end)

  it("anchors a line that grows from one icon by that icon, and what hangs from it by the whole line", function()
    local homes = { row = { target = "bar", side = "top", align = "center", gap = 10, offset = 0 } }
    local anchors = { row = homes.row, over = { target = "row", side = "top", align = "center", gap = 2, offset = 0 } }
    local places, over = {}, {}
    for n = 1, 6 do
      local g = layout.line(n, 10, 30, 0, 2, 3, "centre", "right")
      g.bounds.first = g.first
      local bounds =
        { bar = { x = 0, y = 0, w = 200, h = 20 }, row = g.bounds, over = { x = 0, y = 0, w = 30, h = 30 } }
      local out = layout.resolve({ bar = at(0, -300) }, anchors, bounds, homes)
      places[n], over[n] = out.row.x + g.x - g.originX, { out.over.x, out.over.y }
      local held = layout.rect(out.row, layout.placedPart(g.bounds))
      local bar = layout.rect(out.bar, bounds.bar)
      assert.are.same(
        { side = "top", align = "center", gap = 10, offset = 0 },
        layout.capture(held, bar, "top", "center")
      )
    end
    assert.are.same({ 85, 85, 85, 85, 85, 85 }, places)
    -- A sixth icon leaves the row's middle far from the bar's, and it still counts as at its home.
    assert.are.same({ { 85, -372 }, { 165, -372 } }, { over[1], over[6] })
  end)

  it("closes up what hangs under an element dragged away from its home, and follows it near", function()
    local bounds = { bar = { x = 0, y = 0, w = 200, h = 20 }, group = { x = 0, y = 0, w = 200, h = 30 } }
    bounds.cast = bounds.bar
    local function under(target, gap, offset)
      return { target = target, side = "bottom", align = "center", gap = gap, offset = offset or 0 }
    end
    local function castAt(gap, offset)
      local anchors = { group = under("bar", gap, offset), cast = under("group", 2) }
      local resolved = layout.resolve({ bar = at(0, -300) }, anchors, bounds, { group = under("bar", 2) })
      return { resolved.cast.x, resolved.cast.y }
    end
    assert.are.same({ 0, -300 + 20 + 2 + 30 + 2 }, castAt(2))
    assert.are.same({ 24, -300 + 20 + 26 + 30 + 2 }, castAt(26, 24))
    assert.are.same({ 0, -300 + 20 + 2 }, castAt(27))
    assert.are.same({ 0, -300 + 20 + 2 }, castAt(-90, 300))
    bounds.group = { x = 0, y = 0, w = 0, h = 0 }
    assert.are.same({ 0, -300 + 20 + 2 }, castAt(2, 300))
  end)

  it("places a child flush on each side and alignment of its target", function()
    local target = { x = 100, y = -200, w = 100, h = 50 }
    local cases = {
      { "left", "top", 80, -200 },
      { "left", "center", 80, -180 },
      { "left", "bottom", 80, -160 },
      { "right", "top", 200, -200 },
      { "right", "center", 200, -180 },
      { "right", "bottom", 200, -160 },
      { "top", "left", 100, -210 },
      { "top", "center", 140, -210 },
      { "top", "right", 180, -210 },
      { "bottom", "left", 100, -150 },
      { "bottom", "center", 140, -150 },
      { "bottom", "right", 180, -150 },
    }
    for _, case in ipairs(cases) do
      local side, align, x, y = table.unpack(case)
      local anchor = { target = "rotation", side = side, align = align, gap = 0, offset = 0 }
      local positions = layout.resolve(
        { rotation = at(100, -200), player = at(0, 0) },
        { player = anchor },
        { rotation = { x = 0, y = 0, w = 100, h = 50 }, player = { x = 0, y = 0, w = 20, h = 10 } }
      )
      assert.are.same({ side, align, x, y }, { side, align, positions.player.x, positions.player.y })
      assert.are.same(target, layout.rect(positions.rotation, { x = 0, y = 0, w = 100, h = 50 }))
    end
  end)

  it("keeps a growing child's near edge fixed", function()
    local anchors = { player = { target = "rotation", side = "left", align = "bottom", gap = 8, offset = 0 } }
    local positions = { rotation = at(0, -100), player = at(0, 0) }
    local bounds = { rotation = { x = 0, y = 0, w = 100, h = 40 }, player = { x = 0, y = 0, w = 50, h = 20 } }
    local narrow = layout.resolve(positions, anchors, bounds)
    bounds.player = { x = 0, y = 0, w = 80, h = 20 }
    local wide = layout.resolve(positions, anchors, bounds)
    assert.are.equal(narrow.player.x + 50, wide.player.x + 80)
  end)

  it("resolves a chain through two levels", function()
    local positions = layout.resolve({ rotation = at(-100, -400), resource = at(0, 0), cooldowns = at(0, 0) }, {
      resource = { target = "rotation", side = "top", align = "center", gap = 10, offset = 0 },
      cooldowns = { target = "resource", side = "top", align = "left", gap = 2, offset = 5 },
    }, {
      rotation = { x = 0, y = 0, w = 200, h = 40 },
      resource = { x = 0, y = 0, w = 100, h = 20 },
      cooldowns = { x = 10, y = 0, w = 60, h = 30 },
    })
    assert.are.same(at(-50, -430), positions.resource)
    assert.are.same(at(-55, -462), positions.cooldowns)
  end)

  it("captures a dragged child's gap and offset so resolve puts it back", function()
    local bounds = { rotation = { x = 4, y = 0, w = 100, h = 40 }, player = { x = 0, y = 2, w = 50, h = 21 } }
    local target = layout.rect(at(0, -100), bounds.rotation)
    for side, aligns in pairs(layout.ALIGNS) do
      for _, align in ipairs(aligns) do
        local dropped = at(-73, -131)
        local anchor = layout.capture(layout.rect(dropped, bounds.player), target, side, align)
        anchor.target = "rotation"
        local positions = layout.resolve({ rotation = at(0, -100), player = at(0, 0) }, { player = anchor }, bounds)
        assert.are.same({ side, align, dropped }, { side, align, positions.player })
      end
    end
  end)

  it("lists every descendant in a chain and refuses anchoring into it", function()
    local anchors = savedlayout.DEFAULT_ANCHORS
    local chain = layout.chain(anchors, "resource")
    table.sort(chain)
    assert.are.same({
      "castbar",
      "custom1",
      "custom3",
      "custom4",
      "familiarLife",
      "familiarPoints",
      "globalbar",
      "stacks",
      "utility",
    }, chain)
    local rotationChain = layout.chain(anchors, "rotation")
    table.sort(rotationChain)
    assert.are.same({
      "castbar",
      "combatMode",
      "custom1",
      "custom2",
      "custom3",
      "custom4",
      "familiarLife",
      "familiarPoints",
      "globalbar",
      "player",
      "playerDebuffs",
      "resource",
      "stacks",
      "target",
      "targetDebuffs",
      "upkeepBuffs",
      "utility",
    }, rotationChain)
    assert.is_false(layout.canAnchor(anchors, "major", "major"))
    assert.is_false(layout.canAnchor(anchors, "major", "utility"))
    assert.is_true(layout.canAnchor(anchors, "utility", "player"))
  end)

  it("snaps an edge or center within range onto another element's lines, with a guide on the snapped axis", function()
    local other = { x = 0, y = 0, w = 100, h = 100 }
    local cases = {
      { 3, 500, 0, 500, 0, nil },
      { 33, 500, 35, 500, 50, nil },
      { 72, 500, 70, 500, 100, nil },
      { 104, 500, 100, 500, 100, nil },
      { 500, -4, 500, 0, nil, 0 },
      { 500, 37, 500, 40, nil, 50 },
      { 500, 83, 500, 80, nil, 100 },
    }
    for _, case in ipairs(cases) do
      local x, y, toX, toY, guideX, guideY = table.unpack(case, 1, 6)
      local snapped = layout.snap({ x = x, y = y, w = 30, h = 20 }, { other }, 6)
      assert.are.same({ x = toX, y = toY, guideX = guideX, guideY = guideY }, snapped)
    end
  end)

  it("prefers element lines over closer grid lines, and snaps edges to the grid otherwise", function()
    local box, others = { x = 100, y = 203, w = 30, h = 20 }, { { x = 95, y = 0, w = 100, h = 100 } }
    local snapped = layout.snap(box, others, 6, { step = 16, x = 0, y = 0 })
    assert.are.same({ x = 95, y = 204, guideX = 95, guideY = 224 }, snapped)
    -- Lines counted from another middle.
    snapped = layout.snap(box, others, 6, { step = 16, x = 0, y = 5 })
    assert.are.same({ x = 95, y = 197, guideX = 95, guideY = 197 }, snapped)
  end)

  it("leaves a rect beyond range where it is", function()
    local snapped = layout.snap({ x = 107, y = 500, w = 30, h = 20 }, { { x = 0, y = 0, w = 100, h = 100 } }, 6)
    assert.are.same({ x = 107, y = 500 }, snapped)
  end)

  it("puts a box as near a point as it goes clear of every rect, or nowhere without the room", function()
    local area = { x = 0, y = 0, w = 300, h = 200 }
    local wall = { x = 0, y = 80, w = 300, h = 40 }
    local cases = {
      { { x = 150, y = 90 }, {}, 100, 40 },
      { { x = 150, y = 90 }, { wall }, 100, 12 },
      { { x = 150, y = 110 }, { wall }, 100, 128 },
      { { x = 290, y = 110 }, { wall }, 200, 128 },
      { { x = 150, y = 90 }, { wall, { x = 100, y = 0, w = 100, h = 70 } }, 100, 128 },
      { { x = 150, y = 90 }, { { x = 100, y = 80, w = 0, h = 40 } }, 100, 40 },
      { { x = 150, y = 90 }, { { x = 0, y = 50, w = 300, h = 100 } } },
    }
    for i, case in ipairs(cases) do
      local point, avoid, x, y = table.unpack(case, 1, 4)
      local h = (i == 1 or i == 6) and 100 or 60
      local gotX, gotY = layout.beside(point, 100, h, avoid, area)
      assert.are.same({ x = x, y = y }, { x = gotX, y = gotY }, "case " .. i)
    end
  end)

  it("puts a box right beside a rect at sizes that are no whole units, as another HUD scale gives", function()
    local scale = 1.05
    local r = { x = 169, y = -356 - 18 / scale, w = 220, h = 40 + 18 / scale }
    local w, h = 380 / scale, 159 / scale
    local _, y = layout.beside({ x = 279, y = r.y }, w, h, { r }, { x = -914, y = -1028, w = 1828, h = 1028 })
    assert.are.near(r.y - h - 8, y, 1e-6)
  end)

  it("offers every element outside the dragged one's chain as a snap target", function()
    local rects = fullBounds()
    for _, name in ipairs(bardefs.STACKS) do
      rects[name] = nil
    end
    local skipped = { player = true, playerDebuffs = true, upkeepBuffs = true, custom2 = true, combatMode = true }
    local targets = layout.snapTargets(rects, savedlayout.DEFAULT_ANCHORS, "player")
    local count = 0
    for name in pairs(rects) do
      if not skipped[name] then
        count = count + 1
      end
    end
    assert.are.equal(count, #targets)
    -- All but the ammo icon and text, the sidebar, the damage meter, the boss frame and the party grid hangs off the
    -- major group.
    local free = layout.snapTargets(rects, savedlayout.DEFAULT_ANCHORS, "major")
    table.sort(free, function(a, b)
      return a.w < b.w
    end)
    assert.are.same({ rects.ammoIcon, rects.ammoText, rects.sidebar, rects.meter, rects.boss, rects.party }, free)
  end)

  -- The top left of each cell of g from its layer's.
  local function tiles(g)
    local out = {}
    for i = 1, g.count do
      out[i] = { layout.at(g, i) }
    end
    return out
  end

  it("wraps a bar into centred rows below its first", function()
    local g = layout.grid(9, 36, 2, 7, "centerdown", 14)
    assert.are.same({ 264, 74 }, { g.layerW, g.layerH })
    local spots = tiles(g)
    assert.are.same({ { 0, 0 }, { 228, 0 }, { 95, 38 }, { 133, 38 } }, { spots[1], spots[7], spots[8], spots[9] })
    assert.are.same({ x = 0, y = 0, w = 264, h = 74 }, g.bounds)
  end)

  it("keeps the bottom edge of a bar whose rows go up, and centres a short row on the axis", function()
    local g = layout.grid(3, 36, 2, 7, "centerup", 14)
    assert.are.same({ 76, 38 }, tiles(g)[1])
    assert.are.same({ x = 76, y = 38, w = 112, h = 36 }, g.bounds)
  end)

  it("lays centred columns that stack leftward from the bar's right edge", function()
    local g = layout.grid(5, 30, 2, 2, "middleleft", 6)
    assert.are.same({ 94, 62 }, { g.layerW, g.layerH })
    local spots = tiles(g)
    assert.are.same({ { 64, 0 }, { 64, 32 }, { 0, 16 } }, { spots[1], spots[2], spots[5] })
    assert.are.same({ x = 0, y = 0, w = 94, h = 62 }, g.bounds)
  end)

  it("runs a bar's lines from the end its way names, starting the next after the most in one", function()
    -- By way, the first, second and fourth of five icons, three to a line, from the corner of a room of 3 by 2.
    local expected = {
      rightdown = { { 0, 0 }, { 10, 0 }, { 0, 10 } },
      rightup = { { 0, 10 }, { 10, 10 }, { 0, 0 } },
      leftdown = { { 20, 0 }, { 10, 0 }, { 20, 10 } },
      leftup = { { 20, 10 }, { 10, 10 }, { 20, 0 } },
      downright = { { 0, 0 }, { 0, 10 }, { 10, 0 } },
      downleft = { { 10, 0 }, { 10, 10 }, { 0, 0 } },
      upright = { { 0, 20 }, { 0, 10 }, { 10, 20 } },
      upleft = { { 10, 20 }, { 10, 10 }, { 0, 20 } },
    }
    for grow, places in pairs(expected) do
      local spots = tiles(layout.grid(5, 9, 1, 3, grow, 6))
      assert.are.same(places, { spots[1], spots[2], spots[4] }, grow)
    end
  end)

  it("runs a bar with one way to grow in a single line past the most in one, its first icon staying still", function()
    for grow, step in pairs({ right = { 10, 0 }, left = { -10, 0 }, down = { 0, 10 }, up = { 0, -10 } }) do
      local first
      for _, count in ipairs({ 1, 5, 8 }) do
        local g = layout.grid(count, 9, 1, 3, grow, 6)
        local spots = tiles(g)
        local place = { spots[1][1] - g.originX, spots[1][2] - g.originY }
        first = first or place
        assert.are.same(first, place, grow)
        assert.are.same(
          { spots[1][1] + (count - 1) * step[1], spots[1][2] + (count - 1) * step[2] },
          spots[count],
          grow
        )
        assert.are.equal(count * 10 - 1, math.max(g.bounds.w, g.bounds.h))
      end
    end
  end)

  it("bounds an empty group one row deep with its sides meeting at the axis", function()
    assert.are.same({ x = 132, y = 0, w = 0, h = 36 }, layout.grid(0, 36, 2, 7, "centerdown", 14).bounds)
  end)

  it(
    "fills a width with icons of one whole size, what is over spread between them, within what an icon can be",
    function()
      local cases = {
        { { 220, 6, 2 }, { 35, 2 } },
        { { 223, 6, 2 }, { 35, 2.6 } },
        { { 90, 1, 2 }, { 90, 2 } },
        { { 20, 4, 2 }, { 12, 2 } },
        { { 2000, 3, 2 }, { 100, 2 } },
        { { 600, 2, 8, { min = 100, max = 250 } }, { 250, 8 } },
      }
      for _, case in ipairs(cases) do
        assert.are.same(case[2], { layout.fill(table.unpack(case[1])) })
      end
    end
  )

  it("keeps the middle of an empty line where it is at any width", function()
    for _, grow in ipairs({ "centerdown", "right", "left" }) do
      local own, fitted = layout.grid(0, 36, 2, 7, grow, 14), layout.grid(0, 36, 2, 7, grow, 14, nil, 600)
      assert.are.equal(own.bounds.x, fitted.bounds.x, grow)
    end
  end)

  it("fits a bar's longest line to a width on whole units, whichever way it grows", function()
    for _, way in ipairs(grows.ALL) do
      for count = 1, 9 do
        local n = layout.across(count, 4, way.id)
        local g = layout.grid(count, 36, 2, 4, way.id, 14, nil, 301)
        local left, right = math.huge, -math.huge
        for _, spot in ipairs(tiles(g)) do
          assert.are.same({ spot[1] // 1, spot[2] // 1 }, spot)
          left, right = math.min(left, spot[1]), math.max(right, spot[1] + g.w)
        end
        local about = way.id .. " " .. count
        assert.are.same({ g.bounds.x + g.originX, g.bounds.w }, { left, right - left }, about)
        assert.are.equal(n * 100 + (n - 1) * 2 < 301 and n * 100 + (n - 1) * 2 or 301, g.bounds.w, about)
      end
    end
  end)

  it("hangs what is anchored to an element with no size from that element's own target", function()
    local positions = layout.resolve({ rotation = at(-100, -400) }, {
      major = { target = "rotation", side = "bottom", align = "center", gap = 10, offset = 0 },
      utility = { target = "major", side = "bottom", align = "center", gap = 4, offset = 0 },
    }, {
      rotation = { x = 0, y = 0, w = 200, h = 40 },
      major = { x = 0, y = 0, w = 0, h = 0 },
      utility = { x = 0, y = 0, w = 100, h = 20 },
    })
    assert.are.same(at(-50, -356), positions.utility)
  end)

  it("places what is anchored to an element not built, such as an empty buff group, as if it had no size", function()
    local positions = { rotation = at(-100, -400), buffs1 = at(300, -300), upkeepBuffs = at(-999, -999) }
    local anchors = {
      major = { target = "rotation", side = "bottom", align = "center", gap = 10, offset = 0 },
      utility = { target = "major", side = "bottom", align = "center", gap = 4, offset = 0 },
      upkeepBuffs = { target = "buffs1", side = "top", align = "left", gap = 0, offset = 0 },
    }
    local none = { x = 0, y = 0, w = 0, h = 0 }
    local bounds = {
      rotation = { x = 0, y = 0, w = 200, h = 40 },
      utility = { x = 0, y = 0, w = 100, h = 20 },
      upkeepBuffs = { x = 0, y = 0, w = 100, h = 30 },
    }
    local missing = layout.resolve(positions, anchors, bounds)
    bounds.major, bounds.buffs1 = none, none
    local empty = layout.resolve(positions, anchors, bounds)
    assert.are.same(empty.utility, missing.utility)
    assert.are.same(empty.upkeepBuffs, missing.upkeepBuffs)
  end)
end)

describe("layout.inside", function()
  -- How far a box w by h with its top left at x, y goes to be in a window 1000 by 600.
  local function way(x, y, w, h)
    return { layout.inside({ x = x, y = y, w = w, h = h }, 1000, 600) }
  end

  it("goes as far as brings all of a box into the window, in whole units, and nowhere with that unknown", function()
    assert.are.same({ 0, 0 }, way(-500, -600, 1000, 600))
    assert.are.same({ -50, -20 }, way(450, -80, 100, 100))
    assert.are.same({ 30, 10 }, way(-530, -610, 100, 100))
    assert.are.same({ -1, 1 }, way(400.4, -600.4, 100, 100))
    assert.are.same({ 0, 0 }, { layout.inside({ x = 9000, y = 0, w = 10, h = 10 }, nil, nil) })
  end)

  it("has a box larger than the window fill it, and leaves one that does", function()
    assert.are.same({ 0, 0 }, way(-560, -700, 1200, 800))
    assert.are.same({ -100, 50 }, way(-400, -650, 1200, 600))
  end)
end)

describe("layout.clearWay", function()
  -- The way from a line 30 tall at y, in a window 1000 tall, placed against a target 40 tall at targetY.
  local function way(y, targetY)
    local target = targetY and { x = 0, y = targetY, w = 200, h = 40 }
    return layout.clearWay({ x = 0, y = y, w = 100, h = 30 }, target, 1000)
  end

  it(
    "goes away from what is close over or under a line, and else from the nearer of the window's top and bottom",
    function()
      assert.are.same({ "down", "up" }, { way(-800), way(-200) })
      for _, gap in ipairs({ -4, 0, 80 }) do
        assert.are.same({ "up", "down" }, { way(-800, -800 + 30 + gap), way(-200, -200 - 40 - gap) }, gap)
      end
      -- Too far to cover, or beside the line.
      assert.are.same({ "down", "up" }, { way(-800, -800 + 30 + 90), way(-200, -200 - 40 - 90) })
      assert.are.same({ "down", "up" }, { way(-800, -805), way(-200, -205) })
    end
  )

  it("never goes where not one more line is in the window", function()
    assert.are.same({ "up", "down" }, { way(-970, -936), way(-971, -937) })
    assert.are.same({ "down", "up" }, { way(-60, -104), way(-59, -103) })
  end)
end)

describe("layout.line", function()
  local MAX, SIZE, GAP, MARGIN = 10, 30, 2, 3

  -- The line of count icons with foot pixels under each, up to per to a line, and each icon's top left from its place.
  local function line(count, align, grow, foot, per, over)
    local g = layout.line(count, MAX, SIZE, foot or 0, GAP, MARGIN, align, grow, nil, per or MAX, over or "up")
    local icons = {}
    for i = 1, count do
      local x, y = layout.at(g, i)
      icons[i] = { x - g.originX, y - g.originY }
    end
    return g, icons
  end

  it("gathers icons at the row's own end in reading order by default", function()
    local first = { left = 3, right = 3 + 8 * 32, centre = 3 + 4 * 32 }
    for align, x in pairs(first) do
      local g, icons = line(2, align, "default")
      assert.are.same({ { x, 3 }, { x + 32, 3 } }, icons)
      assert.are.same({ x = x, y = 3, w = 62, h = 30 }, g.bounds)
      assert.are.same({ 0, 0, 324, 36 }, { g.originX, g.originY, g.layerW, g.layerH })
    end
  end)

  it("starts another line past the most it has room for, gathered at the same end over or under the first", function()
    local starts = { left = 3, right = 3 + 7 * 32, centre = 3 + 7 * 16 }
    for align, x in pairs(starts) do
      for over, y in pairs({ up = 3 - 35, down = 3 + 35 }) do
        local g, icons = line(MAX + 3, align, "default", 3, nil, over)
        assert.are.same({ { 3, 3 }, { 3 + 9 * 32, 3 }, { x, y } }, { icons[1], icons[MAX], icons[MAX + 1] })
        assert.are.same({ x = 3, y = math.min(3, y), w = 318, h = 33 + 35 }, g.bounds)
        assert.are.same({ { x = 3, y = 3, w = 318, h = 33 } }, { g.first, (line(MAX, align, "default", 3)).first })
        assert.are.same({ 0, over == "up" and 35 or 0, 324, 39 + 35 }, { g.originX, g.originY, g.layerW, g.layerH })
      end
    end
  end)

  it("keeps the end its icons gather at where it is as they fill a width", function()
    local size, gap = layout.fill(501, MAX, GAP)
    for align, side in pairs({ left = 0, right = 1, centre = 0.5 }) do
      local own = line(MAX, align, "default").bounds
      local fit = { size = size, gap = gap }
      local g = layout.line(MAX, MAX, SIZE, 0, GAP, MARGIN, align, "default", nil, MAX, "up", fit)
      assert.are.equal(501, g.bounds.w)
      assert.is_true(math.abs(own.x + own.w * side - g.bounds.x - g.bounds.w * side) < 1, align)
    end
  end)

  it("runs from where a lone icon sits, or both ways from it", function()
    local _, alone = line(1, "centre", "default")
    local x = alone[1][1]
    local expected = {
      right = { { x, 3 }, { x + 32, 3 }, { x + 64, 3 } },
      left = { { x, 3 }, { x - 32, 3 }, { x - 64, 3 } },
      center = { { x - 32, 3 }, { x, 3 }, { x + 32, 3 } },
      down = { { x, 3 }, { x, 40 }, { x, 77 } },
      up = { { x, 3 }, { x, -34 }, { x, -71 } },
      -- Two to a line, with the bar under each.
      rightup = { { x, 3 }, { x + 32, 3 }, { x, -34 } },
      downleft = { { x, 3 }, { x, 40 }, { x - 32, 3 } },
      centerdown = { { x - 16, 3 }, { x + 16, 3 }, { x, 40 } },
    }
    for grow, places in pairs(expected) do
      local _, icons = line(3, "centre", grow, 5, 2)
      assert.are.same(places, icons, grow)
    end
  end)

  it("holds every icon and its foot in the layer, bounds round the shown ones, and its place at any count", function()
    local all = { "default" }
    for _, way in ipairs(grows.ALL) do
      all[#all + 1] = way.id
    end
    for _, align in ipairs({ "left", "centre", "right" }) do
      for _, grow in ipairs(all) do
        local full = line(MAX, align, grow, 5, 4)
        for count = 0, MAX + 3 do
          local g, icons = line(count, align, grow, 5, 4)
          if count <= MAX then
            assert.are.same(
              { full.originX, full.originY, full.layerW, full.layerH },
              { g.originX, g.originY, g.layerW, g.layerH }
            )
          end
          local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
          for _, icon in ipairs(count > 0 and icons or { select(2, line(1, align, grow, 5, 4))[1] }) do
            x1, y1 = math.min(x1, icon[1]), math.min(y1, icon[2])
            x2, y2 = math.max(x2, icon[1] + SIZE), math.max(y2, icon[2] + SIZE + 5)
          end
          assert.are.same({ x = x1, y = y1, w = x2 - x1, h = y2 - y1 }, g.bounds, grow)
          assert.is_true(x1 + g.originX >= MARGIN and y1 + g.originY >= MARGIN)
          assert.is_true(x2 + g.originX <= g.layerW - MARGIN and y2 + g.originY <= g.layerH - MARGIN)
        end
      end
    end
  end)
end)
