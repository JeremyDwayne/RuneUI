-- Hides the spells, prayers and abilities the player filters out of the game's own books, in every window
-- src/data/abilitybooks lists. A hidden icon takes no clicks, and src/game/bookpack closes the gaps between the rest.
--
-- The game draws a book again whenever something about it changes. It hides every icon and its border, then shows those
-- its own filters let through, so an icon RuneUI hides comes back with its border. That border tells the two apart: one
-- that is not hidden belongs to an icon the game wants in sight. RuneUI turns it transparent and never hides or shows
-- it, and puts an icon back only while the border reads both, so it shows none that the game has hidden itself. The
-- prayers have no border, and the glow behind each does the same work.
--
-- main.lua calls apply each server tick, and gameui the rest. The frames between read one hidden icon of each open
-- book, as a redraw changes that one too.
local adapter = require("src/game/adapter")
local bookpack = require("src/game/bookpack")
local books = require("src/data/abilitybooks")
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local bookfilter = {}

local read = interfaces.read
local write = interfaces.write

local LOCK = bookpack.LOCK
-- Frames after a key press or a click in which a book with nothing hidden yet is looked at too, as either can open one
-- or turn it to another tab.
local FRESH = 3

-- Each window with what RuneUI did to it: list, the icons of what it shows as numbers gives them, nil while it is not
-- filtered, alphas, what each hidden icon's overlays read before, by its number, locks, whose lock it hid, watched, the
-- number of an icon RuneUI hides and the game would show, nil for none, and moves, what bookpack moved, nil while
-- nothing is watched.
local held = {}
for i, window in ipairs(books.WINDOWS) do
  held[i] = { window = window, alphas = {}, locks = {} }
end
local fresh = 0
-- The src/settings/savedbooks list, and what numbers gives for each of the game's lists, false for nil.
local hiddenAbilities, listIn = nil, {}

local function child(layer, index)
  return interfaces.combined(layer, 0, index)
end

-- The icons of the list w shows now, { all = every number in it, hides = those to hide as { [index] = true } }, or nil
-- when none is to be hidden.
local function numbers(w)
  local window = w.window
  local enum = window.enums[window.mode and (adapter.playerVar(window.mode) or 0) + 1 or 1]
  local entries = listIn[enum] == nil and adapter.bookEntries(enum)
  if entries then
    local all, hides = {}, {}
    for i, entry in ipairs(entries) do
      all[i] = entry.id
      if hiddenAbilities[entry.struct] then
        hides[entry.id] = true
      end
    end
    listIn[enum] = next(hides) ~= nil and { all = all, hides = hides }
  end
  return listIn[enum] or nil
end

-- Whether the icon at index is one the game would show and RuneUI hides.
local function holds(w, index)
  local overlay = child(w.window.overlays[1], index)
  if overlay == nil or read(overlay, "hidden") == true or read(overlay, "alpha") ~= 0 then
    return false
  end
  return read(child(w.window.icons, index), "hidden") == true
end

-- Hides the icon at index with its lock and its overlays, unless it is out of sight already.
local function hide(w, index)
  local icon = child(w.window.icons, index)
  if icon == nil or read(icon, "hidden") == true then
    return
  end
  write(icon, "hidden", true)
  w.locks[index] = nil
  transparency.conceal(child(w.window.icons, index + LOCK), w.locks, index)
  local alphas = w.alphas[index] or {}
  w.alphas[index] = alphas
  for i, layer in ipairs(w.window.overlays) do
    local overlay = child(layer, index)
    local alpha = overlay and read(overlay, "alpha")
    alphas[i] = alphas[i] or alpha
    if alpha ~= nil and alpha ~= 0 then
      write(overlay, "alpha", 0)
    end
  end
end

-- Puts the icon at index back as the game has it.
local function putBack(w, index)
  if holds(w, index) then
    write(child(w.window.icons, index), "hidden", false)
    if w.locks[index] then
      write(child(w.window.icons, index + LOCK), "hidden", false)
    end
  end
  for i, layer in ipairs(w.window.overlays) do
    local overlay = child(layer, index)
    if overlay ~= nil and read(overlay, "alpha") == 0 then
      write(overlay, "alpha", w.alphas[index][i])
    end
  end
  w.alphas[index], w.locks[index] = nil, nil
end

-- Brings a whole window in line with what is to be hidden.
local function sweep(w)
  -- A game that has drawn the book again has put every icon back in its own place.
  if w.moves ~= nil and holds(w, w.watched) then
    bookpack.undo(w.window, w.moves)
  end
  w.watched, w.moves = nil, nil
  local list = w.list
  for index in pairs(w.alphas) do
    if list == nil or not list.hides[index] then
      putBack(w, index)
    end
  end
  if list == nil or interfaces.combined(w.window.icons) == nil then
    return
  end
  for index in pairs(list.hides) do
    hide(w, index)
    if w.watched == nil and holds(w, index) then
      w.watched = index
    end
  end
  if w.watched ~= nil then
    w.moves = bookpack.close(w.window, list.all, function(index)
      if list.hides[index] then
        return holds(w, index)
      end
      return read(child(w.window.icons, index), "hidden") == false
    end, list.hides)
  end
end

-- Runs each server tick with on, whether each book is filtered by its field, and hidden, the src/settings/savedbooks
-- list of what the player hides. Looks through only a window that changed or has nothing hidden in it.
function bookfilter.apply(on, hidden)
  if hidden ~= hiddenAbilities then
    hiddenAbilities, listIn = hidden, {}
  end
  for _, w in ipairs(held) do
    local wanted = on[w.window.book.field] and numbers(w) or nil
    if wanted ~= w.list or wanted ~= nil and w.watched == nil then
      w.list = wanted
      sweep(w)
    end
  end
end

-- Has the next frames look at the books with nothing hidden in them too. Runs on each key press and click.
function bookfilter.watch()
  fresh = FRESH
end

-- Runs on every rendered frame, hiding again what the game has shown since.
function bookfilter.keep()
  for _, w in ipairs(held) do
    local gone = w.watched ~= nil and not holds(w, w.watched)
    if gone or fresh > 0 and w.watched == nil and w.list ~= nil then
      w.list = numbers(w)
      sweep(w)
    end
  end
  fresh = math.max(fresh - 1, 0)
end

-- Puts every book back as the game draws it.
function bookfilter.restore()
  for _, w in ipairs(held) do
    w.list = nil
    sweep(w)
  end
end

return bookfilter
