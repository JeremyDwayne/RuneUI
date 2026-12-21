-- The options window's Manage profiles page. On the left, every profile in the game's list, a click on one putting
-- it in use, then for the profile in use its name field with Rename, New and Delete, and a button that adds a profile
-- from each src/templates template. On the right, an Export field that fills with the profile's src/profilestring
-- string, an Import field that takes one with a name field it fills from the string, the profile's Enabled Modules
-- as two columns of tick boxes, one per src/modules module, and a line saying what went wrong. src/options builds it
-- on its first visit and again after each profile change.
local controls = require("src/controls")
local draw = require("src/draw")
local modules = require("src/modules")
local profilestring = require("src/profilestring")
local profiles = require("src/profiles")
local templates = require("src/templates")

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
-- The gap between the two columns, which a line splits.
local SPLIT = 40
-- The Enabled Modules rows: their height, the tick box's side, the label's inset and the gap between the columns.
local MODULE_ROW = 26
local MODULE_CHECK = 17
local MODULE_PAD = 10
local MODULE_GAP = 8

-- What the status line says after each action that needs a word.
local MESSAGES = {
  name = "Pick a name no other profile has.",
  default = "The first profile cannot be deleted.",
  unreadable = "That is not a RuneUI profile string.",
  newer = "That string is from a newer RuneUI. Update RuneUI to import it.",
  exported = "Click the field, select all and copy.",
  long = "This profile is too long to export.",
}

-- Builds the page on layer, w by h. deps: { saved = src/settings, pick(id) putting a profile picked in the list in
-- use, switched = function run after the profile in use changes, changed = function redrawing the HUD after a
-- module is turned on or off, confirm = function(options) opening a src/popupwindow confirm }. Returns { follow,
-- redraw }: follow is a no-op the options window calls on each frame, and redraw ticks each module's box as its
-- setting stands, as another page or the ribbon can change one.
function profilepage.create(layer, w, h, deps)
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

  -- Left: the list, then the profile in use's name and actions.
  label("Profiles", MARGIN, TOP, LIST_W)
  local profileList = controls.dropdown(layer, MARGIN, TOP + 28, LIST_W, LIST_H, deps.pick, 0)
  profileList.show(list.list(), active)

  local status = label("", rightX, h - TOP - 22, rightW, FONTS.small, COLOURS.text)
  local function say(message)
    set(status, "content", MESSAGES[message] or "")
  end

  local nameY = TOP + 28 + LIST_H + 12
  local nameW = LIST_W - GAP - BUTTON_W
  local name = controls.inputField(layer, MARGIN, nameY, nameW, ROW, profiles.NAME_MAX)
  name.content = list.name(active)
  local function rename()
    if list.rename(active, name.content) then
      deps.switched()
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
    deps.switched()
  end)
  controls.gameButton(layer, "Delete", MARGIN + BUTTON_W + GAP, actionsY, BUTTON_W, ROW, function()
    if active == profiles.DEFAULT then
      say("default")
      return
    end
    deps.confirm({
      title = "Delete " .. list.name(active) .. "?",
      body = "This profile and its settings are deleted, and "
        .. list.name(profiles.DEFAULT)
        .. " is used in its place.",
      cancelLabel = "Cancel",
      confirmLabel = "Delete",
      onConfirm = function()
        saved.deleteProfile(active)
        deps.switched()
      end,
    })
  end)

  local templatesY = actionsY + ROW + GAP
  local templateW = (LIST_W - GAP * (#templates.LIST - 1)) // #templates.LIST
  for i, template in ipairs(templates.LIST) do
    local x = MARGIN + (i - 1) * (templateW + GAP)
    controls.gameButton(layer, "New " .. template.name, x, templatesY, templateW, ROW, function()
      saved.newProfile(template)
      deps.switched()
    end)
  end

  -- Right: Export and Import.
  rect(layer, COLOURS.line, rightX - SPLIT // 2, TOP, 1, templatesY + ROW - TOP)
  local fieldW = rightW - GAP - BUTTON_W
  local buttonX = rightX + fieldW + GAP
  label("Share Profile", rightX, TOP, rightW)
  local exportY = TOP + 28
  local exported = controls.inputField(layer, rightX, exportY, fieldW, ROW, profilestring.MAX)
  controls.onEdit(exported)
  controls.gameButton(layer, "Export", buttonX, exportY, BUTTON_W, ROW, function()
    local shared, reason = list.export(active)
    exported.content = shared or ""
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
        importName.content = named
      end
    end
  end)
  controls.gameButton(layer, "Import", buttonX, importNameY, BUTTON_W, ROW, function()
    local id, reason = saved.importProfile(pasted.content, importName.content)
    if id == nil then
      say(reason)
      return
    end
    deps.switched()
  end)

  -- Below Import: the modules in two columns, the first holding the larger half, each column on a layer of its own.
  local modulesY = importNameY + ROW + 22
  label("Enabled Modules", rightX, modulesY, rightW)
  local columnW = (rightW - MODULE_GAP) // 2
  local perColumn = (#modules.LIST + 1) // 2
  local labelW = columnW - 2 * MODULE_PAD - MODULE_CHECK
  local columns = {}
  for i = 1, 2 do
    columns[i] = draw.new(ui.Layer, layer)
    draw.pos(columns[i], rightX + (i - 1) * (columnW + MODULE_GAP), modulesY + 26)
    draw.size(columns[i], columnW, perColumn * MODULE_ROW)
  end
  local boxes = {}
  for i, module in ipairs(modules.LIST) do
    local column, y = columns[(i - 1) // perColumn + 1], ((i - 1) % perColumn) * MODULE_ROW
    rect(column, (y // MODULE_ROW) % 2 == 0 and COLOURS.row or COLOURS.rowAlt, 0, y, columnW, MODULE_ROW)
    local title = draw.windowText(column, FONTS.body, ui.AlignMode.TOPLEFT, MODULE_PAD, y, labelW, MODULE_ROW)
    set(title, "content", module.label)
    local checkY = y + (MODULE_ROW - MODULE_CHECK) // 2
    boxes[i] = controls.check(column, columnW - MODULE_PAD - MODULE_CHECK, checkY, MODULE_CHECK, function(ticked)
      modules.set(saved, module.id, ticked)
      deps.changed()
    end)
  end

  local function redraw()
    for i, module in ipairs(modules.LIST) do
      boxes[i].show(module.get(saved) == true)
    end
  end
  redraw()

  return { follow = function() end, redraw = redraw }
end

return profilepage
