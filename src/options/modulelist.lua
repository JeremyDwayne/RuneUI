-- The options window's sidebar: the profile in use over the list of pages, each page of a module with the tick that
-- turns the module on or off. A window too narrow for it has a box that opens the pages as a list instead.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local partheader = require("src/options/partheader")
local picklist = require("src/ui/picklist")
local tabstrip = require("src/options/tabstrip")

local modulelist = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local ROW_H, HEAD_H, ROW_PAD = 32, 30, controls.ROW_PAD
-- The sidebar's width, the space at the sides of its rows and their width.
modulelist.W, modulelist.PAD = 184, 6
modulelist.ROW_W = modulelist.W - 2 * modulelist.PAD - 1
local PAD, ROW_W = modulelist.PAD, modulelist.ROW_W

-- Draws groups, { heading, pages } each, on parent, h tall, over what openProfiles(box) opens, the profile list, under
-- a box { x, y, w, h } on parent. pick(id) runs as a page is clicked. Returns show(chosen, profile): chosen is the id
-- of the page shown and profile the name of the one in use.
function modulelist.create(parent, h, groups, openProfiles, pick)
  draw.rect(parent, W.sidebar, 0, 0, modulelist.W, h)
  local lineW = draw.px(parent, 1)
  draw.rect(parent, W.line, modulelist.W - lineW, 0, lineW, h)
  local nameProfile = picklist.box(parent, PAD, tabstrip.Y, ROW_W, controls.H, function()
    openProfiles({ x = PAD, y = tabstrip.Y, w = ROW_W, h = controls.H })
  end)

  -- The first row is level with the line over a page's preview.
  local rows, y = {}, tabstrip.H + (partheader.H - ROW_H) // 2
  local function addPage(page)
    local row = { page = page }
    row.edge = draw.hitArea(draw.rect(parent, W.sidebar, PAD, y, ROW_W, ROW_H))
    row.face = draw.inside(parent, W.sidebar, PAD, y, ROW_W, ROW_H)
    draw.on(row.edge, "ONCLICK", function()
      pick(page.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.row, LEFT, PAD + ROW_PAD, y, ROW_W - 2 * ROW_PAD, ROW_H)
    draw.set(label, "content", page.label)
    if page.switch ~= nil then
      local x = PAD + ROW_W - ROW_PAD - controls.CHECK
      row.check = controls.check(parent, x, y + (ROW_H - controls.CHECK) // 2, page.switch.set)
    end
    rows[#rows + 1] = row
    y = y + ROW_H
  end

  for _, group in ipairs(groups) do
    if group.heading ~= nil then
      local heading = draw.windowText(parent, draw.FONTS.small, LEFT, PAD + ROW_PAD, y + 8, ROW_W, HEAD_H - 8)
      draw.set(heading, "content", group.heading)
      draw.set(heading, "rgb", W.accent)
      y = y + HEAD_H
    end
    for _, page in ipairs(group.pages) do
      addPage(page)
    end
  end

  return function(chosen, profile)
    nameProfile(profile)
    for _, row in ipairs(rows) do
      controls.paintChosen(row.edge, row.face, row.page.id == chosen, W.sidebar)
      if row.check ~= nil then
        row.check.show(row.page.switch.get())
      end
    end
  end
end

-- Draws a box at x on parent, w wide, that names the page shown and opens the list of the pages of groups. open(box,
-- entries, options) opens a src/ui/picklist under box. pick(id) runs as a page is clicked. Returns show(chosen), chosen
-- being the id of the page shown.
function modulelist.fold(parent, x, w, groups, open, pick)
  local entries, names, shown = {}, {}, nil
  for _, group in ipairs(groups) do
    if group.heading ~= nil then
      entries[#entries + 1] = { heading = true, label = group.heading }
    end
    for _, page in ipairs(group.pages) do
      entries[#entries + 1] = { id = page.id, label = page.label, tick = page.switch }
      names[page.id] = page.label
    end
  end
  local box = { x = x, y = tabstrip.Y, w = w, h = controls.H }
  local name = picklist.box(parent, box.x, box.y, box.w, box.h, function()
    open(box, entries, { chosen = shown, pick = pick })
  end)
  return function(chosen)
    shown = chosen
    name(names[chosen])
  end
end

return modulelist
