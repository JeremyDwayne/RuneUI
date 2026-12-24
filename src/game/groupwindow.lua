-- Holds the game's group window while the party grid and the sidebar stand in for it. The window stays open and
-- transparent, with its member rows and buttons where src/game/groupplaces puts them, and clicks anywhere else pass it
-- to the world. src/hud/grouphud calls hold every server tick, which writes only what is not as wanted, and puts back
-- what it changed once told to.
local groupplaces = require("src/game/groupplaces")
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local groupwindow = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
local opaque = transparency.opaque

-- The group window, held transparent while the party grid and the sidebar stand in for it, so its member rows keep
-- updating, which hidden would stop. The client sets a member's row opaque again as their lifepoints change, so the
-- watch is the window's base and each row's last label, which hold keeps in step with the group.
local groupWatched = { { interfaces.GROUP_BASE } }
local groupWindow = transparency.hold({
  id = interfaces.GROUP_WINDOW,
  last = interfaces.GROUP_LAST_STATIC,
  watched = groupWatched,
})
-- The window's icon strips, its other parts and its frame's that hold hid, as { [static] = true }.
local hidStrips, hidParts, hidChrome = {}, {}, {}

-- Hides statics of interfaceID while on, and shows those it hid once off. hid notes which.
local function hideStatics(interfaceID, statics, hid, on)
  for _, staticID in ipairs(statics) do
    if on then
      transparency.conceal(component(interfaceID, staticID), hid, staticID)
    elseif hid[staticID] then
      write(component(interfaceID, staticID), "hidden", false)
      hid[staticID] = nil
    end
  end
end

-- The window frame the group window sits in, whose background and border show a rebuild.
local GROUP_FRAME = interfaces.GROUP_FRAME
local groupFrame = transparency.hold({
  id = interfaces.WINDOWS,
  first = GROUP_FRAME.window,
  last = GROUP_FRAME.last,
  watched = { { GROUP_FRAME.background }, { GROUP_FRAME.border } },
})

-- The parts whose clickthrough the click pass wrote, as true by key: "frame", "icons" for the icon strip, or a member
-- row. nil while clicks do not pass the window. passedRows is the most rows it has covered.
local passed = nil
local passedRows = 0

-- Holds c's clickthrough at want while passing, and puts back the one it wrote once not.
local function passPart(pass, key, c, want)
  if c == nil then
    return
  end
  if pass then
    if read(c, "clickthrough") == not want then
      passed[key] = true
      write(c, "clickthrough", want)
    end
  elseif passed[key] then
    write(c, "clickthrough", not want)
  end
end

-- Lets clicks pass the transparent group window to the world. The window's frame is all that stops them, so it alone
-- turns clickthrough on. Each member row's click area and the strip around the buttons turns it off, so a click on a
-- party cell or a button stops there. Runs each server tick, as the client makes click areas as the group grows, and
-- writes only a part that is out of place. false puts every part back.
local function passGroupClicks(pass, rows)
  if not pass and passed == nil then
    return
  end
  passed = passed or {}
  if pass then
    passedRows = math.max(passedRows, rows)
  end
  passPart(pass, "frame", component(interfaces.WINDOWS, GROUP_FRAME.window), true)
  passPart(pass, "icons", component(interfaces.GROUP_WINDOW, interfaces.GROUP_ICON_STRIP.strip), false)
  for row = 1, passedRows do
    passPart(pass, row, component(interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA, 0, row - 1), false)
  end
  if not pass then
    passed, passedRows = nil, 0
  end
end

-- Fades child, a dynamic child of the group window's list, when it reads opaque.
local function fadeChild(_, child)
  if opaque(child) then
    write(child, "alpha", 0)
  end
end

-- Runs each server tick. held is whether the window and its frame are held transparent, with clicks passing the frame
-- to the world; false restores everything. rows lists its member rows, as src/game/adapter's groupReads does, or none
-- while they are not to be moved. open is whether it is open, and tiles whether the sidebar has tiles over its icon
-- buttons, whose strips are hidden while it has none. The frame's parts beside the content are held only while it is
-- open, as the client insets the content by those it shows on opening.
function groupwindow.hold(held, rows, open, tiles)
  if held then
    for i, row in ipairs(rows) do
      groupWatched[i + 1] = groupWatched[i + 1] or { interfaces.GROUP_LIST, 0 }
      groupWatched[i + 1][3] = row.last
    end
    for i = #groupWatched, #rows + 2, -1 do
      groupWatched[i] = nil
    end
  end
  groupWindow.hide(held)
  groupFrame.hide(held)
  -- With no member listed there is no row's label to watch, so what the client builds in the list, such as its
  -- text for a player in no group, is faded here.
  local list = held and open and #rows == 0 and component(interfaces.GROUP_WINDOW, interfaces.GROUP_LIST)
  if list then
    interfaces.eachChild(list, "", fadeChild)
  end
  -- A hidden strip takes no clicks, and alpha 0 does not hold on a button. The list tabs would sit over the
  -- icon buttons wherever strip 10 is put, and the scrollbar and the frame's border, close button and edit block
  -- over the edge of whatever the frame is sized round.
  local window = interfaces.GROUP_WINDOW
  hideStatics(window, interfaces.GROUP_ICON_STRIPS, hidStrips, held and not tiles)
  hideStatics(window, interfaces.GROUP_HIDDEN, hidParts, held)
  hideStatics(interfaces.WINDOWS, interfaces.GROUP_FRAME_CHROME, hidChrome, held and open == true)
  passGroupClicks(held, held and #rows or 0)
end

-- Whether the window is held transparent.
function groupwindow.isHeld()
  return groupWindow.isHeld()
end

-- Runs on every rendered frame, putting back whatever the client rebuilt.
function groupwindow.keep()
  groupWindow.keep()
  groupFrame.keep()
  if groupplaces.keep() and passed ~= nil then
    passGroupClicks(true, passedRows)
  end
end

-- Puts the whole window back as the client drew it.
function groupwindow.restore()
  groupwindow.hold(false)
  groupplaces.place(nil, 0)
end

return groupwindow
