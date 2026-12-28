-- The skin RuneUI's own windows wear, which follows the one the player gives the game's windows. A window and all on it
-- read draw.WINDOW as they are built, so new colours go in there only as every open window can be built again in them.
-- That waits while the mouse holds something, a popup or a dialog is open or a text field is being typed in, as
-- building the windows again would take those away.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local popup = require("src/ui/popup")

local ownskin = {}

-- The open src/ui/popupwindow windows, from the back to the front.
local windows = {}
-- The colours they have yet to take, or nil.
local wanted = nil

-- Has every window take colours, a src/settings/windowpalette one.
function ownskin.wear(colours)
  wanted = nil
  for name, value in pairs(colours) do
    if draw.WINDOW[name] ~= value then
      wanted = colours
    end
  end
end

local function waits()
  if draw.held ~= nil or popup.anyOpen() or controls.typing() then
    return true
  end
  for _, window in ipairs(windows) do
    if window.again == nil then
      return true
    end
  end
  return false
end

-- Runs every frame, and returns at once while the windows wear what they should.
function ownskin.frame()
  if wanted == nil or waits() then
    return
  end
  for name, value in pairs(wanted) do
    draw.WINDOW[name] = value
  end
  wanted = nil
  for _, window in ipairs({ table.unpack(windows) }) do
    window.again()
  end
end

-- Takes window off the ones open.
function ownskin.remove(window)
  for i, other in ipairs(windows) do
    if other == window then
      table.remove(windows, i)
      return
    end
  end
end

-- Has window, just opened or raised, be the one in front. window.again() builds it again as it is, where it is, and a
-- window without one is waited for.
function ownskin.front(window)
  ownskin.remove(window)
  windows[#windows + 1] = window
end

return ownskin
