-- The Ability books page: a tab for each of the game's books in src/data/abilitybooks, which lists what the book holds
-- with a tick on what shows in the game while the book's filter is on.
local books = require("src/data/abilitybooks")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local labels = require("src/settings/labels")
local modules = require("src/data/modules")
local rowlist = require("src/ui/rowlist")
local search = require("src/options/search")

local bookspage = {}

local W = draw.WINDOW
local LEFT, CENTRE, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT
local H, CHECK, PAD = controls.H, controls.CHECK, controls.ROW_PAD
-- Where the line of words over the list and the list start, down the page.
local WORDS_Y = H + grid.GAP
local LIST_Y = WORDS_Y + controls.HEAD_H
local COLUMNS, ROW_H, ICON, LEVEL_W = 3, 36, 28, 68
local MOST_TYPED = 30
-- What the select list offers after the parts of a book.
local ALL = { id = "all", label = "All" }

-- What book holds, or the one of its lists whose id is listID, as src/options/search rows, each with its bookEntries
-- entry. Holds nothing while the game's lists do not read.
local function holds(book, listID, bookEntries)
  local rows, read = {}, {}
  for _, list in ipairs(book.lists) do
    -- The lists of one enum are parts of it, so for All it is read once.
    if listID == list.id or listID == ALL.id and not read[list.enum] then
      read[list.enum] = true
      for _, entry in ipairs(bookEntries(list.enum) or {}) do
        if listID == ALL.id or books.lists(list, entry) then
          -- No source, which a search would find each of them by.
          rows[#rows + 1] = { name = entry.name, source = "", key = entry.struct, cause = entry.tiers, entry = entry }
        end
      end
    end
  end
  return rows
end

-- Builds a place for one entry on layer from x, w wide. toggle(entry, ticked) runs as the player ticks it. Returns
-- { x, w, entry, show(entry, ticked) }: show draws entry there, or nothing for nil.
local function cell(layer, x, w, shade, toggle)
  local c = { x = x, w = w }
  local checkX, nameX = x + w - CHECK - PAD, x + PAD + ICON + grid.GAP
  local levelX = checkX - PAD - LEVEL_W
  local nameW = levelX - nameX
  local face = draw.rect(layer, shade, x, 0, w, ROW_H)
  local icon = draw.new(ui.Sprite, layer)
  draw.pos(icon, x + PAD, (ROW_H - ICON) // 2)
  draw.size(icon, ICON, ICON)
  local name = draw.windowText(layer, draw.FONTS.body, LEFT, nameX, 0, nameW, ROW_H)
  local tiers = draw.windowText(layer, draw.FONTS.small, LEFT, nameX, 19, nameW, 15)
  local level = draw.windowText(layer, draw.FONTS.body, RIGHT, levelX, 0, LEVEL_W, ROW_H)
  local check = controls.check(layer, checkX, (ROW_H - CHECK) // 2, function(ticked)
    toggle(c.entry, ticked)
  end)
  local parts = { face, icon, name, tiers, level, check.check }

  function c.show(entry, ticked)
    c.entry = entry
    draw.hideAll(parts, entry == nil)
    if entry == nil then
      return
    end
    draw.icon(icon, entry.icon)
    draw.set(name, "content", labels.windowCut(entry.name, nameW, draw.POINTS.body))
    -- One with no second line has its name down the middle.
    draw.pos(name, nameX, entry.tiers and 2 or 0)
    draw.size(name, nameW, entry.tiers and 18 or ROW_H)
    draw.set(tiers, "content", labels.windowCut(entry.tiers or "", nameW, draw.POINTS.small))
    draw.set(level, "content", "Level " .. (entry.level or 1))
    check.show(ticked)
  end

  return c
end

-- The src/ui/rowlist of a tab, on parent at area, whose items are lines of rows as inColumns gives. shows(entry) says
-- whether one is ticked, and toggle(entry, ticked) runs as the player clicks it.
local function lineList(parent, area, shows, toggle)
  return rowlist.create(parent, area, ROW_H, true, function(row, rowW, i)
    -- Under the cells, for a click or a turn of the wheel anywhere on them.
    row.bg = draw.hitArea(draw.rect(row.layer, W.row, 0, 0, rowW, ROW_H))
    draw.set(row.bg, "alpha", 0)
    row.cells = {}
    local w = (rowW - (COLUMNS - 1) * grid.GAP) // COLUMNS
    for n = 1, COLUMNS do
      row.cells[n] = cell(row.layer, (n - 1) * (w + grid.GAP), w, i % 2 == 1 and W.row or W.rowAlt, toggle)
    end
    draw.on(row.bg, "ONCLICK", function(_, x)
      for _, c in ipairs(row.cells) do
        if c.entry ~= nil and x >= c.x and x < c.x + c.w then
          toggle(c.entry, not shows(c.entry))
        end
      end
    end)
  end, function(row, line)
    for n, c in ipairs(row.cells) do
      local found = line[n]
      c.show(found and found.entry, found and shows(found.entry))
    end
  end)
end

-- rows as lines of one for each column, which they fill one after another.
local function inColumns(rows)
  local lines = {}
  local tall = math.ceil(#rows / COLUMNS)
  for i = 1, tall do
    lines[i] = { rows[i], rows[i + tall], rows[i + 2 * tall] }
  end
  return lines
end

-- Draws book's tab on parent, w by h, as the body of a src/options/pages part.
local function body(book, parent, w, h, ctx)
  local saved, setHidden = ctx.saved, ctx.saves("setAbilitiesHidden")
  -- The id of the part listed and what is typed, with what those leave.
  local listID, query, found = book.lists[1].id, "", {}

  local function shows(entry)
    return not saved.hiddenAbilities()[entry.struct]
  end

  local words = draw.windowText(parent, draw.FONTS.body, LEFT, PAD, WORDS_Y, w - PAD, H)
  draw.set(words, "rgb", W.accent)
  local count = draw.windowText(parent, draw.FONTS.body, RIGHT, w - grid.COLUMN_W, WORDS_Y, grid.COLUMN_W, H)
  local nothing = draw.windowText(parent, draw.FONTS.body, CENTRE, 0, LIST_Y, w, 4 * ROW_H)
  local area = { x = 0, y = LIST_Y, w = w, rows = (h - LIST_Y) // ROW_H }
  local list = lineList(parent, area, shows, function(entry, ticked)
    setHidden({ entry }, not ticked)
  end)

  local tick = controls.check(parent, PAD, (H - CHECK) // 2, function(on)
    modules.show(saved, book.field, on)
    ctx.changed()
  end)
  local filterX = PAD + CHECK + grid.GAP
  local filter = draw.windowText(parent, draw.FONTS.body, LEFT, filterX, 0, grid.STEP - filterX, H)
  draw.set(filter, "content", "Filter this book")

  local function show()
    local on, shown = modules.shows(saved, book.field), 0
    for _, row in ipairs(found) do
      shown = shown + (shows(row.entry) and 1 or 0)
    end
    tick.show(on)
    draw.set(
      words,
      "content",
      on and "Ticked " .. book.noun .. " show in the book" or "The filter is off, so all " .. book.noun .. " show"
    )
    draw.set(count, "content", ("%d shown, %d hidden"):format(shown, #found - shown))
    list.show(inColumns(found))
  end

  -- Lists what the part picked and what is typed leave, from the top.
  local function find()
    local held = holds(book, listID, ctx.bookEntries)
    found = query == "" and held or search.find(held, query)
    draw.set(
      nothing,
      "content",
      #held == 0 and "The game did not give its list of " .. book.noun or "Nothing by that name"
    )
    draw.set(nothing, "hidden", #found > 0)
    list.first = 0
    show()
  end

  local function each(hide)
    return function()
      local entries = {}
      for i, row in ipairs(found) do
        entries[i] = row.entry
      end
      setHidden(entries, hide)
    end
  end
  controls.buttonLine(parent, w, 0, {
    { label = "Show all", press = each(false) },
    { label = "Hide all", press = each(true) },
  })

  local parted = #book.lists > 1
  local field = controls.inputField(parent, (parted and 2 or 1) * grid.STEP, 0, grid.COLUMN_W, H, MOST_TYPED, true)
  draw.set(field, "emptyText", "Search " .. book.noun)
  controls.onEdit(field, function(_, reason, typed)
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      query = typed
      find()
    end
  end)
  -- Last, as its list opens over what is under it.
  if parted then
    local choices = table.move(book.lists, 1, #book.lists, 1, {})
    choices[#choices + 1] = ALL
    local part = controls.choices(parent, grid.STEP, 0, controls.W, H, choices, function(picked)
      listID = picked
      find()
    end)
    part.show(listID)
  end
  find()

  return { show = show, cancel = list.cancel, close = list.destroy }
end

function bookspage.create(ctx)
  local tabs = {}
  for i, book in ipairs(books) do
    local part = {
      id = book.id,
      label = book.label,
      body = function(...)
        return body(book, ...)
      end,
    }
    tabs[i] = { id = book.id, label = book.label, parts = { part } }
  end
  return { id = "books", label = "Ability books", switch = ctx.switch("Ability books", "filterBooks"), tabs = tabs }
end

return bookspage
