-- The dialogs that set many settings of a part at once, by ticked section: Apply to, which copies them to the parts
-- ticked beside them, and Reset, which puts them back as a new profile has them.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local panel = require("src/ui/panel")
local rowlist = require("src/ui/rowlist")
local textfit = require("src/lib/textfit")

local copydialog = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD, ROW_PAD, CHECK, HEAD_H, ROW_H = panel.PAD, controls.ROW_PAD, controls.CHECK, 24, 28
-- The most rows a list shows at once, and one over another where they do not fit side by side.
local MOST, MOST_STACKED = 10, 6
local ALL = { label = "All" }

-- Whether every item of list is ticked.
local function hasAll(list)
  for _, item in ipairs(list.items) do
    if item ~= ALL and not list.chosen[item.id] then
      return false
    end
  end
  return true
end

-- The dialogs, on parent, a layer over the window whose size is room. Returns { apply(name, sections, targets, run),
-- reset(name, sections, run), isOpen(), close() }. name is the part's, and sections and targets are { id, label }
-- each. run gets the ids of the ticked sections, and for apply those of the ticked targets, as sets.
function copydialog.create(parent, room)
  local lists = {}
  local box = panel.create(parent, room, function()
    for _, list in ipairs(lists) do
      list.rows.destroy()
    end
    lists = {}
  end)
  local dialog = { isOpen = box.isOpen, close = box.close }

  -- Builds list's ticks at x, y on layer, rows of them showing, w wide. ticked() runs after each change.
  local function addList(layer, list, x, y, w, rows, ticked)
    if list.heading ~= nil then
      controls.heading(layer, list.heading, x + ROW_PAD, y - HEAD_H, w - ROW_PAD)
    end
    local area, shaded = { x = x, y = y, w = w, rows = rows }, false
    list.rows = rowlist.create(layer, area, ROW_H, #list.items > rows, function(row, rowW)
      row.bg = draw.hitArea(draw.rect(row.layer, shaded and W.rowAlt or W.row, 0, 0, rowW, ROW_H))
      shaded = not shaded
      row.nameW = rowW - 2 * ROW_PAD - CHECK
      row.label = draw.windowText(row.layer, draw.FONTS.body, LEFT, ROW_PAD, 0, row.nameW, ROW_H)
      row.check = controls.check(row.layer, rowW - CHECK, (ROW_H - CHECK) // 2, function(on)
        for _, item in ipairs(row.item == ALL and list.items or { row.item }) do
          if item ~= ALL then
            list.chosen[item.id] = on or nil
          end
        end
        ticked()
      end)
    end, function(row, item)
      draw.set(row.label, "content", textfit.windowCut(item.label, row.nameW, draw.POINTS.body))
      if item == ALL then
        row.check.show(hasAll(list))
      else
        row.check.show(list.chosen[item.id] == true)
      end
    end)
    list.rows.show(list.items)
  end

  -- Opens a dialog w wide with a list of ticks for each of opened, { items, chosen, heading } side by side, or one
  -- under another in a window that is narrower, chosen being the set of ids ticked and heading optional. A button
  -- reading action closes it and runs run while every list has a tick.
  local function open(title, w, opened, action, run)
    dialog.close()
    local stacked, headH = w > room.w, opened[1].heading and HEAD_H or 0
    w = math.min(w, room.w - 2 * PAD)
    local across = stacked and 1 or #opened
    local columnW = (w - PAD) // across - PAD
    -- Where each list goes, and the buttons under them.
    local spots, buttonY = {}, PAD
    for i, list in ipairs(opened) do
      local rows = math.min(stacked and MOST_STACKED or MOST, #list.items)
      local top = (stacked and buttonY or PAD) + headH
      spots[i] = { x = PAD + (stacked and 0 or (i - 1) * (columnW + PAD)), y = top, rows = rows }
      buttonY = math.max(buttonY, top + rows * ROW_H + PAD)
    end
    local layer = box.open(title, w, buttonY + controls.H + PAD)
    local buttons
    local function ready()
      for _, list in ipairs(lists) do
        if next(list.chosen) == nil then
          return false
        end
      end
      return true
    end
    local function ticked()
      for _, list in ipairs(lists) do
        list.rows.refill()
      end
      buttons[1].group.set("alpha", ready() and 1 or controls.FADED)
    end
    lists = opened
    for i, list in ipairs(lists) do
      addList(layer, list, spots[i].x, spots[i].y, columnW, spots[i].rows, ticked)
    end
    local function finish()
      if ready() then
        dialog.close()
        run()
      end
    end
    local line = { { label = action, press = finish }, { label = "Cancel", press = dialog.close } }
    buttons = controls.buttonLine(layer, w - PAD, buttonY, line)
    ticked()
  end

  -- Starts with every section ticked but Visibility, and no target, so a hasty click changes nothing.
  function dialog.apply(name, sections, targets, run)
    local sectionIDs, targetIDs = {}, {}
    for _, section in ipairs(sections) do
      sectionIDs[section.id] = section.id ~= "visibility" or nil
    end
    local listed = #targets > 1 and { ALL, table.unpack(targets) } or targets
    open(
      "Apply " .. name .. " to",
      500,
      {
        { heading = "Settings", items = sections, chosen = sectionIDs },
        { heading = "To", items = listed, chosen = targetIDs },
      },
      "Apply",
      function()
        run(sectionIDs, targetIDs)
      end
    )
  end

  function dialog.reset(name, sections, run)
    local sectionIDs = {}
    for _, section in ipairs(sections) do
      sectionIDs[section.id] = true
    end
    open("Reset " .. name, 300, { { items = sections, chosen = sectionIDs } }, "Reset", function()
      run(sectionIDs)
    end)
  end

  return dialog
end

return copydialog
