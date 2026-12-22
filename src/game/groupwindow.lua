-- Holds the game's group window while the party grid and the sidebar stand in for it. The window stays open and
-- transparent, its buttons sit under the sidebar's tiles and its member rows under the party cells, so every click
-- there is the player's own on the game's own button or row. Clicks anywhere else pass it to the world.
-- src/hud/grouphud calls each function every server tick, and each writes only a part that is out of place and puts
-- back what it moved once told to.
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local groupwindow = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
local opaque = transparency.opaque

-- The group window, held transparent while the party grid and the sidebar stand in for it, so its member rows
-- keep updating, which hidden would stop. The client sets a member's row opaque again as their
-- lifepoints change, so the watch is the window's base and each row's lifepoints label, which hold
-- keeps in step with the group.
local groupWatched = { { interfaces.GROUP_BASE } }
local groupWindow = transparency.hold(interfaces.GROUP_WINDOW, interfaces.GROUP_LAST_STATIC, groupWatched)
-- Whether the window's Ready strip and its icon strips were hidden before hold hid them, and each of
-- its other parts and of its frame's, by static id. nil while they are as the client has them.
local readyStripWas = nil
local iconStripsWere = nil
local partsWere = nil
local chromeWere = nil

-- Hides statics of interfaceID while on, and puts each back as it was once off. were is what an earlier call
-- returned, nil for none. Returns each one's hidden before the first call, by static id, or nil once off.
local function hideStatics(interfaceID, statics, were, on)
  if on then
    were = were or {}
    for _, staticID in ipairs(statics) do
      local c = component(interfaceID, staticID)
      local hidden = c ~= nil and read(c, "hidden") == true
      if c ~= nil and were[staticID] == nil then
        were[staticID] = hidden
      end
      if c ~= nil and not hidden then
        write(c, "hidden", true)
      end
    end
    return were
  end
  for staticID, was in pairs(were or {}) do
    local c = component(interfaceID, staticID)
    if c ~= nil then
      write(c, "hidden", was)
    end
  end
  return nil
end
-- The window frame the group window sits in, whose background and border show a rebuild.
local GROUP_FRAME = interfaces.GROUP_FRAME
local groupFrame = transparency.hold(
  interfaces.WINDOWS,
  GROUP_FRAME.last,
  { { GROUP_FRAME.background }, { GROUP_FRAME.border } },
  nil,
  GROUP_FRAME.window
)

-- The parts whose clickthrough the click pass wrote, as true by key: "frame", a strip's static id, or minus a
-- member row. nil while clicks do not pass the window. passedRows is the most rows it has covered.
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

-- Lets clicks pass the transparent group window to the world. The window's frame is all that stops them, so it
-- alone turns clickthrough on. Each member row's click area and each strip around buttons turns it off, so a
-- click on a party cell or a button stops there. Runs each server tick, as the client makes click areas as the group
-- grows, and writes only a part that is out of place. false puts every part back.
local function passGroupClicks(pass, rows)
  if not pass and passed == nil then
    return
  end
  passed = passed or {}
  if pass then
    passedRows = math.max(passedRows, rows)
  end
  passPart(pass, "frame", component(interfaces.WINDOWS, GROUP_FRAME.window), true)
  for _, staticID in ipairs(interfaces.GROUP_CLICK_STRIPS) do
    passPart(pass, staticID, component(interfaces.GROUP_WINDOW, staticID), false)
  end
  for row = 1, passedRows do
    passPart(pass, -row, component(interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA, 0, row - 1), false)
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
-- to the world; false restores everything. rows is the member rows it lists, open whether it is open, and tiles which
-- of its buttons the sidebar has tiles over: "all", "leave" or nil. A strip with no tile over it is hidden. The
-- frame's parts beside the content are held only while it is open, as the client insets the content by those it shows
-- on opening.
function groupwindow.hold(held, rows, open, tiles)
  if held then
    for i = 1, rows do
      local dynamic = (i - 1) * interfaces.GROUP_ROW_STRIDE + interfaces.GROUP_ROW_LIFEPOINTS
      groupWatched[i + 1] = groupWatched[i + 1] or { interfaces.GROUP_LIST, 0, dynamic }
    end
    for i = #groupWatched, rows + 2, -1 do
      groupWatched[i] = nil
    end
  end
  groupWindow.hide(held)
  groupFrame.hide(held)
  -- With no member listed there is no row's label to watch, so what the client builds in the list, such as its
  -- text for a player in no group, is faded here.
  local list = held and open and rows == 0 and component(interfaces.GROUP_WINDOW, interfaces.GROUP_LIST)
  if list then
    interfaces.eachChild(list, "", fadeChild)
  end
  -- A hidden strip takes no clicks, and alpha 0 does not hold on a button. The list tabs would sit over the
  -- icon buttons wherever strip 10 is put, and the scrollbar and the frame's border, close button and edit block
  -- over the edge of whatever the frame is sized round.
  local window = interfaces.GROUP_WINDOW
  readyStripWas = hideStatics(window, interfaces.GROUP_READY_STRIP, readyStripWas, held and tiles ~= "all")
  iconStripsWere = hideStatics(window, interfaces.GROUP_ICON_STRIPS, iconStripsWere, held and tiles == nil)
  partsWere = hideStatics(window, interfaces.GROUP_HIDDEN, partsWere, held)
  chromeWere = hideStatics(interfaces.WINDOWS, interfaces.GROUP_FRAME_CHROME, chromeWere, held and open == true)
  passGroupClicks(held, rows)
end

-- Puts game component c at x, y in its parent, sized w by h, unless it is there already.
local function setBox(c, x, y, w, h)
  if read(c, "x") ~= x or read(c, "y") ~= y or read(c, "width") ~= w or read(c, "height") ~= h then
    c:SetPos(x, y)
    c:SetSize(w, h)
  end
end

-- Puts game component c at x, y on screen, sized w by h, unless it is there already. A component whose parent
-- moved this tick may land a tick late, as its screen place is read.
local function setScreenBox(c, x, y, w, h)
  local at = read(c, "xyGlobal")
  local gx, gy = at and read(at, "x"), at and read(at, "y")
  if gx ~= nil and gy ~= nil and (gx ~= x or gy ~= y or read(c, "width") ~= w or read(c, "height") ~= h) then
    c:SetPos(math.floor(read(c, "x") + x - gx + 0.5), math.floor(read(c, "y") + y - gy + 0.5))
    c:SetSize(w, h)
  end
end

-- The fields of a game component's position and size: offsets, and shares of its parent's size and of its own.
local LAYOUT_FIELDS = {
  position = { "x", "y", "xParentPc", "yParentPc", "xSelfPc", "ySelfPc" },
  size = { "width", "height", "widthParentPc", "heightParentPc" },
}

-- How the client lays c out, as its position's and size's fields by name, or nil when one does not read. A
-- part laid out by a share of its parent follows the parent, which the box it resolves to does not say.
local function layoutOf(c)
  local layout = {}
  for property, fields in pairs(LAYOUT_FIELDS) do
    local value = read(c, property)
    for _, field in ipairs(fields) do
      local n = value ~= nil and read(value, field)
      if type(n) ~= "number" then
        return nil
      end
      layout[field] = n
    end
  end
  return layout
end

-- Lays c out as layoutOf read it.
local function setLayout(c, layout)
  c:SetPos(layout.x, layout.y, layout.xParentPc, layout.yParentPc, layout.xSelfPc, layout.ySelfPc)
  c:SetSize(layout.width, layout.height, layout.widthParentPc, layout.heightParentPc)
end

-- How the client laid out each part before spread sized the first: layers holds each GROUP_SPREAD
-- layer's layoutOf by its place in that list, and buttons each strip's and button's by static id. nil while the
-- window is not spread.
local groupHomes = nil
-- The last spread and placeButtons calls' arguments, for keepPlaces and point to repeat.
local lastSpread = nil
local lastColumn = nil
-- A button placeButtons put on a tile and the x it was put at, which keepPlaces watches for the client's layout
-- putting it back. nil while the cursor is off the buttons, when none is wanted in place.
local watchedButton = nil
-- The static id of the button under the cursor, nil for none.
local pointed = nil
-- Where the client's own layout puts each icon button, by static id: { x, up }, its x in the icon strip and how far
-- its top is above the strip's bottom. Read each time that layout is found.
local rowPlaces = {}

-- The statics placeButtons has on a tile, each with the pass that last placed it, and that pass, which
-- flips each call so a static the column has dropped its tile for is told apart.
local tiled = {}
local placePass = false

-- Reads how the client lays out every loaded layer, strip and button, or nil when one does not read.
local function readGroupHomes()
  local homes = { layers = {}, buttons = {} }
  local function home(into, key, c)
    into[key] = c ~= nil and layoutOf(c)
    return c == nil or into[key] ~= nil
  end
  for i, ids in ipairs(interfaces.GROUP_SPREAD) do
    if not home(homes.layers, i, component(ids[1], ids[2])) then
      return nil
    end
  end
  local buttons = { interfaces.GROUP_READY.layer, interfaces.GROUP_ICON_STRIP.holder }
  for _, staticID in ipairs(interfaces.GROUP_CLICK_STRIPS) do
    buttons[#buttons + 1] = staticID
  end
  for _, ids in ipairs(interfaces.GROUP_ICON_BUTTONS) do
    buttons[#buttons + 1] = ids[1]
  end
  for _, staticID in ipairs(buttons) do
    if not home(homes.buttons, staticID, component(interfaces.GROUP_WINDOW, staticID)) then
      return nil
    end
  end
  return homes
end

-- The box round the first rows of boxes, each a { x, y, w, h } or false, as x, y, w, h. It takes column in
-- too when wide is true or there is no box. boxes and column may each be nil. nil when there is nothing to go
-- round.
local function around(boxes, rows, column, wide)
  local x1, y1, x2, y2
  for row = boxes and rows or 0, 0, -1 do
    local box = boxes and boxes[row]
    if row == 0 then
      box = (wide or x1 == nil) and column
    end
    if box then
      x1, y1 = math.min(x1 or box.x, box.x), math.min(y1 or box.y, box.y)
      x2, y2 = math.max(x2 or box.x, box.x + box.w), math.max(y2 or box.y, box.y + box.h)
    end
  end
  if x1 ~= nil then
    return x1, y1, x2 - x1, y2 - y1
  end
end

-- Sizes every layer above the group window's click areas and button strips round the party cells, so each row takes
-- clicks where it is put and the window covers no more of the screen than that. boxes is each member row's cell as a
-- { x, y, w, h } screen box or false, for the first rows rows. column is the sidebar's box, taken in only while
-- hovered or while there is no cell. With neither, every part goes back to the layout the client gave it, and nothing
-- is sized while a part's layout does not read, as it could not be put back. Runs each server tick and as the hover
-- changes.
function groupwindow.spread(boxes, rows, column, hovered)
  lastSpread = { boxes, rows, column, hovered }
  if column == nil then
    lastColumn = nil
  end
  if column == nil or not hovered then
    watchedButton, pointed = nil, nil
  end
  local x, y, width, height = around(boxes, rows, column, hovered)
  groupHomes = groupHomes or width ~= nil and readGroupHomes() or nil
  if groupHomes == nil then
    return
  end
  local margin = interfaces.GROUP_SPREAD_MARGIN
  for i, ids in ipairs(interfaces.GROUP_SPREAD) do
    local c = component(ids[1], ids[2])
    local home = groupHomes.layers[i]
    if c ~= nil and home and width ~= nil then
      local frame = i == 1
      pcall(setBox, c, frame and x - margin or 0, frame and y - margin or 0, width + 2 * margin, height + 2 * margin)
    elseif c ~= nil and home then
      pcall(setLayout, c, home)
    end
  end
  if width == nil then
    for staticID, home in pairs(groupHomes.buttons) do
      local c = component(interfaces.GROUP_WINDOW, staticID)
      if c ~= nil and home then
        pcall(setLayout, c, home)
      end
      tiled[staticID] = nil
    end
    groupHomes = nil
  end
end

-- The group window's static staticID, or nil when its layout was not read to put it back by, or the game is not
-- showing it, as its screen place then reads as it last was.
local function placeable(staticID)
  local c = component(interfaces.GROUP_WINDOW, staticID)
  return c ~= nil and groupHomes.buttons[staticID] and read(c, "visibleGlobal") ~= false and c or nil
end

-- Puts the group window's static staticID on the screen box at.
local function placeButton(staticID, at)
  local c = placeable(staticID)
  if c ~= nil then
    pcall(setScreenBox, c, at.x, at.y, at.w, at.h)
  end
end

-- The icon strip's x and height in its holder, which has the box band. The client puts every icon button back in a
-- row along the strip's bottom as it lays the window out, and shows its tooltip there for a frame. So the strip sits
-- where that row has the button under the cursor on its own tile, and the layout leaves it be. With no such button
-- the row lies outside the band.
local function iconStripBox(column, band)
  local row = pointed ~= nil and rowPlaces[pointed]
  if row then
    for _, tile in ipairs(column.tiles) do
      if tile.static == pointed then
        return tile.x - band.x - row.x, tile.y - band.y + row.up
      end
    end
  end
  return band.w - interfaces.GROUP_ICON_STRIP.width, band.h
end

-- Puts the icon strip in its holder, which has the box band, and each icon button on its tile.
local function placeIcons(column, band)
  local icons = interfaces.GROUP_ICON_STRIP
  placeButton(icons.holder, band)
  local strip = placeable(icons.strip)
  if strip == nil then
    return
  end
  local left, height = iconStripBox(column, band)
  pcall(setBox, strip, left, 0, icons.width, height)
  for _, tile in ipairs(column.tiles) do
    local c = tile.static ~= nil and tile.text == nil and placeable(tile.static)
    if c then
      local x = tile.x - band.x - left
      pcall(setBox, c, x, tile.y - band.y, tile.w, tile.h)
      -- The one under the cursor stays put through a layout, so another tells of it where there is one.
      if lastSpread[4] and (watchedButton == nil or watchedButton.static == pointed) then
        watchedButton = { static = tile.static, x = x }
      end
    end
  end
end

-- Moves the group window's button strips and buttons onto a src/elements/sidebar column while the window is spread,
-- so a click on a tile lands on the game's own button. A button whose tile has gone returns to the row the client puts
-- them in, as it would otherwise move with its strip under another button's tile. Runs each server tick and as the
-- cursor moves to another button. spread puts them back.
function groupwindow.placeButtons(column)
  lastColumn = column
  if groupHomes == nil then
    return
  end
  placePass = not placePass
  watchedButton = nil
  for _, band in ipairs(column.bands) do
    if band.strip == interfaces.GROUP_ICON_STRIP.strip then
      placeIcons(column, band)
    else
      placeButton(band.strip, band)
    end
  end
  for _, tile in ipairs(column.tiles) do
    if tile.static ~= nil then
      if tile.text ~= nil then
        placeButton(tile.static, tile)
      end
      tiled[tile.static] = placePass
    end
  end
  for staticID, pass in pairs(tiled) do
    if pass ~= placePass then
      local c = component(interfaces.GROUP_WINDOW, staticID)
      local home = groupHomes.buttons[staticID]
      if c ~= nil and home then
        pcall(setLayout, c, home)
      end
      tiled[staticID] = nil
    end
  end
end

-- Takes the static id of the button the cursor has come onto.
function groupwindow.point(static)
  if static ~= pointed then
    pointed = static
    if lastColumn ~= nil then
      groupwindow.placeButtons(lastColumn)
    end
  end
end

-- Notes where the client's layout has just put each icon button of column.
local function readRowPlaces(column)
  local strip = component(interfaces.GROUP_WINDOW, interfaces.GROUP_ICON_STRIP.strip)
  local height = strip and read(strip, "height")
  for _, tile in ipairs(column.tiles) do
    local c = tile.static ~= nil and tile.text == nil and component(interfaces.GROUP_WINDOW, tile.static)
    local x, y = c and read(c, "x"), c and read(c, "y")
    if height and x and y then
      rowPlaces[tile.static] = { x = x, up = height - y }
    end
  end
end

-- Where the client had each member row's click area that placeRows moved, as { x, y, w, h } by row, false
-- for a row left alone, and the highest row moved.
local rowHomes = {}
local rowsMoved = 0
-- The last placeRows call's arguments, and the first moved row with the x it was put at, which keepPlaces
-- watches for the client's layout putting it back.
local lastRows = nil
local watchedRow = nil

-- Moves the click area of each of the group window's first rows member rows onto boxes[row], a { x, y, w, h }
-- screen box, so a click, right click or hover there lands on the game's own row. A row with no box, and every
-- row when boxes is nil, goes back where the client had it. Runs each server tick: it reads nothing while no
-- row is moved or wanted, and writes only a click area that is out of place.
function groupwindow.placeRows(boxes, rows)
  lastRows = boxes and { boxes, rows } or nil
  watchedRow = nil
  if boxes == nil and rowsMoved == 0 then
    return
  end
  local area = component(interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA)
  local at = area and read(area, "xyGlobal")
  local left, top = at and read(at, "x"), at and read(at, "y")
  local last = math.max(boxes and rows or 0, rowsMoved)
  rowsMoved = 0
  for row = 1, last do
    local c = component(interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA, 0, row - 1)
    local box = left ~= nil and top ~= nil and boxes and boxes[row] or nil
    local home = rowHomes[row]
    if c ~= nil and box then
      rowHomes[row] = home or { x = read(c, "x"), y = read(c, "y"), w = read(c, "width"), h = read(c, "height") }
      rowsMoved = row
      local x = math.floor(box.x - left + 0.5)
      watchedRow = watchedRow or { dynamic = row - 1, x = x }
      pcall(setBox, c, x, math.floor(box.y - top + 0.5), box.w, box.h)
    elseif c ~= nil and home then
      rowHomes[row] = false
      pcall(setBox, c, home.x, home.y, home.w, home.h)
    elseif home then
      -- The row is unloaded: keep its home for a later tick.
      rowsMoved = row
    end
  end
end

-- Whether c, a game component RuneUI put at x in its parent, is somewhere else.
local function strayed(c, x)
  return c ~= nil and read(c, "x") ~= x
end

-- Whether the client has put the watched row or button back in its own layout. Reads each once.
local function laidOutAgain()
  local window = interfaces.GROUP_WINDOW
  local row, button = watchedRow, watchedButton
  return row ~= nil and strayed(component(window, interfaces.GROUP_CLICK_AREA, 0, row.dynamic), row.x)
    or button ~= nil and strayed(component(window, button.static), button.x)
end

-- Runs on every rendered frame while member rows are moved or the cursor is on the buttons. The client lays the group
-- window out again between server ticks, putting each row's click area back in the window, where a right click on a
-- party cell would reach another member, and each button back in its own row. The window is then spread, and its rows
-- and buttons moved, again at once.
local function keepPlaces()
  if not laidOutAgain() then
    return
  end
  if lastSpread ~= nil then
    groupwindow.spread(table.unpack(lastSpread, 1, 4))
  end
  if lastColumn ~= nil then
    readRowPlaces(lastColumn)
    groupwindow.placeButtons(lastColumn)
  end
  if passed ~= nil then
    passGroupClicks(true, passedRows)
  end
  if lastRows ~= nil then
    groupwindow.placeRows(lastRows[1], lastRows[2])
  end
end

-- Runs on every rendered frame, putting back whatever the client rebuilt.
function groupwindow.keep()
  groupWindow.keep()
  groupFrame.keep()
  keepPlaces()
end

-- Puts the whole window back as the client drew it.
function groupwindow.restore()
  groupwindow.hold(false)
  groupwindow.spread(nil)
  groupwindow.placeRows(nil)
end

return groupwindow
