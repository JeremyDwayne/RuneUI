-- The player's mouse over the fake client, working hit areas as docs/client-notes.md says the game does. The top hit
-- area under the cursor takes a press, and is let go with the button, or with it still down once the cursor leaves what
-- shows of it. One that hides under a press hears nothing. A component hears the mouse reach it and leave it unless a
-- hit area is over it.
local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")

local mouse = {}

-- Whether x, y is on what shows of c, which each layer it is in cuts to its own box.
local function on(c, x, y)
  if not fake.shown(c) then
    return false
  end
  local part = c
  while part ~= nil do
    local at = samples.place(part)
    local w, h = part.width or 0, part.height or 0
    local inside = x >= at.x and x < at.x + w and y >= at.y and y < at.y + h
    -- A layer it is in with no size of its own spans the one that is on.
    if not inside and (part == c or w > 0 or h > 0) then
      return false
    end
    part = fake.parentOf(part)
  end
  return true
end

-- The top hit area at x, y, or nil.
local function top(x, y)
  local found = nil
  for _, c in ipairs(fake.created) do
    if c.clickthrough == false and on(c, x, y) and (found == nil or fake.above(c, found)) then
      found = c
    end
  end
  return found
end

local function hear(c, hook)
  if fake.hasHook(c, hook) and fake.shown(c) then
    fake.hook(c, hook)
  end
end

-- Tells what the cursor left and reached since the last time, until what they do about it puts nothing else under it.
local function hover()
  local x, y, changed = fake.mouse.x, fake.mouse.y, true
  while changed do
    changed = false
    local over, before, above = {}, fake.mouse.over or {}, top(x, y)
    for _, c in ipairs(fake.created) do
      if fake.hasHook(c, "ONMOUSEOVER") or fake.hasHook(c, "ONMOUSELEAVE") then
        over[c] = on(c, x, y) and (above == nil or c == above or fake.above(c, above)) or nil
      end
    end
    fake.mouse.over = over
    for c in pairs(before) do
      if not over[c] then
        changed = true
        hear(c, "ONMOUSELEAVE")
      end
    end
    for c in pairs(over) do
      if not before[c] then
        changed = true
        hear(c, "ONMOUSEOVER")
      end
    end
  end
end

-- Lets go of the button.
function mouse.up()
  local held = fake.mouse.held
  fake.mouse.held = nil
  if held ~= nil then
    hear(held, "ONRELEASE")
  end
  hover()
end

-- Moves the cursor to x, y at once, as between two frames.
function mouse.to(x, y)
  -- The client gives each component's place on the screen.
  fake.global = true
  fake.mouse.x, fake.mouse.y = x, y
  if fake.mouse.held ~= nil and not on(fake.mouse.held, x, y) then
    mouse.up()
  end
  hover()
end

-- Presses the button where the cursor is.
function mouse.down()
  local x, y = fake.mouse.x, fake.mouse.y
  local c = top(x, y)
  fake.mouse.held = c
  if c ~= nil and fake.hasHook(c, "ONCLICK") then
    local at = samples.place(c)
    fake.hook(c, "ONCLICK", x - at.x, y - at.y)
  end
end

-- Turns the wheel by delta where the cursor is.
function mouse.wheel(delta)
  local c = top(fake.mouse.x, fake.mouse.y)
  if c ~= nil and fake.hasHook(c, "ONSCROLLWHEEL") then
    fake.hook(c, "ONSCROLLWHEEL", delta)
  end
end

-- Presses at x, y and moves the cursor to toX, toY, as far as step pixels between two frames, or at once for nil.
-- frame() draws one.
function mouse.pull(x, y, toX, toY, frame, step)
  mouse.to(x, y)
  frame()
  mouse.down()
  frame()
  local far = math.max(math.abs(toX - x), math.abs(toY - y))
  local steps = step and math.max(1, math.ceil(far / step)) or 1
  for i = 1, steps do
    mouse.to(x + (toX - x) * i / steps, y + (toY - y) * i / steps)
    frame()
  end
end

-- The same, and lets go there.
function mouse.drag(x, y, toX, toY, frame, step)
  mouse.pull(x, y, toX, toY, frame, step)
  mouse.up()
  frame()
end

return mouse
