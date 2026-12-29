-- The Ability books page: a tab for each of the game's books in src/data/abilitybooks, whose parts are the pages of the
-- book. Each lists what its page holds, with a tick on what shows in the game while the page's filter is on.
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
-- What the list of spellbooks offers after them.
local ALL = { id = "all", label = "All spellbooks" }

-- What page holds from the spellbook with that id, as src/options/search rows, each with its bookEntries entry. Holds
-- nothing while the game's list does not read.
local function holds(page, spellbook, bookEntries)
  local rows = {}
  for _, entry in ipairs(bookEntries(page.enum) or {}) do
    if (spellbook == ALL.id or spellbook == entry.spellbook) and (page.holds == nil or page.holds(entry)) then
      -- No source, which a search would find each of them by.
      rows[#rows + 1] = { name = entry.name, source = "", key = entry.struct, cause = entry.tiers, entry = entry }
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

-- Draws page, one of book's, on parent, w by h, as the body of a src/options/pages part.
local function body(book, page, parent, w, h, ctx)
  local saved, setHidden = ctx.saved, ctx.saves("setAbilitiesHidden")
  -- The id of the spellbook listed and what is typed, with what the page holds of that spellbook and what both leave.
  local spellbook, query, held, found = page.spellbooks and page.spellbooks[1].id or ALL.id, "", {}, {}

  local function shows(entry)
    return not saved.hiddenAbilities()[entry.hash]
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
    modules.show(saved, page.field, on)
    ctx.changed()
  end)
  local filterX = PAD + CHECK + grid.GAP
  local filter = draw.windowText(parent, draw.FONTS.body, LEFT, filterX, 0, grid.STEP - filterX, H)
  draw.set(filter, "content", "Filter this page")

  local function show()
    local on, shown = modules.shows(saved, page.field), 0
    for _, row in ipairs(found) do
      shown = shown + (shows(row.entry) and 1 or 0)
    end
    tick.show(on)
    draw.set(
      words,
      "content",
      on and "Ticked " .. page.noun .. " show in the book" or "The filter is off, so all " .. page.noun .. " show"
    )
    draw.set(count, "content", ("%d of %d ticked"):format(shown, #found))
    list.show(inColumns(found))
  end

  -- Lists what the spellbook picked and what is typed leave, from the top.
  local function find()
    held = holds(page, spellbook, ctx.bookEntries)
    found = query == "" and held or search.find(held, query)
    draw.set(
      nothing,
      "content",
      #held == 0 and "The game did not give its list of " .. page.noun or "Nothing by that name"
    )
    draw.set(nothing, "hidden", #found > 0)
    list.first = 0
    show()
  end

  -- Shows what changed, listing again while the game's list has not read.
  local function refresh()
    if #held == 0 then
      find()
    else
      show()
    end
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

  -- The page and the spellbook are picked between the filter's tick and the search, which has what is left.
  local pagesX = grid.STEP
  local spellbooksX = pagesX + (#book.pages > 1 and grid.STEP or 0)
  local searchX = spellbooksX + (page.spellbooks and grid.STEP or 0)
  local searchW = math.min(grid.COLUMN_W, w - controls.lineW(2) - grid.GAP - searchX)
  local field = controls.inputField(parent, searchX, 0, searchW, H, MOST_TYPED, true)
  draw.set(field, "emptyText", "Search " .. page.noun)
  controls.onEdit(field, function(_, reason, typed)
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      query = typed
      find()
    end
  end)
  -- Last, as their lists open over what is under them.
  if page.spellbooks ~= nil then
    local choices = table.move(page.spellbooks, 1, #page.spellbooks, 1, {})
    choices[#choices + 1] = ALL
    local from = controls.choices(parent, spellbooksX, 0, controls.W, H, choices, function(picked)
      spellbook = picked
      find()
    end)
    from.show(spellbook)
  end
  if #book.pages > 1 then
    local pages = controls.choices(parent, pagesX, 0, controls.W, H, book.pages, function(picked)
      ctx.open("books", book.id, picked)
    end)
    pages.show(page.id)
  end
  find()

  return { show = refresh, cancel = list.cancel, close = list.destroy }
end

function bookspage.create(ctx)
  local tabs = {}
  for i, book in ipairs(books) do
    local parts = {}
    for n, page in ipairs(book.pages) do
      parts[n] = {
        id = page.id,
        label = page.label,
        body = function(...)
          return body(book, page, ...)
        end,
      }
    end
    tabs[i] = { id = book.id, label = book.label, parts = parts }
  end
  return { id = "books", label = "Ability books", switch = ctx.switch("Ability books", "filterBooks"), tabs = tabs }
end

return bookspage
