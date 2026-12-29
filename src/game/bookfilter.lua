-- Hides the spells, prayers and abilities the player filters out of the game's own books, in every window
-- src/data/abilitybooks lists. A hidden icon takes no clicks, and the rest stay where the game puts them.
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
local books = require("src/data/abilitybooks")
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local bookfilter = {}

local read = interfaces.read
local write = interfaces.write

-- What an icon's lock, for one the player has not unlocked, is numbered over the icon.
local LOCK = 1000
-- Frames after a key press or a click in which a book with nothing hidden yet is looked at too, as either can open one
-- or turn it to another tab.
local FRESH = 3

-- Each window with what RuneUI did to it: hidden, the numbers of the icons to hide as { [index] = true }, nil while it
-- is not filtered, alphas, what each hidden icon's overlays read before, by its number, locks, whose lock it hid, and
-- watched, the number of an icon RuneUI hides and the game would show, nil for none.
local held = {}
for i, window in ipairs(books.WINDOWS) do
  held[i] = { window = window, alphas = {}, locks = {} }
end
local fresh = 0
-- The src/settings/savedbooks list and the numbers it hides by the game's list they are in, false for none.
local hiddenAbilities, hiddenIn = nil, {}

local function child(layer, index)
  return interfaces.combined(layer, 0, index)
end

-- The numbers of the icons hidden in the list w shows now, or nil for none.
local function numbers(w)
  local window = w.window
  local enum = window.enums[window.mode and (adapter.playerVar(window.mode) or 0) + 1 or 1]
  local entries = hiddenIn[enum] == nil and adapter.bookEntries(enum)
  if entries then
    local found = {}
    for _, entry in ipairs(entries) do
      if hiddenAbilities[entry.struct] then
        found[entry.id] = true
      end
    end
    hiddenIn[enum] = next(found) ~= nil and found
  end
  return hiddenIn[enum] or nil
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
  w.watched = nil
  for index in pairs(w.alphas) do
    if w.hidden == nil or not w.hidden[index] then
      putBack(w, index)
    end
  end
  if w.hidden == nil or interfaces.combined(w.window.icons) == nil then
    return
  end
  for index in pairs(w.hidden) do
    hide(w, index)
    if w.watched == nil and holds(w, index) then
      w.watched = index
    end
  end
end

-- Runs each server tick with on, whether each book is filtered by its field, and hidden, the src/settings/savedbooks
-- list of what the player hides. Looks through only a window that changed or has nothing hidden in it.
function bookfilter.apply(on, hidden)
  if hidden ~= hiddenAbilities then
    hiddenAbilities, hiddenIn = hidden, {}
  end
  for _, w in ipairs(held) do
    local wanted = on[w.window.book.field] and numbers(w) or nil
    if wanted ~= w.hidden or wanted ~= nil and w.watched == nil then
      w.hidden = wanted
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
    if gone or fresh > 0 and w.watched == nil and w.hidden ~= nil then
      w.hidden = numbers(w)
      sweep(w)
    end
  end
  fresh = math.max(fresh - 1, 0)
end

-- Puts every book back as the game draws it.
function bookfilter.restore()
  for _, w in ipairs(held) do
    w.hidden = nil
    sweep(w)
  end
end

return bookfilter
