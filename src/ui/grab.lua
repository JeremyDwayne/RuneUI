-- Drags that go on with the cursor anywhere in the game window. The client lets go of a press as the cursor leaves
-- the pressed component, or the layer it is in, so a hit area straight on a root layer covers that layer while it is
-- held. grab.hold makes a hit area do that, and grab.over does it for handles inside other layers. Esc, another mouse
-- button pressed meanwhile on anything of the plugin, or the game's right click menu opening puts back what is held.
local draw = require("src/ui/draw")

local grab = {}

local set = draw.set

-- Whether the game's right click menu is open.
local function menuOpen()
  local ok, open = pcall(MiniMenu.IsOpen)
  return ok and open == true
end

-- Puts back what is held, whatever holds it. Returns whether something was.
function grab.cancel()
  return draw.held ~= nil and draw.held.cancel()
end

-- A group for grab.holds beside each other, of which one is held at a time: held is that one, or nil, and follow and
-- cancel are its own.
function grab.group()
  local group = { held = nil }
  function group.follow()
    if group.held ~= nil then
      group.held.follow()
    end
  end
  function group.cancel()
    return group.held ~= nil and group.held.cancel()
  end
  return group
end

-- Makes area, a hit area, hold a press. handlers: press(x, y) as one begins there on area, returning false to refuse
-- it; move(dx, dy), how far the cursor is from where it began; release() as it ends; and cancel() as it is put back.
-- group is the grab.group it is in, optional for one by itself.
function grab.hold(area, handlers, group)
  group = group or grab.group()
  local hold = {}
  local at = {}
  -- The cursor as the press began, { x, y }, with where it was last seen.
  local press = nil

  local function place()
    draw.place(area, at.x, at.y, at.anchorX, at.anchorY)
    draw.size(area, at.w, at.h)
  end

  -- Puts area at x, y sized w by h, once a press under way ends.
  function hold.rest(x, y, w, h, anchorX, anchorY)
    at.x, at.y, at.w, at.h, at.anchorX, at.anchorY = x, y, w, h, anchorX or 0, anchorY or 0
    if press == nil then
      place()
    end
  end

  -- Moves a held press with the cursor. Run every frame, it returns before reading the mouse unless one is held.
  function hold.follow()
    if press == nil then
      return
    end
    -- The client sends no release for a press whose component hid, or for a right click that opened the menu.
    if area.hidden or menuOpen() then
      hold.cancel()
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == press.lastX and my == press.lastY) then
      return
    end
    press.lastX, press.lastY = mx, my
    handlers.move(mx - press.x, my - press.y)
  end

  -- Ends a press, returning whether one was held.
  function hold.cancel()
    if press == nil then
      return false
    end
    press, group.held, draw.held = nil, nil, nil
    place()
    handlers.cancel()
    return true
  end

  draw.on(area, "ONCLICK", function(_, x, y)
    draw.pressAt(area, x)
    local mx, my = draw.cursor()
    if mx == nil or handlers.press(x, y) == false then
      return
    end
    press, group.held, draw.held = { x = mx, y = my }, hold, hold
    local screen = draw.screen(area)
    draw.place(area, 0, 0, 0, 0)
    draw.size(area, tonumber(screen.width) or 0, tonumber(screen.height) or 0)
  end)
  -- The client also sends a release to an area under the pressed one as the cursor leaves it.
  draw.on(area, "ONRELEASE", function()
    -- The cursor can have gone on since the last frame.
    hold.follow()
    if press ~= nil then
      press, group.held, draw.held = nil, nil, nil
      place()
      handlers.release()
    end
  end)

  return hold
end

-- Holds a press on any of some handles on layer, itself inside another layer. Each handle is { edge, box }, a hit area
-- and where on layer it is, { x, y, w, h }, or nil while it is away. The area returned, straight on the screen layer,
-- is clear and goes over the handle the mouse reaches, to take the press in its place. A press that comes sooner is
-- held by the edge, as far as layer goes.
--
-- handlers are grab.hold's with three changes: it is press(handle, x, y), release and cancel are optional, and so is
-- hover(handle), run as the mouse reaches a handle, and with nil as it leaves. Returns { area, add(handle),
-- place(handle), follow(), cancel(), destroy() }.
function grab.over(layer, handlers)
  local over = { area = draw.hitArea(draw.rect(draw.screen(layer), 0, 0, 0, 0, 0)) }
  -- The hold of each handle's edge, that of area, and the group they are in.
  local near, far, group = {}, nil, grab.group()
  -- The handle area is over, or nil, and the one last pressed.
  local last, pressed = nil, nil

  -- Puts area over handle, or away for nil.
  local function cover(handle)
    local at = handle and layer.xyGlobal
    last = handle
    if at then
      far.rest(at.x + handle.box.x, at.y + handle.box.y, handle.box.w, handle.box.h)
    end
    set(over.area, "hidden", not at)
    if at then
      -- A window raised since area was built sits over it.
      over.area:MoveToFront()
    end
    if handlers.hover ~= nil then
      handlers.hover(handle)
    end
  end

  local function isUnderCursor(handle)
    local at, box, x, y = layer.xyGlobal, handle.box, draw.cursor()
    if at == nil or box == nil or x == nil then
      return false
    end
    x, y = x - at.x - box.x, y - at.y - box.y
    return x >= 0 and x < box.w and y >= 0 and y < box.h
  end

  -- What ends a press with handler. Area grew for the press, so it may no longer be over the handle the mouse is on.
  local function ending(handler)
    return function()
      if handler ~= nil then
        handler()
      end
      if last ~= nil then
        cover(isUnderCursor(last) and last or nil)
      end
    end
  end

  -- Has hitArea hold a press on what handle() returns.
  local function holdOf(hitArea, handle)
    return grab.hold(hitArea, {
      press = function(x, y)
        pressed = handle()
        if pressed == nil then
          return false
        end
        handlers.press(pressed, x, y)
      end,
      move = handlers.move,
      release = ending(handlers.release),
      cancel = ending(handlers.cancel),
    }, group)
  end

  -- Moves a held press with the cursor. Run every frame, it returns before reading the mouse unless one is held.
  over.follow = group.follow

  -- Ends a press and puts area away, as when the window of the handles closes. Returns whether one was held.
  function over.cancel()
    local was = group.cancel()
    if last ~= nil then
      cover(nil)
    end
    return was
  end

  -- Puts handle where its box now is, once a press on it ends. One without a box goes away, ending a press on it.
  function over.place(handle)
    if handle.box == nil and handle == pressed then
      group.cancel()
    end
    -- What a press runs as it ends can give the handle a box again.
    local box = handle.box
    set(handle.edge, "hidden", box == nil)
    if box ~= nil then
      near[handle].rest(box.x, box.y, box.w, box.h)
    end
    if handle == last and group.held == nil then
      cover(box and handle)
    end
  end

  -- Has presses on handle held too.
  function over.add(handle)
    near[handle] = holdOf(handle.edge, function()
      return handle
    end)
    over.place(handle)
    draw.on(handle.edge, "ONMOUSEOVER", function()
      -- A held edge has grown over the others, and meets the mouse again.
      if group.held == nil then
        cover(handle)
      else
        last = handle
      end
    end)
  end

  function over.destroy()
    group.cancel()
    over.area:Destroy()
  end

  set(over.area, "alpha", 0)
  set(over.area, "hidden", true)
  far = holdOf(over.area, function()
    return last
  end)
  draw.on(over.area, "ONMOUSELEAVE", function()
    -- It may have gone over the next handle already.
    if group.held == nil and last ~= nil and not isUnderCursor(last) then
      cover(nil)
    end
  end)
  return over
end

return grab
