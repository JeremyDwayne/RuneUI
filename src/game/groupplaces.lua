-- Moves the parts of the game's group window that take clicks under what RuneUI draws in their place, while
-- src/game/groupwindow holds the window transparent: each member row's click area under that member's party cell, and
-- each icon button under its tile on the sidebar. So a click there is the player's own, on the game's own row or
-- button. Every part goes back to the layout the client gave it once it is wanted nowhere.
local interfaces = require("src/game/interfaces")

local groupplaces = {}

local read = interfaces.read
local component = interfaces.component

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

-- How the client laid out each part before spread sized the first, as interfaces.layoutOf reads it: layers holds each
-- GROUP_SPREAD layer's by its place in that list, and buttons each strip's and button's by static id. nil while the
-- window is not spread.
local homes = nil
-- Where the parts are wanted, as groupplaces.place was last told: boxes, rows, column and hovered.
local wanted = {}
-- A button placeButtons put on a tile and the x it was put at, which keep watches for the client's layout
-- putting it back. nil while the cursor is off the buttons, when none is wanted in place.
local watchedButton = nil
-- The static id of the button under the cursor, nil for none.
local pointed = nil
-- Where the client's own layout puts each icon button, by static id: { x, up }, its x in the icon strip and how far
-- its top is above the strip's bottom. Read each time that layout is found.
local rowPlaces = {}

-- The statics placeButtons has on a tile, as { [static] = true }.
local tiled = {}

-- Reads how the client lays out every loaded layer, strip and button, or nil when one does not read.
local function readHomes()
  local found = { layers = {}, buttons = {} }
  local function home(into, key, c)
    into[key] = c ~= nil and interfaces.layoutOf(c)
    return c == nil or into[key] ~= nil
  end
  for i, ids in ipairs(interfaces.GROUP_SPREAD) do
    if not home(found.layers, i, component(ids[1], ids[2])) then
      return nil
    end
  end
  local buttons = { table.unpack(interfaces.GROUP_ICON_STRIPS) }
  for _, ids in ipairs(interfaces.GROUP_ICON_BUTTONS) do
    buttons[#buttons + 1] = ids[1]
  end
  for _, staticID in ipairs(buttons) do
    if not home(found.buttons, staticID, component(interfaces.GROUP_WINDOW, staticID)) then
      return nil
    end
  end
  return found
end

-- Puts a button or strip back in the client's own layout.
local function sendHome(staticID)
  local c, home = component(interfaces.GROUP_WINDOW, staticID), homes.buttons[staticID]
  if c ~= nil and home then
    pcall(interfaces.setLayout, c, home)
  end
  tiled[staticID] = nil
end

-- The left, top, right and bottom sides given, nil for none yet, moved out to take in box, a { x, y, w, h } or false.
local function takeIn(box, x1, y1, x2, y2)
  if not box then
    return x1, y1, x2, y2
  end
  local right, bottom = box.x + box.w, box.y + box.h
  return math.min(x1 or box.x, box.x),
    math.min(y1 or box.y, box.y),
    math.max(x2 or right, right),
    math.max(y2 or bottom, bottom)
end

-- The box round the first rows of boxes, each one or false, as x, y, w, h. It takes column in too when wide is true
-- or there is no box. boxes and column may each be nil. nil when there is nothing to go round.
local function around(boxes, rows, column, wide)
  local x1, y1, x2, y2
  for row = 1, boxes and rows or 0 do
    x1, y1, x2, y2 = takeIn(boxes[row], x1, y1, x2, y2)
  end
  if wide or x1 == nil then
    x1, y1, x2, y2 = takeIn(column, x1, y1, x2, y2)
  end
  if x1 ~= nil then
    return x1, y1, x2 - x1, y2 - y1
  end
end

-- Sizes every layer above the group window's click areas and button strips round the party cells, so each row takes
-- clicks where it is put and the window covers no more of the screen than that. The sidebar's column is taken in only
-- while hovered or while there is no cell. With neither, every part goes back to the layout the client gave it, and
-- nothing is sized while a part's layout does not read, as it could not be put back.
local function spread()
  local boxes, rows, column, hovered = wanted.boxes, wanted.rows, wanted.column, wanted.hovered
  if column == nil or not hovered then
    watchedButton, pointed = nil, nil
  end
  local x, y, width, height = around(boxes, rows, column, hovered)
  homes = homes or width ~= nil and readHomes() or nil
  if homes == nil then
    return
  end
  local margin = interfaces.GROUP_SPREAD_MARGIN
  for i, ids in ipairs(interfaces.GROUP_SPREAD) do
    local c = component(ids[1], ids[2])
    local home = homes.layers[i]
    if c ~= nil and home and width ~= nil then
      local frame = i == 1
      pcall(setBox, c, frame and x - margin or 0, frame and y - margin or 0, width + 2 * margin, height + 2 * margin)
    elseif c ~= nil and home then
      pcall(interfaces.setLayout, c, home)
    end
  end
  if width == nil then
    for staticID in pairs(homes.buttons) do
      sendHome(staticID)
    end
    homes = nil
  end
end

-- The group window's static staticID, or nil when its layout was not read to put it back by, or the game is not
-- showing it, as its screen place then reads as it last was.
local function placeable(staticID)
  local c = component(interfaces.GROUP_WINDOW, staticID)
  return c ~= nil and homes.buttons[staticID] and read(c, "visibleGlobal") ~= false and c or nil
end

-- The tile of column over the button with static, or nil.
local function tileOf(column, static)
  for _, tile in ipairs(column.tiles) do
    if tile.static == static then
      return tile
    end
  end
end

-- The icon strip's x and height in its holder, which has the box of column's band. The client puts every icon button
-- back in a row along the strip's bottom as it lays the window out, and shows its tooltip there for a frame. So the
-- strip sits where that row has the button under the cursor on its own tile, and the layout leaves it be. With no such
-- button the row lies outside the band.
local function iconStripBox(column)
  local band = column.band
  local row = pointed ~= nil and rowPlaces[pointed]
  local tile = row and tileOf(column, pointed)
  if tile then
    return tile.x - band.x - row.x, tile.y - band.y + row.up
  end
  return band.w - interfaces.GROUP_ICON_STRIP.width, band.h
end

-- Puts the icon strip's holder on column's band, the strip in it and each icon button on its tile.
local function placeIcons(column)
  local icons, band = interfaces.GROUP_ICON_STRIP, column.band
  local holder, strip = placeable(icons.holder), placeable(icons.strip)
  if holder ~= nil then
    pcall(setScreenBox, holder, band.x, band.y, band.w, band.h)
  end
  if strip == nil then
    return
  end
  local left, height = iconStripBox(column)
  pcall(setBox, strip, left, 0, icons.width, height)
  for _, tile in ipairs(column.tiles) do
    local c = tile.static ~= nil and placeable(tile.static)
    if c then
      local x = tile.x - band.x - left
      pcall(setBox, c, x, tile.y - band.y, tile.w, tile.h)
      -- The client's layout leaves the button under the cursor where it is, so another tells when that has run.
      if wanted.hovered and (watchedButton == nil or watchedButton.static == pointed) then
        watchedButton = { static = tile.static, x = x }
      end
    end
  end
end

-- Moves the group window's icon strip and buttons onto a src/elements/sidebar column while the window is spread,
-- so a click on a tile lands on the game's own button. A button whose tile has gone returns to the row the client puts
-- them in, as it would otherwise move with its strip under another button's tile. spread puts them back.
local function placeButtons(column)
  if homes == nil then
    return
  end
  watchedButton = nil
  if column.band ~= nil then
    placeIcons(column)
  end
  for staticID in pairs(tiled) do
    if tileOf(column, staticID) == nil then
      sendHome(staticID)
    end
  end
  for _, tile in ipairs(column.tiles) do
    if tile.static ~= nil then
      tiled[tile.static] = true
    end
  end
end

-- Takes the static id of the button the cursor has come onto.
function groupplaces.point(static)
  if static ~= pointed then
    pointed = static
    if wanted.column ~= nil then
      placeButtons(wanted.column)
    end
  end
end

-- Notes where the client's layout has just put each icon button of column.
local function readRowPlaces(column)
  local strip = component(interfaces.GROUP_WINDOW, interfaces.GROUP_ICON_STRIP.strip)
  local height = strip and read(strip, "height")
  for _, tile in ipairs(column.tiles) do
    local c = tile.static ~= nil and component(interfaces.GROUP_WINDOW, tile.static)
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
-- The first moved row with the x it was put at, which keep watches for the client's layout putting it back.
local watchedRow = nil

-- Moves the click area of each member row onto its box, so a click, right click or hover there lands on the game's own
-- row. A row with no box, and every row when there are no boxes, goes back where the client had it. Reads nothing while
-- no row is moved or wanted.
local function placeRows()
  local boxes, rows = wanted.boxes, wanted.rows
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

-- Puts every part where it is wanted. laidOut is whether the client has just laid the window out, which is when the
-- places it gives the buttons can be read.
local function placeAll(laidOut)
  spread()
  if wanted.column ~= nil then
    if laidOut then
      readRowPlaces(wanted.column)
    end
    placeButtons(wanted.column)
  end
  placeRows()
end

-- Runs each server tick. boxes is each member row's party cell as a { x, y, w, h } screen box or false, for the first
-- rows rows, column the sidebar's box with its tiles, as src/elements/sidebar gives it, and hovered whether the cursor
-- is on it. The window is sized round them, its rows' click areas go under the cells and its buttons under the tiles.
-- With no boxes and no column every part goes back where the client had it.
function groupplaces.place(boxes, rows, column, hovered)
  wanted.boxes, wanted.rows, wanted.column, wanted.hovered = boxes, rows, column, hovered
  placeAll(false)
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

-- Runs on every rendered frame, reading nothing unless member rows are moved or the cursor is on the buttons. The
-- client lays the group window out again between server ticks, putting each row's click area back in the window, where
-- a right click on a party cell would reach another member, and each button back in its own row. Every part is then put
-- back at once. Returns whether it was.
function groupplaces.keep()
  local again = laidOutAgain()
  if again then
    placeAll(true)
  end
  return again
end

return groupplaces
