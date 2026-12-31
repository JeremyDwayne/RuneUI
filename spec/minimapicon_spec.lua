local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local minimapicon = require("src/elements/minimapicon")
local mouse = require("spec/support/mouse")

local BOX = { x = 1400, y = 20, w = 200, h = 200 }

-- The appearance's minimap fields as saved by default, with changes.
local function settings(changes)
  local s = { minimapButton = true, minimapLock = true, minimapSpot = 875, minimapX = 0, minimapY = 0 }
  for key, value in pairs(changes or {}) do
    s[key] = value
  end
  return s
end

describe("minimapicon", function()
  before_each(function()
    fake.reset()
    fake.global = true
  end)
  after_each(function()
    fake.global = false
  end)

  -- A button on a root with the minimap at BOX, shown for changes. Returns the button, what its deps were called
  -- with, press() pressing it where it sits, and dragBy(dx, dy) moving the cursor from there.
  local function shown(changes)
    local root = fake.component()
    root:SetSize(1710, 1041)
    local calls = { opened = 0 }
    local icon = minimapicon.create(root, {
      open = function()
        calls.opened = calls.opened + 1
        if calls.window then
          draw.hitArea(draw.rect(root, 0, 0, 0, 1710, 1041))
        end
      end,
      box = function()
        return BOX
      end,
      moved = function(lock, spot, x, y)
        calls.moved = { lock, spot, x, y }
      end,
    })
    icon.update(settings(changes), BOX)
    local handle = fake.find(function(c, d)
      return d.parent == icon.layer and fake.hasHook(c, "ONMOUSEOVER")
    end)
    -- The hit area on the root that takes the button's press, hidden until the mouse reaches the button.
    local far = nil
    for _, c in ipairs(fake.created) do
      if c.parent == root and fake.hasHook(c, "ONRELEASE") then
        far = c
      end
    end
    local function press()
      fake.hook(handle, "ONMOUSEOVER")
      fake.mouse.x, fake.mouse.y = icon.layer.x + 2, 500
      fake.hook(far, "ONCLICK", 2, 2)
    end
    local function dragBy(dx, dy)
      fake.mouse.x, fake.mouse.y = fake.mouse.x + dx, fake.mouse.y + dy
      grab.follow()
    end
    return icon, calls, press, dragBy, far
  end

  it("keeps its size and its spot on the border at any HUD scale, and drags with the mouse", function()
    local icon, _, press, dragBy = shown()
    draw.scale(draw.screen(icon.layer), 2)
    icon.update(settings(), BOX)
    assert.are.same({ 1384, 104, minimapicon.SIZE }, { icon.layer.x, icon.layer.y, icon.layer.width })
    press()
    dragBy(100, -90)
    assert.are.same({ 1484, 4 }, { icon.layer.x, icon.layer.y })
  end)

  it("finds a point round a box's border and the border point nearest another", function()
    assert.are.same({ 1400, 20 }, { minimapicon.point(BOX, 0) })
    assert.are.same({ 1600, 120 }, { minimapicon.point(BOX, 0.375) })
    assert.are.same({ 1400, 120 }, { minimapicon.point(BOX, 0.875) })
    assert.are.same({ 0.125, 10 }, { minimapicon.nearest(BOX, 1500, 30) })
    assert.are.same({ 0.625, 30 }, { minimapicon.nearest(BOX, 1500, 250) })
  end)

  it("rides the minimap's border, follows it, and hides with it or when turned off", function()
    local icon, _, _, _, far = shown()
    local layer = icon.layer
    assert.are.same({ 1384, 104, true }, { layer.x, layer.y, fake.shown(layer) })
    icon.update(settings(), { x = 1000, y = 20, w = 200, h = 200 })
    assert.are.equal(984, layer.x)
    fake.writes = 0
    icon.update(settings(), { x = 1000, y = 20, w = 200, h = 200 })
    assert.are.equal(0, fake.writes)
    mouse.to(layer.x + 10, layer.y + 10)
    assert.is_true(fake.shown(far))
    icon.update(settings(), nil)
    assert.are.same({ false, false }, { fake.shown(layer), fake.shown(far) })
    icon.update(settings({ minimapButton = false }), BOX)
    assert.is_false(fake.shown(layer))
    icon.update(settings({ minimapLock = false, minimapX = 300, minimapY = 400 }), nil)
    assert.are.same({ 300, 400, true }, { layer.x, layer.y, fake.shown(layer) })
  end)

  it("opens the options on a click, but not while the game's right click menu is open", function()
    local icon, calls, press, _, far = shown()
    press()
    assert.is_true(icon.hovered())
    fake.hook(far, "ONRELEASE")
    -- The cursor is off the button by then, so it no longer counts as hovered.
    assert.are.same({ 1, false }, { calls.opened, icon.hovered() })
    fake.mouse.menu = true
    press()
    fake.hook(far, "ONRELEASE")
    assert.are.same({ 1, nil }, { calls.opened, calls.moved })
  end)

  it("stays hovered after a click with the mouse still on it, unless the options opened over it", function()
    for _, covered in ipairs({ false, true }) do
      fake.reset()
      local icon, calls = shown()
      calls.window = covered
      mouse.to(icon.layer.x + 16, icon.layer.y + 16)
      mouse.down()
      mouse.up()
      assert.are.same({ 1, not covered }, { calls.opened, icon.hovered() })
    end
  end)

  it("locks to the border when dropped near it and stays where it is dropped away from it", function()
    local icon, calls, press, dragBy, far = shown()
    press()
    dragBy(100, -90)
    assert.are.same({ 1484, 4 }, { icon.layer.x, icon.layer.y })
    fake.hook(far, "ONRELEASE")
    assert.are.same({ true, 125, 1484, 4 }, calls.moved)
    icon.update(settings(), BOX)
    press()
    dragBy(-300, 200)
    fake.hook(far, "ONRELEASE")
    assert.are.same({ { false, nil, 1084, 304 }, 0 }, { calls.moved, calls.opened })
  end)

  it("lets go of a press the right click menu opened on, and stays hovered with the cursor still on it", function()
    local icon, calls, press, _, far = shown()
    press()
    assert.are.equal(1710, far.width)
    fake.mouse.y = icon.layer.y + 2
    fake.mouse.menu = true
    grab.follow()
    assert.are.same({ 32, true, 0 }, { far.width, icon.hovered(), calls.opened })
  end)

  it("sits on the round backing image, and on a gold edged tile without one", function()
    local function parts(deps)
      local icon = minimapicon.create(fake.component(), deps)
      local tile, round = 0, nil
      for _, c in ipairs(fake.created) do
        if c.parent == icon.layer and c.hidden ~= true then
          if c.rgb == 0x111417 then
            tile = tile + 1
          end
          round = c.sprite or round
        end
      end
      return { tile, round }
    end
    assert.are.same({ 1, nil }, parts({}))
    assert.are.same({ 0, "ring" }, parts({ ring = "ring" }))
  end)

  it("shows a letter while there is no logo", function()
    local function letter(deps)
      fake.reset()
      minimapicon.create(fake.component(), deps).layer.hidden = false
      return fake.find(function(_, d)
        return d.content == "R"
      end) ~= nil
    end
    assert.are.same({ true, false }, { letter({}), letter({ image = "logo" }) })
  end)

  it("keeps a free button inside the window", function()
    local icon = shown({ minimapLock = false, minimapX = 5000, minimapY = -40 })
    assert.are.same({ 1710 - 32, 0 }, { icon.layer.x, icon.layer.y })
  end)

  it("goes back where it was on Esc mid drag", function()
    local icon, calls, press, dragBy = shown()
    press()
    dragBy(-300, 200)
    assert.is_true(grab.cancel())
    assert.are.same({ 1384, 104, nil }, { icon.layer.x, icon.layer.y, calls.moved })
    assert.is_false(grab.cancel())
  end)

  it("leaves nothing over the game where it was, as another profile puts it elsewhere", function()
    local icon, calls, press, dragBy, far = shown({ minimapLock = false, minimapX = 500, minimapY = 490 })
    press()
    dragBy(-100, -60)
    fake.hook(far, "ONRELEASE")
    assert.are.same({ 400, 430 }, { calls.moved[3], calls.moved[4] })
    icon.update(settings({ minimapLock = false, minimapX = 400, minimapY = 430 }), BOX)
    local over = { icon.hovered(), far.hidden }
    icon.update(settings({ minimapLock = false, minimapX = 900, minimapY = 430 }), BOX)
    assert.are.same({ { true, false }, { false, true } }, { over, { icon.hovered(), far.hidden } })
  end)

  it("comes back into a game window that got smaller while it is off the minimap", function()
    local icon, calls, press, dragBy, far = shown()
    local free = settings({ minimapLock = false, minimapX = 1600, minimapY = 300 })
    icon.redraw(free, 1, false)
    draw.screen(icon.layer):SetSize(1366, 768)
    icon.redraw(free, 1, true)
    assert.are.same({ 1366 - minimapicon.SIZE, 300 }, { icon.layer.x, icon.layer.y })
    -- One while it is held leaves the drag to lock to the minimap.
    press()
    icon.redraw(free, 1, true)
    dragBy(1400 - 1366, -200)
    fake.hook(far, "ONRELEASE")
    assert.is_true(calls.moved[1])
  end)

  it("stays inside the game window on the border of a minimap at its edge, and as it is dragged", function()
    local icon, calls, press, dragBy, far = shown()
    local edge = { x = 1500, y = 0, w = 210, h = 200 }
    icon.update(settings({ minimapSpot = 250 }), edge)
    assert.are.equal(1710 - minimapicon.SIZE, icon.layer.x)
    icon.update(settings({ minimapLock = false, minimapX = 500, minimapY = 1000 }), BOX)
    press()
    dragBy(-900, 400)
    assert.are.same({ 0, 1041 - minimapicon.SIZE }, { icon.layer.x, icon.layer.y })
    fake.hook(far, "ONRELEASE")
    assert.are.same({ false, 0, 1041 - minimapicon.SIZE }, { calls.moved[1], calls.moved[3], calls.moved[4] })
  end)

  it("draws the button again over what covers it, with a ring round it, for as long as it is pointed out", function()
    local icon, calls = shown({ minimapLock = false, minimapX = 500, minimapY = 300 })
    local root = fake.parentOf(fake.parentOf(icon.layer))
    local over = draw.span(root)
    draw.hitArea(draw.rect(over, 0, 0, 0, 1710, 1041))
    local before, moves = fake.live(root), 0
    icon.mark(over, function()
      moves = moves + 1
    end)
    local ring, copy = fake.created[#fake.created - 1], nil
    for _, c in ipairs(fake.created) do
      if fake.under(c, over) and c.width == minimapicon.SIZE and fake.hasHook(c, "ONMOUSEOVER") then
        copy = fake.parentOf(c)
      end
    end
    local function at()
      return { copy.x, copy.y, ring.x, ring.y, ring.width }
    end
    assert.are.same({ x = 493, y = 293, w = 46, h = 46 }, icon.at())
    assert.are.same({ 500, 300, 493, 293, 46 }, at())
    mouse.to(516, 316)
    assert.is_true(icon.hovered())
    mouse.pull(516, 316, 316, 376, grab.follow)
    assert.are.same({ 300, 360, 293, 353, 46 }, at())
    mouse.up()
    assert.are.same({ false, nil, 300, 360 }, calls.moved)
    icon.update(settings({ minimapLock = false, minimapX = 300, minimapY = 360 }), BOX)
    assert.are.same({ 1, 300, 300 }, { moves, icon.layer.x, copy.x })
    -- It hides with the button, as the world map opens or the player turns the button off.
    draw.hideHud(true, true)
    assert.is_false(fake.shown(ring))
    draw.hideHud(false)
    assert.is_true(fake.shown(ring))
    icon.update(settings({ minimapButton = false }), BOX)
    assert.are.same({ false, false }, { fake.shown(ring), fake.shown(copy) })
    assert.is_nil(icon.at())
    icon.mark(nil)
    assert.are.equal(before, fake.live(root))
  end)
end)
