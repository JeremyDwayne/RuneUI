-- The options window's Manage profiles page. On the left, a src/ui/sidelist of the profiles, a click putting one in use
-- and a grip dragging it to another place, the name of the one in use with Rename, New and Delete, and a button that
-- adds a profile from each src/settings/templates template. On the right, an Export field that fills with the profile's
-- src/settings/profilestring string, an Import field that takes one with a name for it, the src/data/modules modules
-- as tick boxes, and a line saying what went wrong.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local modules = require("src/data/modules")
local profilestring = require("src/settings/profilestring")
local profiles = require("src/settings/profiles")
local sidelist = require("src/ui/sidelist")
local templates = require("src/settings/templates")

local profilepage = {}

local set = draw.set
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local MARGIN = 24
local TOP = 16
local ROW = 28
local GAP = 6
local BUTTON_W = 96
local LIST_W = 380
local LIST_H = 300
-- The space between the list's frame and its rows, how many rows show and a row's height.
local LIST_PAD = 6
local LIST_ROWS = 12
local LIST_ROW = (LIST_H - 2 * LIST_PAD) // LIST_ROWS
-- The gap between the two columns, which a line splits.
local SPLIT = 40
-- The gap between the Enabled Modules columns.
local MODULE_GAP = 8

-- What the status line says after each action that needs a word.
local MESSAGES = {
  name = "Pick a name no other profile has.",
  unreadable = "That is not a RuneUI profile string.",
  newer = "That string is from a newer RuneUI. Update RuneUI to import it.",
  exported = "Click the field, select all and copy.",
  long = "This profile is too long to export.",
}

-- The list of profiles on page, w by h, scrolled to the one in use, whose id is active. deps and state are the page's.
-- Returns the src/ui/sidelist.
local function profileList(page, w, h, active, deps, state)
  local list = deps.saved.profiles()
  local top = TOP + 28
  draw.rect(page, COLOURS.bronze, MARGIN, top, LIST_W, LIST_H)
  draw.rect(page, COLOURS.panel, MARGIN + 1, top + 1, LIST_W - 2, LIST_H - 2)
  -- A layer that starts at the rows, as a sidelist does, and is as wide and tall as the page leaves for a drag.
  local layer = draw.new(ui.Layer, page)
  draw.pos(layer, MARGIN + LIST_PAD, 0)
  draw.size(layer, w - MARGIN - LIST_PAD, h)
  for i, entry in ipairs(list.list()) do
    if entry.id == active then
      state.first = math.max(0, i - LIST_ROWS)
    end
  end
  local rows
  rows = sidelist.create(layer, top + LIST_PAD, LIST_W - 2 * LIST_PAD, LIST_ROWS, state, {
    lineH = LIST_ROW,
    -- Each profile's { id, name } is its entry's id.
    names = list.list,
    movable = function()
      return #list.list()
    end,
    title = function(entry)
      return entry.name
    end,
    move = function(entry, to)
      if list.move(entry.id, to) then
        rows.show()
        deps.profileMoved()
      end
    end,
    pick = function(entry)
      deps.pickProfile(entry.id)
    end,
    fill = function(row, entry)
      row.show(entry.name, nil, entry.id == active)
    end,
    redraw = function()
      rows.show()
    end,
  })
  rows.show()
  rows.grip()
  return rows
end

-- A src/options/pageset page. deps: { saved = src/settings/settings, pickProfile(id) putting a profile picked in the
-- list in use, profileSwitched(), run after the profile in use changes, profileMoved(), run after one takes another
-- place in the list, refresh() redrawing the HUD, confirm(options) opening a src/ui/popupwindow confirm }.
function profilepage.create(layer, w, h, deps, state)
  local saved = deps.saved
  local list = saved.profiles()
  local active = list.active()
  local rightX = MARGIN + LIST_W + SPLIT
  local rightW = w - rightX - MARGIN

  local function label(content, x, y, width, font, rgb)
    local t = draw.windowText(layer, font or FONTS.body, ui.AlignMode.TOPLEFT, x, y, width, 22)
    set(t, "content", content)
    set(t, "rgb", rgb or COLOURS.accent)
    return t
  end

  -- Left: the list's heading, then the profile in use's name and actions under it.
  label("Profiles", MARGIN, TOP, LIST_W)

  local status = label("", rightX, h - TOP - 22, rightW, FONTS.small, COLOURS.text)
  -- Shows message, one of MESSAGES by name or a line of its own.
  local function say(message)
    set(status, "content", MESSAGES[message] or message)
  end

  local nameY = TOP + 28 + LIST_H + 12
  local nameW = LIST_W - GAP - BUTTON_W
  local name = controls.inputField(layer, MARGIN, nameY, nameW, ROW, profiles.NAME_MAX)
  set(name, "content", list.name(active))
  local function rename()
    if list.rename(active, name.content) then
      deps.profileSwitched()
    else
      say("name")
    end
  end
  controls.gameButton(layer, "Rename", MARGIN + nameW + GAP, nameY, BUTTON_W, ROW, rename)
  controls.onEdit(name, function(_, reason)
    if reason == ui.InputFieldActionResult.SUBMIT then
      rename()
    end
  end)

  local actionsY = nameY + ROW + GAP + 4
  controls.gameButton(layer, "New", MARGIN, actionsY, BUTTON_W, ROW, function()
    saved.newProfile()
    deps.profileSwitched()
  end)
  controls.gameButton(layer, "Delete", MARGIN + BUTTON_W + GAP, actionsY, BUTTON_W, ROW, function()
    if active == profiles.DEFAULT then
      say(list.name(active) .. " cannot be deleted.")
      return
    end
    deps.confirm({
      title = "Delete " .. list.name(active) .. "?",
      body = "This profile and its settings are deleted, and "
        .. list.name(profiles.DEFAULT)
        .. " is used in its place.",
      confirmLabel = "Delete",
      onConfirm = function()
        saved.deleteProfile(active)
        deps.profileSwitched()
      end,
    })
  end)

  local templatesY = actionsY + ROW + GAP
  local templateW = (LIST_W - GAP) // 2
  for i, template in ipairs(templates.LIST) do
    local x, y = MARGIN + (i - 1) % 2 * (templateW + GAP), templatesY + (i - 1) // 2 * (ROW + GAP)
    controls.gameButton(layer, "New " .. template.name, x, y, templateW, ROW, function()
      saved.newProfile(template)
      deps.profileSwitched()
    end)
  end

  -- Right: Export and Import.
  local templatesH = (#templates.LIST + 1) // 2 * (ROW + GAP) - GAP
  rect(layer, COLOURS.line, rightX - SPLIT // 2, TOP, 1, templatesY + templatesH - TOP)
  local fieldW = rightW - GAP - BUTTON_W
  local buttonX = rightX + fieldW + GAP
  label("Share Profile", rightX, TOP, rightW)
  local exportY = TOP + 28
  local exported = controls.inputField(layer, rightX, exportY, fieldW, ROW, profilestring.MAX)
  controls.onEdit(exported)
  controls.gameButton(layer, "Export", buttonX, exportY, BUTTON_W, ROW, function()
    local shared, reason = list.export(active)
    set(exported, "content", shared or "")
    say(reason or "exported")
  end)
  -- The pasted string, then the name the profile takes, filled from the string as it is pasted.
  local importY = exportY + ROW + 44
  label("Import", rightX, importY - 28, rightW)
  local pasted = controls.inputField(layer, rightX, importY, rightW, ROW, profilestring.MAX)
  set(pasted, "emptyText", "Paste a profile string")
  local importNameY = importY + ROW + GAP
  local importName = controls.inputField(layer, rightX, importNameY, fieldW, ROW, profiles.NAME_MAX)
  set(importName, "emptyText", "Profile name")
  controls.onEdit(importName)
  controls.onEdit(pasted, function(_, reason, contents)
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      local named = profilestring.read(contents)
      if named ~= nil then
        set(importName, "content", named)
      end
    end
  end)
  controls.gameButton(layer, "Import", buttonX, importNameY, BUTTON_W, ROW, function()
    local id, reason = saved.importProfile(pasted.content, importName.content)
    if id == nil then
      say(reason)
      return
    end
    deps.profileSwitched()
  end)

  -- Below Import: the modules in two columns, the first holding the larger half, each column on a layer of its own.
  local modulesY = importNameY + ROW + 22
  label("Enabled Modules", rightX, modulesY, rightW)
  local columnW = (rightW - MODULE_GAP) // 2
  local perColumn = (#modules.LIST + 1) // 2
  local columns = {}
  for i = 1, 2 do
    columns[i] = draw.new(ui.Layer, layer)
    draw.pos(columns[i], rightX + (i - 1) * (columnW + MODULE_GAP), modulesY + 26)
    draw.size(columns[i], columnW, perColumn * controls.TICK_ROW_H)
  end
  local boxes = {}
  for i, module in ipairs(modules.LIST) do
    local column, y = columns[(i - 1) // perColumn + 1], ((i - 1) % perColumn) * controls.TICK_ROW_H
    boxes[i] = controls.tickRow(column, module.label, y, columnW, function(ticked)
      modules.set(saved, module.id, ticked)
      deps.refresh()
    end)
  end

  local function redraw()
    for i, module in ipairs(modules.LIST) do
      boxes[i].show(module.get(saved) == true)
    end
  end

  -- After the rest of the page, so a dragged grip stays over it.
  local rows = profileList(layer, w, h, active, deps, state)
  return { open = redraw, follow = rows.follow, close = rows.cancel, destroy = rows.destroy }
end

return profilepage
