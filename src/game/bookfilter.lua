-- Hides the spells, prayers and abilities the player filters out of the game's own books, page by page, in every window
-- src/data/abilitybooks lists. A hidden icon takes no clicks, and src/game/bookpack closes the gaps between the rest.
--
-- The game leaves icons out of a book too, by its own filters and for the other pages of the same window, and draws it
-- again whenever something about it changes. It hides an icon's border along with the icon, so for an icon RuneUI hides
-- the border tells whether the game still shows it. RuneUI turns that border transparent and never hides it. The
-- prayers have no border, and the glow behind each does the same work.
--
-- main.lua calls apply each server tick, and gameui the rest. The frames between read one hidden icon of each open
-- book, as a redraw changes that one too, and only whether it is open of one that is closed.
local adapter = require("src/game/adapter")
local bookpack = require("src/game/bookpack")
local books = require("src/data/abilitybooks")
local interfaces = require("src/game/interfaces")

local bookfilter = {}

local read = interfaces.read
local write = interfaces.write

-- Frames after a key press or a click in which a book with nothing hidden yet is looked at too, as either can open one
-- or turn it to another tab.
local FRESH = 3

-- Each window with what RuneUI did to it: list, the icons of what it shows as numbers gives them, nil while it is not
-- filtered, alphas, what the overlays of each icon it hid read before, by the icon's number, moves, what bookpack
-- changed, nil while the game shows nothing that is to be hidden, and again, whether the next server tick looks
-- through it once more, for an icon the client was still to show.
local held = {}
for i, window in ipairs(books.WINDOWS) do
  held[i] = { window = window, alphas = {}, again = false }
end
local fresh = 0
-- What apply was last told, and what numbers gives for each page by its field, false for nil.
local isOn, hiddenAbilities, listOn = {}, nil, {}

local function child(layer, index)
  return interfaces.combined(layer, 0, index)
end

-- The page window is turned to.
local function pageOf(window)
  if window.mode == nil then
    return window.pages[1]
  end
  local skipped = window.legacy and adapter.playerVar("TOPLEVEL_V2_LEGACY_COMBAT") == 1 and 1 or 0
  return window.pages[(adapter.playerVar(window.mode) or 0) + skipped + 1]
end

-- Whether the filter of any page of window is on.
local function anyOn(window)
  for _, page in ipairs(window.pages) do
    if isOn[page.field] then
      return true
    end
  end
  return false
end

-- The icons of the page w shows now, { all = the numbers of what it holds, hides = the set of those to hide }, or nil
-- when none is to be hidden.
local function numbers(w)
  -- Asked first, so a player with none on has nothing read each tick.
  local page = anyOn(w.window) and pageOf(w.window) or nil
  if page == nil or not isOn[page.field] then
    return nil
  end
  local entries = listOn[page.field] == nil and adapter.bookEntries(page.enum)
  if entries then
    local all, hides = {}, {}
    for _, entry in ipairs(entries) do
      if page.holds == nil or page.holds(entry) then
        all[#all + 1] = entry.id
        hides[entry.id] = hiddenAbilities[entry.hash]
      end
    end
    listOn[page.field] = next(hides) ~= nil and { all = all, hides = hides }
  end
  return listOn[page.field] or nil
end

-- Whether the window of w reads as in sight, which one the game has closed can too.
local function inSight(w)
  return bookpack.inSight(interfaces.combined(w.window.icons))
end

-- Whether the game shows the icon at index, also while RuneUI hides it.
local function gameShows(w, index)
  local icon = child(w.window.icons, index)
  if icon ~= nil and read(icon, "hidden") == true then
    return bookpack.inSight(child(w.window.overlays[1], index))
  end
  return bookpack.inSight(icon)
end

local function setHidden(c, hidden)
  if c ~= nil and read(c, "hidden") ~= hidden then
    write(c, "hidden", hidden)
  end
end

-- Hides the icon at index with its lock and its overlays.
local function hide(w, index)
  setHidden(child(w.window.icons, index), true)
  setHidden(child(w.window.icons, index + bookpack.LOCK), true)
  local alphas = w.alphas[index] or {}
  w.alphas[index] = alphas
  for i, layer in ipairs(w.window.overlays) do
    local overlay = child(layer, index)
    local alpha = overlay and read(overlay, "alpha")
    if alpha ~= nil and alpha ~= 0 then
      alphas[i] = alpha
      write(overlay, "alpha", 0)
    end
  end
end

-- Takes back what hide did to the icon at index, which leaves one the game does not show out of sight.
local function putBack(w, index)
  setHidden(child(w.window.icons, index), false)
  setHidden(child(w.window.icons, index + bookpack.LOCK), false)
  for i, alpha in pairs(w.alphas[index]) do
    local overlay = child(w.window.overlays[i], index)
    if overlay ~= nil and read(overlay, "alpha") == 0 then
      write(overlay, "alpha", alpha)
    end
  end
  w.alphas[index] = nil
end

-- Brings a whole window in line with what is to be hidden.
local function sweep(w)
  if w.list == nil and w.moves == nil and next(w.alphas) == nil then
    return
  end
  if w.moves ~= nil then
    bookpack.undo(w.window, w.moves)
    w.moves = nil
  end
  local list, shown = w.list, {}
  if list ~= nil and inSight(w) and interfaces.isOpen(interfaces.combined(w.window.icons)) then
    for _, index in ipairs(list.all) do
      shown[index] = gameShows(w, index)
    end
  end
  for index in pairs(w.alphas) do
    if list == nil or not list.hides[index] then
      putBack(w, index)
    end
  end
  local hides = false
  for index in pairs(list and list.hides or {}) do
    if shown[index] then
      hide(w, index)
      hides = true
    end
  end
  w.moves = hides and bookpack.close(w.window, list.all, shown, list.hides) or nil
end

-- The src/data/abilitybooks page that the window with interface interfaceID is turned to, or nil for any other window.
function bookfilter.page(interfaceID)
  local window = books.BY_INTERFACE[interfaceID]
  return window and pageOf(window)
end

-- Runs each server tick with on, whether each page is filtered by its field, and hidden, the src/settings/savedbooks
-- list of what the player hides. Looks through only a window that changed or has nothing hidden in it.
function bookfilter.apply(on, hidden)
  isOn = on
  if hidden ~= hiddenAbilities then
    hiddenAbilities, listOn = hidden, {}
  end
  for _, w in ipairs(held) do
    local wanted = numbers(w)
    local changed = wanted ~= w.list
    if changed or w.again or wanted ~= nil and w.moves == nil then
      w.list, w.again = wanted, changed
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
    local drawn = w.moves ~= nil and inSight(w) and not bookpack.stands(w.window, w.moves)
    if drawn or fresh > 0 and w.moves == nil then
      w.list, w.again = numbers(w), drawn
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
