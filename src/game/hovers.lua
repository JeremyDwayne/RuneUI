-- Follows the mouse over parts of the game's own interfaces, through hooks of RuneUI's own on each. A part at alpha 0
-- still takes the mouse.
local interfaces = require("src/game/interfaces")

local hovers = {}

-- The name RuneUI's hooks on game components go by.
local HOOK_NAME = "runeui"
-- Where the mouse was when hovers.track last found it on a part, and at the player's last click, in the display's
-- pixels.
local lastX, lastY = nil, nil
local clickX, clickY = nil, nil

-- Subscribes fn to hook on the game component c, or unsubscribes it when fn is nil or false. A component that cannot
-- be read is skipped.
function hovers.hook(c, hook, fn)
  pcall(function()
    if fn then
      c:Subscribe(ui.Hook[hook], HOOK_NAME, fn)
    else
      c:Unsubscribe(ui.Hook[hook], HOOK_NAME)
    end
  end)
end

-- Runs fn(true) as the mouse enters the game component c and fn(false) as it leaves, or stops for no fn. Returns true
-- when the mouse is on c already, which sends no ONMOUSEOVER, and otherwise nil.
function hovers.follow(c, fn)
  hovers.hook(c, "ONMOUSEOVER", fn and function()
    fn(true)
  end)
  hovers.hook(c, "ONMOUSELEAVE", fn and function()
    fn(false)
  end)
  return fn and interfaces.read(c, "isMouseOver") == true or nil
end

-- Notes where the mouse is while it is on any of hovered, a set of statics of interfaceID, for hovers.unmoved.
function hovers.track(interfaceID, hovered)
  for staticID in pairs(hovered) do
    if interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver") == true then
      lastX, lastY = Mouse.GetX(), Mouse.GetY()
      return
    end
  end
end

-- Whether the mouse is still where hovers.track last found it on a part, so a leave may be a click's.
function hovers.unmoved()
  return lastX ~= nil and Mouse.GetX() == lastX and Mouse.GetY() == lastY
end

-- Notes a click, for hovers.resting.
function hovers.clicked()
  clickX, clickY = Mouse.GetX(), Mouse.GetY()
end

-- Whether the mouse has not moved since it clicked the part hovers.track last found it on. The client counts it as off
-- that part until it does.
function hovers.resting()
  return clickX == lastX and clickY == lastY and hovers.unmoved()
end

-- Drops from hovered, a set of statics of interfaceID, each that the mouse left without an ONMOUSELEAVE, or that
-- closed. Reads only the statics in it.
function hovers.dropLeft(interfaceID, hovered)
  for staticID in pairs(hovered) do
    if interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver") ~= true then
      hovered[staticID] = nil
    end
  end
end

return hovers
