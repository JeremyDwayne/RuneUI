-- The options window's sidebar: the profile in use over the list of pages, each page of a module with the tick that
-- turns the module on or off.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local picklist = require("src/ui/picklist")

local modulelist = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD, ROW_H, HEAD_H, CHECK, PROFILE_H = 6, 32, 30, 18, 26

-- Draws groups, { heading, pages } each, on parent, w by h, over what openProfiles(box) opens, the profile list, under
-- a box { x, y, w, h } on parent. pick(id) runs as a page is clicked. Returns show(chosen, profile): chosen is the id
-- of the page shown and profile the name of the one in use.
function modulelist.create(parent, w, h, groups, openProfiles, pick)
  draw.rect(parent, W.sidebar, 0, 0, w, h)
  draw.rect(parent, W.line, w - 1, 0, 1, h)
  local rowW, y = w - 2 * PAD - 1, PAD + 2
  local profileY = y
  local nameProfile = picklist.box(parent, PAD, y, rowW, PROFILE_H, function()
    openProfiles({ x = PAD, y = profileY, w = rowW, h = PROFILE_H })
  end)
  y = y + PROFILE_H + PAD + 2

  local rows = {}
  local function addPage(page)
    local row = { page = page }
    row.edge = draw.hitArea(draw.rect(parent, W.sidebar, PAD, y, rowW, ROW_H))
    row.face = draw.rect(parent, W.sidebar, PAD + 1, y + 1, rowW - 2, ROW_H - 2)
    draw.on(row.edge, "ONCLICK", function()
      pick(page.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.row, LEFT, PAD + 6, y, rowW - 12, ROW_H)
    draw.set(label, "content", page.label)
    if page.switch ~= nil then
      local x = PAD + rowW - CHECK - 4
      row.check = controls.check(parent, x, y + (ROW_H - CHECK) // 2, CHECK, page.switch.set)
    end
    rows[#rows + 1] = row
    y = y + ROW_H
  end

  for _, group in ipairs(groups) do
    if group.heading ~= nil then
      local heading = draw.windowText(parent, draw.FONTS.small, LEFT, PAD + 6, y + 8, rowW, HEAD_H - 8)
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

return modulelist
