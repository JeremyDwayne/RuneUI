-- Closes the gaps src/game/bookfilter leaves in the game's ability books: moves each icon still in sight, with its lock
-- and what the game draws over it, to the first free place of its part of the book, as the game's own filters leave
-- them. A part is what one of the game's category titles heads, or the whole book while those are off. One with no
-- icon left loses its title too, the parts under it move up, and the book scrolls no further than its last icon.
--
-- The icons keep to the game's columns, so the game still decides how many fit across the window. It gives each its own
-- place again as it draws the book, after which the filter closes the gaps again.
local interfaces = require("src/game/interfaces")

local bookpack = {}

local read = interfaces.read
local write = interfaces.write

-- What an icon's lock, for one the player has not unlocked, and the title over it, for the first icon of a category,
-- are numbered over the icon.
bookpack.LOCK = 1000
local TITLE = 1500

-- The fields of a place, as interfaces.placeOf gives it.
local PLACE = { "x", "y", "xParentPc", "yParentPc", "xSelfPc", "ySelfPc" }

local function child(layer, index)
  return interfaces.combined(layer, 0, index)
end

-- Reading order: down the book, then across, by the share of its width that the ability books place an icon at or the
-- distance that the prayers do.
local function before(a, b)
  a, b = a.place, b.place
  if a.y ~= b.y then
    return a.y < b.y
  elseif a.xParentPc ~= b.xParentPc then
    return a.xParentPc < b.xParentPc
  end
  return a.x < b.x
end

-- The titles and icons of layer in sight or hidden by RuneUI, in reading order, each { index, place, isTitle }, or nil
-- when a place does not read. shows(index) says whether the game shows the icon numbered index of all.
local function partsOf(layer, all, shows)
  local parts = {}
  local function add(index, isTitle)
    local place = interfaces.placeOf(child(layer, index))
    parts[#parts + 1] = place and { index = index, place = place, isTitle = isTitle }
    return place ~= nil
  end
  for _, index in ipairs(all) do
    local title = child(layer, index + TITLE)
    if title ~= nil and read(title, "hidden") ~= true and not add(index + TITLE, true) then
      return nil
    end
    if shows(index) and not add(index, false) then
      return nil
    end
  end
  table.sort(parts, before)
  return parts
end

-- Moves the component numbered index on layer as far as from is to to, then up by up, noting in moves where it was.
local function move(moves, layer, index, from, to, up)
  local c = child(layer, index)
  local home = c and interfaces.placeOf(c)
  if home == nil then
    return
  end
  local place = {}
  for _, field in ipairs(PLACE) do
    place[field] = home[field] + to[field] - from[field]
  end
  place.y = place.y - up
  moves[#moves + 1] = { layer = layer, index = index, home = home }
  pcall(interfaces.setPlace, c, place)
end

local function setScroll(c, width, height)
  c:SetScrollSize(width, height)
end
local function scrollTo(c, x, y)
  c:SetScrollPos(x, y)
end

-- Moves an icon of window, one of partsOf's, with its lock and overlays to the place to, then up by up.
local function moveIcon(moves, window, icon, to, up)
  move(moves, window.icons, icon.index, icon.place, to, up)
  move(moves, window.icons, icon.index + bookpack.LOCK, icon.place, to, up)
  for _, layer in ipairs(window.overlays) do
    move(moves, layer, icon.index, icon.place, to, up)
  end
end

-- Has the book scroll less far by freed, but over no less than the window shows of it.
local function shorten(moves, window, freed)
  local c = interfaces.combined(window.scroller)
  local width, height, shown = read(c, "scrollWidth"), read(c, "scrollHeight"), read(c, "height")
  if width == nil or height == nil or shown == nil then
    return
  end
  local left = math.max(height - freed, shown)
  if left < height then
    moves.scroll = { width = width, height = height }
    pcall(setScroll, c, width, left)
    if (read(c, "scrollY") or 0) > left - shown then
      pcall(scrollTo, c, read(c, "scrollX") or 0, left - shown)
    end
  end
end

-- Closes the gaps in window, one of src/data/abilitybooks'. all lists the numbers of its icons, shows(index) says
-- whether the game shows one, and hides is the set of those the filter hides. Returns what bookpack.undo takes.
function bookpack.close(window, all, shows, hides)
  local moves = {}
  local parts = partsOf(window.icons, all, shows)
  if parts == nil or #parts == 0 then
    return moves
  end
  -- How far up the next part moves, and how far down the last icon left is.
  local up, lowest = 0, parts[1].place.y
  local at = 1
  while at <= #parts do
    local title = parts[at].isTitle and parts[at] or nil
    local free = title and at + 1 or at
    local first, i = free, free
    while parts[i] ~= nil and not parts[i].isTitle do
      if not hides[parts[i].index] then
        if i ~= free or up > 0 then
          moveIcon(moves, window, parts[i], parts[free].place, up)
        end
        lowest = parts[free].place.y - up
        free = free + 1
      end
      i = i + 1
    end
    if free == first and title ~= nil then
      moves[#moves + 1] = { layer = window.icons, index = title.index, isHidden = true }
      write(child(window.icons, title.index), "hidden", true)
      up = up + (parts[i] or title).place.y - title.place.y
    elseif free > first then
      if title ~= nil and up > 0 then
        move(moves, window.icons, title.index, title.place, title.place, up)
      end
      up = up + parts[i - 1].place.y - parts[free - 1].place.y
    end
    at = i
  end
  shorten(moves, window, parts[#parts].place.y - lowest)
  return moves
end

-- Puts back what bookpack.close moved in window, for one the game has not drawn again since.
function bookpack.undo(window, moves)
  for _, moved in ipairs(moves) do
    local c = child(moved.layer, moved.index)
    if moved.isHidden then
      write(c, "hidden", false)
    elseif c ~= nil then
      pcall(interfaces.setPlace, c, moved.home)
    end
  end
  if moves.scroll ~= nil then
    pcall(setScroll, interfaces.combined(window.scroller), moves.scroll.width, moves.scroll.height)
  end
end

return bookpack
