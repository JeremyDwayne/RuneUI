-- Room at the foot of the game's drop-down menu for rows of RuneUI's own. Every window's buttons share that one menu,
-- and adapter.openMenu tells which opened it.
--
-- The menu's background, border and rows all follow its size. The game sets that size and the menu's place again 50
-- times a second while it is open, and closes it once the mouse has been outside its box for a second in all. So hold
-- makes the menu taller again on each logic tick and each drawn frame, and the mouse on RuneUI's rows is then on the
-- menu. It writes nothing while no menu has RuneUI's rows.
local adapter = require("src/game/adapter")
local interfaces = require("src/game/interfaces")

local dropdown = {}

local read = interfaces.read

-- What the game leaves under the last row of a menu.
local FOOT = 4

-- The menu while it has room for RuneUI's rows: { h = its height with them, more = how much of that they take, up =
-- whether it opened over its button, lowest = the furthest down the screen it can start }.
local grown = nil

local function menu()
  return interfaces.combined(interfaces.DROPDOWN)
end

-- Whether the open menu is over the button that opened it, as the game puts one with no room under it.
local function opensUp(top)
  local interfaceID, staticID = adapter.openMenu()
  local at = staticID and read(interfaces.component(interfaceID, staticID), "xyGlobal")
  return at ~= nil and top < at.y
end

-- Makes the open menu count rows taller. Returns where they go: { parent = the game's component to build them on, y =
-- the top of the first, w = how wide each is, h = how tall, x = where the text of each starts, font and rgb = those of
-- the game's own rows, nil for one that does not read }. Returns nil when the game's first row does not read.
function dropdown.grow(count)
  local row = interfaces.DROPDOWN_ROWS and interfaces.combined(interfaces.DROPDOWN_ROWS, 0, 0)
  local x, textW, rowH = read(row, "x"), read(row, "width"), read(row, "height")
  local _, top, _, h = adapter.box(menu())
  if h == nil or x == nil or textW == nil or rowH == nil then
    return nil
  end
  local more = count * rowH
  local screenH = read(interfaces.component(interfaces.PLUGIN_LAYER), "height") or math.huge
  grown = { h = h + more, more = more, up = opensUp(top), lowest = math.max(0, screenH - h - more) }
  dropdown.hold()
  return {
    parent = menu(),
    y = h - FOOT,
    w = x + textW,
    h = rowH,
    x = x,
    font = read(row, "font"),
    rgb = read(row, "rgb"),
  }
end

-- Makes the menu taller again where the game has set its own size back.
function dropdown.hold()
  if grown == nil then
    return
  end
  local c = menu()
  local x, y, w, h = adapter.box(c)
  if h ~= nil and h ~= grown.h then
    c:SetSize(w, grown.h)
    c:SetPos(x, math.floor(clamp(grown.up and y - grown.more or y, 0, grown.lowest)))
  end
end

-- Hides the light the game keeps behind the last of its own rows the mouse was on, or shows it again. Returns its
-- colour, or nil when there is none.
function dropdown.light(shown)
  local light = interfaces.DROPDOWN_LIGHT and interfaces.combined(interfaces.DROPDOWN_LIGHT, 0, 0)
  if light ~= nil and read(light, "hidden") ~= not shown then
    interfaces.write(light, "hidden", not shown)
  end
  return read(light, "rgb")
end

-- Gives the menu back its own height and light. The game puts it back in its own place itself.
function dropdown.shrink()
  if grown == nil then
    return
  end
  dropdown.light(true)
  local c = menu()
  local _, _, w, h = adapter.box(c)
  if h == grown.h then
    c:SetSize(w, h - grown.more)
  end
  grown = nil
end

return dropdown
