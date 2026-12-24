-- The dialogs that set many settings of a part at once, by ticked section: Apply to, which copies them to the parts
-- ticked beside them, and Reset, which puts them back as a new profile has them.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local panel = require("src/ui/panel")
local rowlist = require("src/ui/rowlist")

local copydialog = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD, GAP, HEAD_H, ROW_H, CHECK = 10, 6, 24, 28, 18
-- The most rows a list shows at once.
local MOST = 10
local BUTTON_W, BUTTON_H = 84, 26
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

-- The dialogs, on parent, which spans the window. Returns { apply(name, sections, targets, run), reset(name, sections,
-- run), isOpen(), close(), follow(), cancel() }. name is the part's, and sections and targets are { id, label } each.
-- run gets the ids of the ticked sections, and for apply those of the ticked targets, as sets.
function copydialog.create(parent)
  local lists = {}
  local box = panel.create(parent, function()
    for _, list in ipairs(lists) do
      list.rows.destroy()
    end
    lists = {}
  end)
  local dialog = { isOpen = box.isOpen }

  function dialog.cancel()
    for _, list in ipairs(lists) do
      list.rows.cancel()
    end
  end

  function dialog.close()
    dialog.cancel()
    box.close()
  end

  function dialog.follow()
    for _, list in ipairs(lists) do
      list.rows.follow()
    end
  end

  -- Builds list's ticks at x, y on layer, rows of them w wide in all. ticked() runs after each change.
  local function addList(layer, list, x, y, w, rows, ticked)
    if list.heading ~= nil then
      local heading = draw.windowText(layer, draw.FONTS.body, LEFT, x + PAD, y - HEAD_H, w - PAD, HEAD_H)
      draw.set(heading, "content", list.heading)
      draw.set(heading, "rgb", W.accent)
    end
    local area, shaded = { x = x, y = y, w = w, rows = math.min(rows, #list.items) }, false
    list.rows = rowlist.create(layer, area, ROW_H, #list.items > rows, function(row, rowW)
      row.bg = draw.hitArea(draw.rect(row.layer, shaded and W.rowAlt or W.row, 0, 0, rowW, ROW_H))
      shaded = not shaded
      row.label = draw.windowText(row.layer, draw.FONTS.body, LEFT, PAD, 0, rowW - 2 * PAD - CHECK, ROW_H)
      row.check = controls.check(row.layer, rowW - PAD - CHECK, (ROW_H - CHECK) // 2, CHECK, function(on)
        for _, item in ipairs(row.item == ALL and list.items or { row.item }) do
          if item ~= ALL then
            list.chosen[item.id] = on or nil
          end
        end
        ticked()
      end)
    end, function(row, item)
      draw.set(row.label, "content", item.label)
      if item == ALL then
        row.check.show(hasAll(list))
      else
        row.check.show(list.chosen[item.id] == true)
      end
    end)
    list.rows.show(list.items)
  end

  -- Opens a dialog w wide with a list of ticks for each of opened, { items, chosen, heading } side by side, chosen
  -- being the set of ids ticked and heading optional. A button reading action closes it and runs run while every list
  -- has a tick.
  local function open(title, w, opened, action, run)
    dialog.close()
    local rows, columnW = 0, (w - 2 * PAD - (#opened - 1) * PAD) // #opened
    for _, list in ipairs(opened) do
      rows = math.min(MOST, math.max(rows, #list.items))
    end
    local listY = opened[1].heading and PAD + HEAD_H or PAD
    local buttonY = listY + rows * ROW_H + PAD
    local layer = box.open(title, w, buttonY + BUTTON_H + PAD)
    local button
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
      button.group.set("alpha", ready() and 1 or controls.FADED)
    end
    lists = opened
    for i, list in ipairs(lists) do
      addList(layer, list, PAD + (i - 1) * (columnW + PAD), listY, columnW, rows, ticked)
    end
    local x = w - PAD - BUTTON_W
    button = controls.button(layer, action, x, buttonY, BUTTON_W, BUTTON_H, "dark", function()
      if ready() then
        dialog.close()
        run()
      end
    end)
    controls.button(layer, "Cancel", x - GAP - BUTTON_W, buttonY, BUTTON_W, BUTTON_H, "dark", dialog.close)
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
      440,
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
