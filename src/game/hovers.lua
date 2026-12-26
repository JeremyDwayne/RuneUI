-- Follows the mouse over parts of the game's own interfaces, through hooks of RuneUI's own on each. A part at alpha 0
-- still takes the mouse.
local interfaces = require("src/game/interfaces")

local hovers = {}

-- The name RuneUI's hooks on game components go by.
local HOOK_NAME = "runeui"
-- Where the mouse was when hovers.track last found it on a part, and where it last rested on one, in the display's
-- pixels.
local seenX, seenY = nil, nil
local restX, restY = nil, nil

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

-- Notes where the mouse rests while it is on any of hovered, a set of statics of interfaceID, for hovers.resting. Runs
-- each rendered frame, and takes the same place on two of them as rest, as the mouse can be off a part a frame before
-- the client says so.
function hovers.track(interfaceID, hovered)
  for staticID in pairs(hovered) do
    if interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver") == true then
      local x, y = Mouse.GetX(), Mouse.GetY()
      if x == seenX and y == seenY then
        restX, restY = x, y
      end
      seenX, seenY = x, y
      return
    end
  end
end

-- Notes a press on a part, which the mouse is on for certain.
function hovers.pressed()
  restX, restY = Mouse.GetX(), Mouse.GetY()
end

-- Whether the mouse has not moved since it rested on a part. The client can say it left all the same, after a click or
-- with an ability queued, and says it is back once the mouse moves.
function hovers.resting()
  return restX ~= nil and Mouse.GetX() == restX and Mouse.GetY() == restY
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
