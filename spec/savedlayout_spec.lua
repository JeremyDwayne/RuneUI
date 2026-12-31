local bardefs = require("src/settings/bardefs")
local fakeStore = require("spec/support/fake_store")
local layout = require("src/lib/layout")
local savedlayout = require("src/settings/savedlayout")

describe("savedlayout", function()
  it("resets positions to the defaults", function()
    local s = savedlayout.load(fakeStore())
    s.setPosition("player", { x = 1, y = 2, anchorX = 0, anchorY = 0 })
    s.resetPositions()
    assert.are.same(savedlayout.DEFAULT_POSITIONS.player, s.positions().player)
  end)

  it("starts the major bar at its default height or the one saved, whatever the window's", function()
    local store = fakeStore()
    local s = savedlayout.load(store, 825 / 1.05, 1100 / 1.05)
    assert.are.equal(-248, s.positions().major.y)
    s.startAt(330)
    assert.are.equal(-420, savedlayout.load(store, 1000, 1600).positions().major.y)
    s.resetPositions()
    assert.are.equal(-315, savedlayout.load(store, 1000, 1600).positions().major.y)
  end)

  it("places an element added since the layout was saved at its default", function()
    local player = { x = 1, y = 2, anchorX = 0, anchorY = 0 }
    local s = savedlayout.load(fakeStore({ layout = { player = player } }))
    assert.are.same(player, s.positions().player)
    assert.are.same(savedlayout.DEFAULT_POSITIONS.ammoIcon, s.positions().ammoIcon)
  end)

  it("round-trips anchors through the store, restoring floats as integers", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    s.setAnchor("player", { target = "target", side = "top", align = "left", gap = 4, offset = -3 })
    local saved = store.data.anchors.player
    saved.gap = 4.0
    saved.offset = -3.0
    local anchor = savedlayout.load(store).anchors().player
    assert.are.same({ target = "target", side = "top", align = "left", gap = 4, offset = -3 }, anchor)
    assert.are.equal("integer", math.type(anchor.gap))
  end)

  it("anchors an element added since anchors were saved by its default, until it is placed", function()
    local store = fakeStore({
      anchors = { player = { target = "rotation", side = "left", align = "bottom", gap = 0, offset = 0 } },
      layout = { target = { x = 5, y = 6, anchorX = 0.5, anchorY = 1 } },
    })
    local anchors = savedlayout.load(store).anchors()
    assert.are.same(savedlayout.DEFAULT_ANCHORS.playerDebuffs, anchors.playerDebuffs)
    assert.is_nil(anchors.target)
  end)

  it("removes an anchor, keeping it removed across loads", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    s.setPosition("player", { x = 1, y = 2, anchorX = 0.5, anchorY = 1 })
    s.setAnchor("player", nil)
    assert.is_nil(savedlayout.load(store).anchors().player)
    assert.is_not_nil(savedlayout.load(store).anchors().target)
  end)

  it("moves an element from its place or on its anchor, saving none of it until told", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    local start = savedlayout.DEFAULT_POSITIONS.meter
    s.moveElement("meter", 30, -7)
    s.moveElement("meter", -10, 2)
    local moved = { x = start.x + 20, y = start.y - 5, anchorX = 0.5, anchorY = 1 }
    assert.are.same({ moved, start }, { s.positions().meter, savedlayout.load(store).positions().meter })
    s.saveLayout()
    assert.are.same(moved, savedlayout.load(store).positions().meter)
    -- The gap grows away from the side it hangs from, and the offset along it.
    for side, to in pairs({ left = { -24, -5 }, right = { 16, -5 }, top = { 1, 20 }, bottom = { -9, 20 } }) do
      local align = layout.ALIGNS[side][1]
      s.setAnchor("meter", { target = "player", side = side, align = align, gap = -4, offset = 0 })
      s.moveElement("meter", 20, -5)
      local anchor = s.anchors().meter
      assert.are.same({ to[1], to[2], "player", align }, { anchor.gap, anchor.offset, anchor.target, anchor.align })
    end
  end)

  it("drops saved anchors with unknown elements, sides or alignments, and cycles", function()
    local s = savedlayout.load(fakeStore({
      anchors = {
        player = { target = "rotation", side = "left", align = "left", gap = 0, offset = 0 },
        rotation = { target = "player", side = "under", align = "top", gap = 0, offset = 0 },
        target = { target = "target", side = "left", align = "top", gap = 0, offset = 0 },
        resource = { target = "nowhere", side = "top", align = "center", gap = 0, offset = 0 },
        major = { target = "resource", side = "top", align = "center", gap = 2.0, offset = 0 },
        bogus = { target = "player", side = "left", align = "top", gap = 0, offset = 0 },
      },
    }))
    local anchors = s.anchors()
    assert.are.same({ target = "resource", side = "top", align = "center", gap = 2, offset = 0 }, anchors.major)
    assert.is_nil(anchors.player or anchors.rotation or anchors.target or anchors.resource or anchors.bogus)
  end)

  it("resets anchors to the defaults along with positions", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    assert.are.same(savedlayout.DEFAULT_ANCHORS, s.anchors())
    s.setAnchor("player", nil)
    s.setAnchor("target", { target = "player", side = "left", align = "top", gap = 0, offset = 0 })
    s.resetPositions()
    assert.are.same(savedlayout.DEFAULT_ANCHORS, s.anchors())
    assert.are.same(savedlayout.DEFAULT_ANCHORS, savedlayout.load(store).anchors())
  end)

  it("raises the default HUD to keep the major group 31.5% of the window height above its bottom", function()
    for height, majorY in pairs({ [1041] = -328, [1440] = -454 }) do
      local positions = savedlayout.load(fakeStore(), height, 1710).positions()
      local shift = majorY - savedlayout.DEFAULT_POSITIONS.major.y
      assert.are.equal(majorY, positions.major.y)
      assert.are.equal(savedlayout.DEFAULT_POSITIONS.player.y + shift, positions.player.y)
      assert.are.equal(savedlayout.DEFAULT_POSITIONS.major.x, positions.major.x)
      -- The sidebar starts on the window's left edge, 30% of the way down it.
      assert.are.same({ x = -855, y = -math.floor(height * 0.7), anchorX = 0.5, anchorY = 1 }, positions.sidebar)
      -- The boss frame starts a tenth of the window right of its middle, 18% of the way down it.
      assert.are.same({ x = 171, y = -math.floor(height * 0.82), anchorX = 0.5, anchorY = 1 }, positions.boss)
    end
  end)

  it("hangs adrenaline from Rotation with the global cooldown on top of it, 2 px under the tiles", function()
    local s = savedlayout.load(fakeStore())
    local bounds = {
      major = { x = 0, y = 0, w = 331, h = 35 },
      rotation = { x = 0, y = 0, w = 376, h = 40 },
      resource = { x = 0, y = 0, w = 376, h = bardefs.defaults("resource").height },
      globalbar = { x = 0, y = 0, w = 376, h = bardefs.defaults("globalbar").height },
    }
    local at = layout.resolve(s.positions(), s.anchors(), bounds)
    local function rect(name)
      return layout.rect(at[name], bounds[name])
    end
    local rotation, globalbar, resource = rect("rotation"), rect("globalbar"), rect("resource")
    assert.are.same({ 4, rotation.y + rotation.h + 2, resource.y }, { globalbar.h, globalbar.y, globalbar.y + 4 })
    local anchor = s.anchors().globalbar
    assert.are.same({ "resource", "top", 0 }, { anchor.target, anchor.side, anchor.gap })
    -- With nothing anchored, each sits where its anchor puts it.
    for _, name in ipairs({ "globalbar", "resource" }) do
      local free = savedlayout.DEFAULT_POSITIONS[name]
      assert.are.same({ free.x, free.y }, { at[name].x, at[name].y }, name)
    end
  end)

  it("starts the party grid free, a quarter of the window in and centred down it, or clear of Conjures", function()
    for _, size in ipairs({ { 1710, 1041, -428, -663 }, { 2560, 1440, -640, -824 } }) do
      local s = savedlayout.load(fakeStore(), size[2], size[1])
      assert.are.same({ x = size[3], y = size[4], anchorX = 0.5, anchorY = 1 }, s.positions().party)
      assert.is_nil(s.anchors().party)
    end
  end)

  it("keeps what is at an edge of the window there, and the rest by its bottom middle, as the HUD is scaled", function()
    local store = fakeStore()
    local s = savedlayout.load(store, 1000, 1800)
    local function put(name, x, y)
      s.setPosition(name, { x = x, y = y, anchorX = 0.5, anchorY = 1 })
    end
    put("sidebar", -900, -650)
    put("player", -300, -400)
    put("party", 700, -990)
    local function places(from)
      local p, out = from.positions(), {}
      for i, name in ipairs({ "sidebar", "player", "party" }) do
        assert.are.same({ 0.5, 1 }, { p[name].anchorX, p[name].anchorY })
        out[i] = { p[name].x, p[name].y }
      end
      return out
    end
    local start = { { -900, -650 }, { -300, -400 }, { 700, -990 } }
    assert.are.same(start, places(s))
    -- At 200% the window is half as large in the HUD's units.
    s.setWindow(500, 900)
    local scaled = { { -450, -650 }, { -300, -400 }, { 250, -490 } }
    assert.are.same(scaled, places(s))
    assert.are.same(scaled, places(savedlayout.load(store, 500, 900)))
    s.setWindow(1000, 1800)
    assert.are.same(start, places(s))
  end)

  it("snaps by default and saves turning it off", function()
    local store = fakeStore()
    assert.is_true(savedlayout.load(store).snap())
    savedlayout.load(store).setSnap(false)
    assert.is_false(savedlayout.load(store).snap())
  end)

  it("keeps the grid's lines 16 apart until the player spaces them, and drops a spacing there is none of", function()
    local store = fakeStore({ editMode = { snap = false } })
    local s = savedlayout.load(store)
    assert.are.equal(16, s.gridStep())
    s.setGridStep(4)
    s = savedlayout.load(store)
    assert.are.same({ 4, false }, { s.gridStep(), s.snap() })
    s.setGridStep(3)
    store.data.editMode.grid = 500
    assert.are.same({ 4, 16 }, { s.gridStep(), savedlayout.load(store).gridStep() })
  end)

  it("gives what was anchored to a removed element its anchor, or its position when it had none", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    local below = { target = "custom9", side = "bottom", align = "center", gap = 4, offset = 0 }
    s.setAnchor("custom9", { target = "major", side = "bottom", align = "center", gap = 2, offset = 0 })
    s.setAnchor("utility", below)
    s.removeElement("custom9")
    assert.are.same({ "major", 2 }, { s.anchors().utility.target, s.anchors().utility.gap })
    s.setPosition("custom9", { x = 7, y = -90, anchorX = 0.5, anchorY = 1 })
    s.setAnchor("utility", below)
    s.removeElement("custom9")
    s = savedlayout.load(store)
    assert.is_nil(s.anchors().utility)
    assert.are.equal(7, s.positions().utility.x)
  end)

  it("places any added bar, each new one apart from the last, and keeps where it is dragged", function()
    local store = fakeStore()
    local s = savedlayout.load(store)
    assert.are_not.equal(s.positions().custom30.x, s.positions().custom31.x)
    assert.is_nil(s.positions().bogus)
    s.setPosition("custom30", { x = 7, y = -90, anchorX = 0.5, anchorY = 1 })
    assert.are.equal(7, savedlayout.load(store).positions().custom30.x)
  end)
end)
