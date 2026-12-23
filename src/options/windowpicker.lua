-- The Windows page's Add window popup: a header with its title, a search field and a close button over a
-- src/ui/rowlist of the game windows, open ones under Open now and the rest under Closed, each with a check box
-- ticked while the window has its own opacity. It draws on open and on a query, scroll or tick, never on a page
-- redraw.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local rowlist = require("src/ui/rowlist")

local windowpicker = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local HEAD = 40
local CLOSE = controls.CLOSE_SIZE
local ROW = 34
local CHECK = 22

-- A w by h popup at x, y on parent, hidden until opened. deps: { windows() returning src/game/windowskin's windows(),
-- picked(name) saying whether the window has its own opacity, toggle(name, on) giving it one or taking it away }.
-- Returns { open(top), close, isOpen, follow, destroy }: open shows it with its top at top on parent, follow runs
-- every frame to move a held scrollbar thumb, and destroy frees what the scrollbar built on the screen layer.
function windowpicker.create(parent, x, y, w, h, deps)
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x, y)
  draw.size(layer, w, h)
  hitArea(rect(layer, COLOURS.edge, 0, 0, w, h))
  rect(layer, COLOURS.border, 1, 1, w - 2, h - 2)
  rect(layer, COLOURS.popup, 2, 2, w - 4, h - 4)

  local shown = false
  local query = ""
  local close

  local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 14, 2, 110, HEAD - 2)
  set(title, "content", "Add window")
  local field = controls.inputField(layer, 126, 9, w - 126 - CLOSE - 20, 24, 30, true)
  set(field, "emptyText", "Search windows")
  controls.closeButton(layer, w - CLOSE - 10, 11, function()
    close()
  end)
  rect(layer, COLOURS.line, 2, HEAD, w - 4, 1)

  local listY = HEAD + 1
  local listW = w - 4
  local listH = h - listY - 2

  local list
  -- Gives row's window its own opacity or takes it away, for a click cy down the row that lands where the list shows
  -- it, then shows every row's tick again.
  local function toggle(row, cy, ticked)
    if row.item ~= nil and row.item.frame ~= nil and list.shows(row, cy) then
      deps.toggle(row.item.frame.name, ticked)
    end
    list.refill()
  end

  local function buildRow(row)
    local rowW = listW - rowlist.BAR_SPACE
    row.bg = hitArea(rect(row.layer, COLOURS.popup, 0, 0, rowW, ROW))
    rect(row.layer, COLOURS.rowAlt, 0, ROW - 1, rowW, 1)
    row.label = text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, 44, 0, rowW - 56, ROW)
    row.check = controls.check(row.layer, 12, (ROW - CHECK) // 2, CHECK, function(ticked)
      toggle(row, ROW // 2, ticked)
    end)
    on(row.bg, "ONCLICK", function(_, _, cy)
      if row.item ~= nil and row.item.frame ~= nil then
        toggle(row, cy, not deps.picked(row.item.frame.name))
      end
    end)
  end

  local function fillRow(row, item)
    local window = item.frame ~= nil
    set(row.label, "content", item.label)
    set(row.label, "rgb", window and COLOURS.text or COLOURS.accent)
    draw.pos(row.label, window and 44 or 12, 0)
    set(row.check.check, "hidden", not window)
    row.check.show(window and deps.picked(item.frame.name))
  end

  list = rowlist.create(layer, 2, listY, listW, listH, ROW, COLOURS.popup, buildRow, fillRow)
  for _, row in ipairs(list.rows) do
    list.bar.wheel(row.check.check)
  end
  list.bar.grip(layer, list.barX, list.barY)
  -- Built after the list, whose background would cover it.
  local empty = text(layer, FONTS.body, ui.AlignMode.CENTRE, 2, listY, listW, 60)
  set(empty, "rgb", COLOURS.mutedText)
  set(empty, "content", "No window matches")

  -- Lists the windows whose label holds the query, under a heading for each group that has any.
  local function fill()
    local split = deps.windows()
    local items = {}
    for _, group in ipairs({ { "Open now", split.open }, { "Closed", split.closed } }) do
      local heading = { label = group[1] }
      for _, frame in ipairs(group[2]) do
        if query == "" or frame.label:lower():find(query, 1, true) then
          if heading ~= nil then
            items[#items + 1] = heading
            heading = nil
          end
          items[#items + 1] = { label = frame.label, frame = frame }
        end
      end
    end
    set(empty, "hidden", #items > 0)
    list.show(items)
  end

  -- The field also reports its contents on Enter, Esc and focus loss, which can come after the popup closed.
  controls.onEdit(field, function(_, _, contents)
    local typed = (contents or ""):lower()
    if not shown or typed == query then
      return
    end
    query = typed
    fill()
  end)
  set(layer, "hidden", true)

  function close()
    if not shown then
      return
    end
    shown = false
    list.bar.cancel()
    set(layer, "hidden", true)
  end

  return {
    open = function(top)
      draw.pos(layer, x, top)
      shown = true
      if query ~= "" then
        query = ""
        set(field, "content", "")
      end
      fill()
      set(layer, "hidden", false)
    end,
    close = close,
    isOpen = function()
      return shown
    end,
    follow = list.bar.follow,
    destroy = list.bar.destroy,
  }
end

return windowpicker
