local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local sidebar = require("src/elements/sidebar")

local label = samples.label

-- What the group window shows: three buttons, the last Leave Group, and the group size.
local function buttons()
  return {
    { static = 20, sprite = 25853 },
    { static = 19, sprite = 25851 },
    { static = 27, sprite = 25860, leave = true },
    { text = "2/50" },
  }
end

-- A sidebar on a root, its layer placed at 0, 300 as src/elements/view places an element. Returns it, the root, the
-- settings and a table whose blocked field stops a build.
local function create()
  local root = fake.component()
  local saved = settings.load(fakeStore())
  local state = { blocked = false, changes = 0 }
  local s = sidebar.create(root, {
    saved = saved,
    blocked = function()
      return state.blocked
    end,
    changed = function()
      state.changes = state.changes + 1
    end,
    pointed = function(static)
      state.pointed = static
    end,
    image = "logo",
    open = function()
      state.opened = true
    end,
  })
  s.layer:SetPos(0, 300)
  return s, root, saved, state
end

-- The shown sprite component showing sprite, or nil.
local function icon(sprite)
  return fake.find(function(_, d)
    return d.sprite == sprite
  end)
end

-- The shown tab's arrow canvas, or nil.
local function arrow()
  return fake.find(function(_, d)
    return d.rects ~= nil
  end)
end

-- Whether the tab's arrow narrows to a point on its left.
local function pointsLeft()
  local rects = arrow().rects
  return rects[1].x < rects[#rects].x
end

-- Clicks the tab under its arrow.
local function pressTab()
  local a = arrow()
  fake.hook(
    fake.find(function(_, d)
      return d.hooks.ONCLICK ~= nil and d.x == a.x and d.y == a.y
    end),
    "ONCLICK"
  )
end

describe("sidebar.mode", function()
  -- The mode for a group window open in frame and listing two members, with the sidebar on, unfolded and able to
  -- draw unless o says.
  local function mode(frame, o)
    o = o or {}
    return sidebar.mode({
      on = o.on ~= false,
      collapsed = o.collapsed == true,
      map = o.map == true,
      frame = frame,
      open = o.open ~= false,
      members = o.members or 2,
      canDraw = o.canDraw ~= false,
    })
  end

  it("holds a window alone in its frame while the sidebar can draw, and draws row cells once it shows", function()
    assert.are.same({ held = true, sidebar = "full", tiles = true, cells = false }, mode("alone"))
    assert.are.same({ held = false, sidebar = "full", tiles = false, cells = true }, mode("alone", { canDraw = false }))
    assert.are.same({ held = true, sidebar = nil, tiles = false, cells = false }, mode("alone", { open = false }))
  end)

  it("has a tile while folded for Leave Group alone, so none with no one in the group to leave", function()
    assert.is_true(mode("alone", { collapsed = true }).tiles)
    assert.is_false(mode("alone", { collapsed = true, members = 0 }).tiles)
    assert.is_true(mode("alone", { members = 0 }).tiles)
  end)

  it("never holds a window sharing its frame, showing the sidebar's status and row cells", function()
    assert.are.same({ held = false, sidebar = "status", cells = true }, mode("shared"))
    assert.are.same({ held = false, sidebar = nil, cells = false }, mode("shared", { open = false }))
  end)

  it("draws only row cells for a window in no frame it can read", function()
    assert.are.same({ held = false, sidebar = nil, cells = true }, mode(nil))
  end)

  it("does nothing with party frames off or the map open", function()
    local none = { held = false, sidebar = nil, cells = false }
    assert.are.same(none, mode("alone", { on = false }))
    assert.are.same(none, mode("shared", { map = true }))
  end)
end)

describe("sidebar.status", function()
  it("keeps the group size and no button", function()
    assert.are.same({ { text = "2/50" } }, sidebar.status(buttons()))
  end)
end)

describe("sidebar.column", function()
  it("stacks the group size over the buttons two wide, with RuneUI's own after the last", function()
    local column = sidebar.column(buttons(), 0, 300)
    assert.are.same({
      x = 0,
      y = 300,
      w = 64,
      h = 88,
      tiles = {
        { x = 6, y = 306, w = 52, h = 16, text = "2/50" },
        { x = 6, y = 326, w = 24, h = 24, sprite = 25853, static = 20 },
        { x = 34, y = 326, w = 24, h = 24, sprite = 25851, static = 19 },
        { x = 6, y = 354, w = 24, h = 24, sprite = 25860, static = 27 },
      },
      band = { x = 0, y = 326, w = 64, h = 56 },
      logo = { x = 34, y = 354, w = 24, h = 24 },
    }, column)
  end)

  it("starts a row for RuneUI's own button when the game's fill theirs", function()
    local shown = buttons()
    shown[#shown + 1] = { static = 22, sprite = 25855 }
    local column = sidebar.column(shown, 0, 300)
    assert.are.same({ 116, { x = 6, y = 382, w = 24, h = 24 } }, { column.h, column.logo })
  end)
end)

describe("sidebar", function()
  before_each(fake.reset)

  it("draws the column at its layer with the tab inside its bounds, and writes nothing on a steady tick", function()
    local s = create()
    local column = s.update(true, buttons())
    assert.are.same({ 0, 300, 64 }, { column.x, column.y, column.w })
    assert.are.same({ x = 0, y = 0, w = 80, h = 88 }, s.bounds)
    assert.are.same({ 8, 28 }, { icon(25853).x, icon(25853).y })
    assert.are.same({ 36, 56 }, { icon("logo").x, icon("logo").y })
    assert.is_truthy(label("2/50"))
    assert.are.same({ 64, 26 }, { arrow().x, arrow().y })
    assert.is_true(pointsLeft())
    fake.writes = 0
    local _, again = s.update(true, buttons())
    assert.is_false(again)
    assert.are.equal(0, fake.writes)
  end)

  it("follows its layer, giving the column in screen places", function()
    local s = create()
    s.layer:SetPos(900, 120)
    local column = s.update(true, buttons())
    assert.are.same({ 900, 120 }, { column.x, column.y })
    assert.are.same({ 906, 146 }, { column.tiles[2].x, column.tiles[2].y })
    assert.are.same({ 8, 28 }, { icon(25853).x, icon(25853).y })
  end)

  it("hides a tile whose button the game stops showing", function()
    local s = create()
    s.update(true, buttons())
    local _, moved = s.update(true, { { static = 20, sprite = 25853 } })
    assert.is_true(moved)
    assert.is_truthy(icon(25853))
    assert.is_nil(icon(25851))
    assert.is_nil(label("2/50"))
  end)

  it("folds from a press on the tab to a Leave Group tile alone, or a bar of its own height, and unfolds", function()
    local s, _, saved, state = create()
    s.update(true, buttons())
    pressTab()
    assert.is_true(saved.sidebar().collapsed)
    assert.are.equal(1, state.changes)
    local column = s.update(true, buttons())
    assert.are.same({ { x = 6, y = 306, w = 24, h = 24, sprite = 25860, static = 27 } }, column.tiles)
    assert.are.same({ x = 0, y = 306, w = 36, h = 28 }, column.band)
    assert.are.same({ nil, nil, true }, { icon("logo"), icon(25853), icon(25860) ~= nil })
    assert.is_false(pointsLeft())
    assert.are.same({ x = 0, y = 0, w = 52, h = 40 }, s.bounds)
    assert.is_nil(s.update(true, nil))
    assert.are.same({ x = 0, y = 0, w = 24, h = 88 }, s.bounds)
    assert.are.same({ 8, 26 }, { arrow().x, arrow().y })
    pressTab()
    assert.is_false(saved.sidebar().collapsed)
    assert.is_truthy(s.update(true, buttons()))
    assert.is_truthy(icon("logo"))
  end)

  it("opens the options from a click on RuneUI's own button", function()
    local s, _, _, state = create()
    s.update(true, buttons())
    fake.hook(
      fake.find(function(_, d)
        return d.hooks.ONCLICK ~= nil and d.x == 34 and d.y == 54
      end),
      "ONCLICK"
    )
    assert.is_true(state.opened)
  end)

  it("says the cursor is on it while it rests on the game's buttons, redrawing as that changes", function()
    local s, _, _, state = create()
    s.update(true, buttons())
    local cover = fake.find(function(_, d)
      return d.hooks.ONMOUSEOVER ~= nil and d.width == 64 and d.height == 82
    end)
    assert.is_false(s.hovered)
    fake.hook(cover, "ONMOUSEOVER")
    assert.is_true(s.hovered)
    assert.are.equal(1, state.changes)
    fake.hook(cover, "ONMOUSELEAVE")
    assert.is_false(s.hovered)
    assert.are.equal(2, state.changes)
    fake.hook(cover, "ONMOUSEOVER")
    s.update(false, nil)
    assert.is_false(s.hovered)
  end)

  it("says which of the game's buttons the cursor is on", function()
    local s, _, _, state = create()
    s.update(true, buttons())
    -- The second tile, right of the first.
    local face = fake.find(function(_, d)
      return d.hooks.ONMOUSEOVER ~= nil and d.width == 24 and d.x == 34 and d.y == 26
    end)
    fake.hook(face, "ONMOUSEOVER")
    assert.are.equal(19, state.pointed)
    -- The first button goes, and the last slides under the cursor.
    s.update(true, { { static = 19, sprite = 25851 }, { static = 27, sprite = 25860 }, { text = "2/50" } })
    assert.are.equal(27, state.pointed)
    s.update(true, { { static = 19, sprite = 25851 }, { text = "2/50" } })
    assert.is_nil(state.pointed)
    s.update(true, buttons())
    assert.are.equal(19, state.pointed)
    -- Between the tiles it is on none.
    fake.hook(face, "ONMOUSELEAVE")
    assert.is_nil(state.pointed)
    s.update(true, buttons())
    assert.is_nil(state.pointed)
  end)

  it("keeps only its layer while the window is not shown or the sidebar is off, when edit mode leaves it be", function()
    local s, root, saved = create()
    s.update(true, buttons())
    assert.is_true(fake.live(root) > 1)
    assert.is_true(s.inUse)
    assert.is_nil(s.update(false, nil))
    assert.are.equal(1, fake.live(root))
    s.update(true, buttons())
    saved.setSidebar("on", false)
    assert.is_nil(s.update(true, buttons()))
    assert.are.equal(1, fake.live(root))
    assert.is_false(s.inUse)
  end)

  it("does not build while the options window is open, and stays once built", function()
    local s, root, _, state = create()
    state.blocked = true
    assert.is_false(s.canDraw())
    s.update(true, buttons())
    assert.are.equal(1, fake.live(root))
    state.blocked = false
    s.update(true, buttons())
    local built = fake.live(root)
    state.blocked = true
    assert.is_true(s.canDraw())
    s.update(true, buttons())
    assert.are.equal(built, fake.live(root))
  end)
end)
