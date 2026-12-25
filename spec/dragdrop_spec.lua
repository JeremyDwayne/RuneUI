-- Drags of handles inside another layer: src/ui/dragdrop over src/ui/grab, by a mouse that lets go as the game's does.
local fake = require("spec/support/fake_ui")
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")

-- Where the layer of the handles is in the game window.
local X, Y = 200, 100

describe("dragdrop", function()
  local drag, seen, handles

  -- Two handles 30 px square beside each other, from 10, 5 on a layer 80 by 40. seen is what the drags told.
  before_each(function()
    fake.reset()
    local root = fake.component()
    root:SetSize(1000, 600)
    local layer = draw.new(ui.Layer, root)
    draw.pos(layer, X, Y)
    draw.size(layer, 80, 40)
    seen = { finished = 0 }
    drag = dragdrop.create(layer, {
      move = function(handle, x, y)
        seen.moved = { handle.name, x, y }
      end,
      drop = function(handle)
        seen.dropped = handle.name
      end,
      click = function(handle)
        seen.clicked = handle.name
      end,
      finish = function()
        seen.finished = seen.finished + 1
        if seen.back ~= nil then
          seen.back()
        end
      end,
      hover = function(handle)
        seen.on = handle and handle.name
      end,
    })
    handles = {}
    for i, name in ipairs({ "first", "second" }) do
      local box = { x = 30 * i - 20, y = 5, w = 30, h = 30 }
      handles[i] = { name = name, edge = draw.hitArea(draw.rect(layer, 0, 0, 0, 0, 0)), box = box }
      drag.add(handles[i])
    end
  end)

  it("drags a handle pressed anywhere on it, however far the cursor goes at once", function()
    for _, x in ipairs({ 10, 25, 39 }) do
      for _, y in ipairs({ 5, 20, 34 }) do
        seen = { finished = 0 }
        mouse.drag(X + x, Y + y, 900, 500, grab.follow)
        assert.are.same({ moved = { "first", 700, 400 }, dropped = "first", finished = 1 }, seen)
      end
    end
  end)

  it("drops where the cursor is as the button goes up, and reports a click when it has not moved", function()
    mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
    mouse.to(X + 75, Y + 25)
    mouse.up()
    assert.are.same({ { "first", 75, 25 }, "first" }, { seen.moved, seen.dropped })
    seen = { finished = 0 }
    mouse.drag(X + 20, Y + 20, X + 21, Y + 21, grab.follow)
    assert.are.same({ clicked = "first", on = "first", finished = 1 }, seen)
  end)

  it("holds a press made before the game says the mouse is there, as far as the layer goes", function()
    fake.global, fake.mouse.x, fake.mouse.y = true, X + 20, Y + 20
    mouse.down()
    mouse.to(X + 79, Y + 39)
    grab.follow()
    assert.are.same({ "first", 79, 39 }, seen.moved)
    mouse.to(X + 300, Y + 39)
    assert.are.equal("first", seen.dropped)
  end)

  it("tells which handle the mouse is on, and puts nothing over the game once it leaves them", function()
    local told = { seen.on or "none" }
    for _, x in ipairs({ 20, 50, 20, 75 }) do
      mouse.to(X + x, Y + 20)
      told[#told + 1] = seen.on or "none"
    end
    assert.are.same({ "none", "first", "second", "first", "none" }, told)
    assert.is_false(fake.shown(drag.area))
  end)

  it("cancels without dropping, and writes nothing while idle or held still", function()
    mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
    fake.writes = 0
    grab.follow()
    assert.are.equal(0, fake.writes)
    assert.is_true(drag.dragging())
    drag.cancel()
    assert.are.same({ false, false }, { drag.dragging(), fake.shown(drag.area) })
    mouse.up()
    assert.are.same({ nil, 1 }, { seen.dropped, seen.finished })
    fake.writes = 0
    grab.follow()
    assert.are.same({ 0, false }, { fake.writes, grab.cancel() })
  end)

  it(
    "puts back what is held, and starts nothing, as another mouse button is pressed or the game's menu opens",
    function()
      local function endsWith(act)
        seen = { finished = 0 }
        act()
        grab.follow()
        mouse.up()
        assert.are.same({ false, 1, nil, nil }, { drag.dragging(), seen.finished, seen.dropped, seen.clicked })
      end
      endsWith(function()
        mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
        mouse.down()
      end)
      endsWith(function()
        mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
        fake.mouse.menu = true
      end)
      fake.mouse.menu = nil
      -- Held by its own edge, with the other handle over that.
      endsWith(function()
        fake.mouse.over, fake.mouse.x, fake.mouse.y = {}, X + 20, Y + 20
        mouse.down()
        mouse.to(X + 60, Y + 20)
        grab.follow()
        mouse.down()
      end)
    end
  )

  it("puts back what is held as a button is pressed, which does nothing, or as the drags are destroyed", function()
    local clicks = 0
    local button = draw.hitArea(draw.rect(draw.screen(handles[1].edge), 0, 480, 280, 40, 40))
    draw.on(button, "ONCLICK", function()
      clicks = clicks + 1
    end)
    local function press()
      button:MoveToFront()
      mouse.down()
      mouse.up()
      return clicks
    end
    mouse.pull(X + 20, Y + 20, 500, 300, grab.follow)
    assert.are.same({ 0, false, 1, nil }, { press(), drag.dragging(), seen.finished, seen.dropped })
    assert.are.equal(1, press())
    mouse.up()
    mouse.pull(X + 20, Y + 20, 500, 300, grab.follow)
    drag.destroy()
    assert.are.same({ 2, false, 2, nil }, { press(), drag.dragging(), seen.finished, seen.dropped })
  end)

  it("shows a handle that is given its place back as its press ends", function()
    local box = handles[1].box
    function seen.back()
      handles[1].box = box
      drag.place(handles[1])
    end
    mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
    handles[1].box = nil
    drag.place(handles[1])
    assert.are.same({ 1, true }, { seen.finished, fake.shown(handles[1].edge) })
  end)

  it("ends the press of a handle that goes away, or whose release never came as another is pressed", function()
    mouse.pull(X + 20, Y + 20, X + 60, Y + 20, grab.follow)
    handles[1].box = nil
    drag.place(handles[1])
    assert.are.same({ false, 1, nil }, { drag.dragging(), seen.finished, seen.dropped })
    mouse.pull(X + 50, Y + 20, X + 60, Y + 20, grab.follow)
    -- As when the game hides all of it for a moment.
    fake.mouse.held = nil
    mouse.down()
    assert.are.same({ false, 2 }, { drag.dragging(), seen.finished })
  end)
end)
