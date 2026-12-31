-- The one popup everything is looked up in: abilities, buffs and debuffs, pictures, windows and settings. It has a
-- search field, or lists under one of its owner's, over two lists: the groups that hold what was found, and beside
-- them, or under them in a window of one column, the rows of the group chosen, each of which a click picks.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local panel = require("src/ui/panel")
local rowlist = require("src/ui/rowlist")
local search = require("src/options/search")
local textfit = require("src/lib/textfit")
local util = require("src/lib/util")

local finder = {}

local W = draw.WINDOW
local LEFT, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.BOTTOMRIGHT
local WIDTH, PAD, ROW_PAD, LIST_H = 576, panel.PAD, controls.ROW_PAD, 304
local LIST_Y = controls.H + 2 * PAD
local GROUPS_W, GROUP_H, COUNT_W = 206, 28, 34
-- The groups that show over the rows where there is no room beside them.
local FEW_GROUPS = 4
local ROW_H, ICON, BUTTON_W = 38, 26, 58
-- The line over a group's rows, and its button.
local OVER_H, OVER_BUTTON_W = 34, 100
local MOST_TYPED = 30
-- The opacity of a locked row's icon, under its padlock.
local LOCKED_ALPHA = 0.45

-- The popup, on parent, a layer over the window whose size is room. closed, optional, runs as it closes. Returns
-- { open(what, under, typed), type(typed), isOpen(), close(), frame() }. open opens it in the middle of the window.
-- With under, a box { x, y, w, h }, it opens under that and as wide, without a title or a field, and lists what typed
-- finds, then what each type gives it does. what is
--
-- { title, empty, rows,       empty is what its field reads while empty, and rows are src/options/search rows
--   picked(row),              whether a row is picked already
--   pick(row, on),            picks it, or puts it back, and returns why not when it cannot
--
-- and, each optional,
--
--   action, done, once,       the button's label and the one it has once picked, Add and Added when nil, and whether
--                             the first pick closes the popup
--   groups, start,            the group names in the order they list, none for no groups, and the one listed first
--   more(query), reading(),   further rows for a query of search.FIND_ONLY characters or more, and whether those are
--                             still being read
--   over(group),              what goes over the rows of the group chosen, { text, label, press }, a line with a button
--                             that closes the popup and runs press(), or nil for nothing
--   about(row), needs(row) }  a second line, and one for a row the player has yet to unlock
function finder.create(parent, room, closed)
  -- What open was given.
  local what = nil
  -- What is typed, the name of the group chosen, and whether the game's items were still being read at the last look.
  local query, group, wasReading = "", nil, false
  -- The src/ui/rowlist of the groups and that of what was found, and the text for no match.
  local groups, results, nothing = nil, nil, nil
  -- Where what was found goes, { layer, x, y, w }, the line over it, { layer, text, button }, and how tall that is
  -- while it shows.
  local area, over, overH = nil, nil, 0
  -- The row that could not be picked, with why, { row, why }.
  local refused = nil
  local box = panel.create(parent, room, function()
    if groups ~= nil then
      groups.destroy()
    end
    results.destroy()
    groups, results, over = nil, nil, nil
    if closed ~= nil then
      closed()
    end
  end)
  local f = { isOpen = box.isOpen, close = box.close }

  local function press(row)
    local item = row.item
    local why = what.pick(item, not what.picked(item))
    if what.once and why == nil then
      f.close()
      return
    end
    refused = why and { row = item, why = why }
    results.refill()
  end

  local function buildResult(row, w)
    row.bg = draw.hitArea(draw.rect(row.layer, W.row, 0, 0, w, ROW_H))
    draw.on(row.bg, "ONCLICK", function()
      press(row)
    end)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, ROW_PAD, (ROW_H - ICON) // 2)
    draw.size(row.icon, ICON, ICON)
    row.lock = draw.new(ui.Canvas, row.layer)
    local across, down = paint.padlock(row.lock, ICON)
    draw.pos(row.lock, ROW_PAD + across, (ROW_H - ICON) // 2 + down)
    row.name = draw.windowText(row.layer, draw.FONTS.body, LEFT, 0, 0, 0, 0)
    row.about = draw.windowText(row.layer, draw.FONTS.small, LEFT, 0, 0, 0, 0)
    row.right = w - BUTTON_W
    local top = (ROW_H - controls.H) // 2
    row.button = controls.button(row.layer, "", row.right, top, BUTTON_W, controls.H, "dark", function()
      press(row)
    end)
  end

  local function fillResult(row, item)
    local needs, picked = what.needs and what.needs(item), what.picked(item)
    local x = ROW_PAD + (item.sprite and ICON + 8 or 0)
    local w = row.right - 8 - x
    draw.set(row.icon, "hidden", item.sprite == nil)
    draw.set(row.lock, "hidden", needs == nil)
    if item.sprite ~= nil then
      draw.icon(row.icon, item.sprite)
      draw.set(row.icon, "alpha", needs and LOCKED_ALPHA or 1)
    end
    local why = refused ~= nil and refused.row == item and refused.why
    local line = why or needs or what.about and what.about(item) or ""
    draw.set(row.about, "content", textfit.windowCut(util.firstLine(line), w, draw.POINTS.small))
    draw.set(row.about, "rgb", why and W.accent or W.mutedText)
    draw.set(row.name, "content", textfit.windowCut(item.name, w, draw.POINTS.body))
    -- One with no second line has its name down the middle.
    draw.pos(row.name, x, line == "" and 0 or 3)
    draw.size(row.name, w, line == "" and ROW_H or 18)
    draw.pos(row.about, x, 20)
    draw.size(row.about, w, 15)
    draw.set(row.button.label, "content", picked and (what.done or "Added") or what.action or "Add")
    draw.set(row.button.label, "rgb", picked and W.accent or W.text)
  end

  -- The line that goes over the rows of a group.
  local function buildOver()
    local layer, y = draw.new(ui.Layer, area.layer), (OVER_H - controls.H) // 2
    draw.pos(layer, area.x, area.y)
    draw.size(layer, area.w, OVER_H)
    draw.rect(layer, W.sidebar, 0, 0, area.w, OVER_H)
    local right = area.w - OVER_BUTTON_W
    return {
      layer = layer,
      text = draw.windowText(layer, draw.FONTS.body, LEFT, ROW_PAD, 0, right - 8 - ROW_PAD, OVER_H),
      button = controls.button(layer, "", right, y, OVER_BUTTON_W, controls.H, "dark", function()
        local run = what.over(group).press
        f.close()
        run()
      end),
    }
  end

  -- Shows what goes over the rows of the group chosen, and makes the list of them, anew when that changes its height.
  local function makeRoom()
    local line = over ~= nil and what.over(group) or nil
    if over ~= nil then
      draw.set(over.layer, "hidden", line == nil)
    end
    if line ~= nil then
      draw.set(over.text, "content", line.text)
      draw.set(over.button.label, "content", line.label)
    end
    local top = line ~= nil and OVER_H or 0
    if results ~= nil and top == overH then
      return
    elseif results ~= nil then
      results.destroy()
      draw.destroy(results.layer)
    end
    overH = top
    local place = { x = area.x, y = area.y + top, w = area.w, rows = (LIST_H - top) // ROW_H }
    results = rowlist.create(area.layer, place, ROW_H, true, buildResult, fillResult)
  end

  -- Lists what the query finds.
  local function find()
    local found = search.find(what.rows, query)
    if what.more ~= nil and #query >= search.FIND_ONLY then
      for _, row in ipairs(what.more(query)) do
        found[#found + 1] = row
      end
    end
    if groups ~= nil then
      local listed, has = search.groups(found, what.groups), false
      for _, each in ipairs(listed) do
        has = has or each.name == group
      end
      group = has and group or search.ALL
      groups.show(listed)
    end
    makeRoom()
    wasReading = what.reading ~= nil and what.reading()
    draw.set(nothing, "content", wasReading and "Still reading the game's items" or "Nothing by that name")
    draw.set(nothing, "hidden", #found > 0)
    results.show(search.inGroup(found, group or search.ALL))
  end

  function f.type(typed)
    query, refused, results.first = typed:lower(), nil, 0
    find()
  end

  local function buildGroup(row, w)
    row.bg = draw.hitArea(draw.rect(row.layer, W.sidebar, 0, 0, w, GROUP_H))
    row.face = draw.inside(row.layer, W.sidebar, 0, 0, w, GROUP_H)
    row.nameW = w - COUNT_W - 8
    row.name = draw.windowText(row.layer, draw.FONTS.row, LEFT, ROW_PAD, 0, row.nameW, GROUP_H)
    row.count = draw.windowText(row.layer, draw.FONTS.small, RIGHT, w - COUNT_W - 6, 0, COUNT_W, GROUP_H)
    draw.on(row.bg, "ONCLICK", function()
      group, results.first = row.item.name, 0
      find()
    end)
  end

  local function fillGroup(row, item)
    controls.paintChosen(row.bg, row.face, item.name == group, W.sidebar)
    draw.set(row.name, "content", textfit.windowCut(item.name, row.nameW, draw.POINTS.row))
    draw.set(row.count, "content", tostring(item.count))
  end

  function f.open(opened, under, typedFirst)
    f.close()
    what, query, group = opened, (typedFirst or ""):lower(), opened.groups and (opened.start or search.ALL)
    refused = nil
    local width, y = under and under.w or math.min(WIDTH, room.w - 2 * PAD), under and PAD or LIST_Y
    -- How tall the groups are over the rows, or 0 beside them.
    local overRows = what.groups ~= nil and width < 2 * GROUPS_W and FEW_GROUPS * GROUP_H or 0
    local layer = box.open(under == nil and what.title or nil, width, y + overRows + LIST_H + PAD, under)
    if under == nil then
      local field = controls.inputField(layer, PAD, PAD, width - 2 * PAD, controls.H, MOST_TYPED, true)
      draw.set(field, "emptyText", what.empty)
      controls.onEdit(field, function(_, reason, typed)
        if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
          f.type(typed)
        end
      end)
    end
    local x, right = PAD, width - PAD
    if what.groups ~= nil then
      local stacked = overRows > 0
      local w, h = stacked and right - x or GROUPS_W, stacked and overRows or LIST_H
      draw.rect(layer, W.sidebar, x, y, w, h)
      groups = rowlist.create(layer, { x = x, y = y, w = w, rows = h // GROUP_H }, GROUP_H, true, buildGroup, fillGroup)
      x, y = stacked and x or x + w, y + overRows
    end
    area = { layer = layer, x = x, y = y, w = right - x }
    over = what.over ~= nil and buildOver() or nil
    nothing = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, x, y, right - x, LIST_H)
    find()
  end

  -- Runs every frame. The items the game names are read a few at a time, so once they are the query finds more.
  function f.frame()
    if results ~= nil and wasReading and not what.reading() then
      find()
    end
  end

  return f
end

return finder
