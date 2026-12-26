-- Lets clicks through an action bar that never shows, to whatever is under it, and gives them back to the bar.
-- src/game/actionbars calls pass each server tick for such a bar, and restore once the bar can show again and on
-- shutdown. Only clickthrough changes: no part of the bar moves, changes size or is disabled, so each keeps its
-- keybind.
local interfaces = require("src/game/interfaces")

local barclicks = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component

-- The parts RuneUI turned clickthrough on for, by bar interface and then by key, as { interface, static, category,
-- dynamic }.
local passed = {}

-- Turns clickthrough on for a static and its dynamic children where the client has it off, and notes each in parts.
local function passStatic(parts, interfaceID, staticID)
  local function passPart(key, c, category, dynamic)
    if read(c, "clickthrough") == false then
      write(c, "clickthrough", true)
      parts[key] = { interfaceID, staticID, category, dynamic }
    end
  end
  local c, key = component(interfaceID, staticID), interfaceID .. ":" .. staticID
  if c ~= nil then
    passPart(key, c)
    interfaces.eachChild(c, key, passPart)
  end
end

-- Lets clicks through the bar at barID, whose highest static is last, and through its window. The window stops a click
-- anywhere inside it, and a few of the bar's buttons stop their own. window lists the window's statics, its background
-- first, or is nil when it could not be read. Reads every part the first time and again after the client rebuilt the
-- bar, and otherwise only those it changed.
function barclicks.pass(barID, last, window, again)
  local parts = passed[barID]
  if parts ~= nil and not again then
    for _, part in pairs(parts) do
      local c = component(part[1], part[2], part[3], part[4])
      if read(c, "clickthrough") == false then
        write(c, "clickthrough", true)
      end
    end
    return
  end
  parts = parts or {}
  passed[barID] = parts
  for staticID = 0, last do
    passStatic(parts, barID, staticID)
  end
  if window ~= nil then
    for staticID = window[1] - 1, window[#window] do
      passStatic(parts, interfaces.WINDOWS, staticID)
    end
  end
end

-- Has the bar at barID and its window take clicks again, as the client had them.
function barclicks.restore(barID)
  for _, part in pairs(passed[barID] or {}) do
    write(component(part[1], part[2], part[3], part[4]), "clickthrough", false)
  end
  passed[barID] = nil
end

return barclicks
