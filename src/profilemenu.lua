-- The options window's Manage profiles popup: every profile in the game's list, a click on one putting it in use,
-- then for the profile in use its name field with Rename, New and Delete, an Export field that fills with the
-- profile's src/profilestring string, an Import field that takes one, and a line saying what went wrong. Built as
-- it opens and destroyed as it closes.
local controls = require("src/controls")
local draw = require("src/draw")
local profilestring = require("src/profilestring")
local profiles = require("src/profiles")

local profilemenu = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

profilemenu.W = 470
profilemenu.H = 430
local PAD = 12
local ROW = 28
local GAP = 6
local BUTTON_W = 96
local CLOSE = controls.CLOSE_SIZE
local LIST_H = 132

-- What the status line says after each failed action.
local MESSAGES = {
  name = "Pick a name no other profile has.",
  default = "Default cannot be deleted.",
  unreadable = "That is not a RuneUI profile string.",
  newer = "That string is from a newer RuneUI. Update RuneUI to import it.",
  exported = "Click the field, select all and copy.",
  long = "This profile is too long to export.",
}

-- Opens the popup at x, y on parent. deps: { saved = src/settings, pick(id) putting a profile picked in the list in
-- use, switched = function run after the profile in use changes, confirm = function(options) opening a
-- src/popupwindow confirm, close = function run as the X closes it }. Returns { destroy }.
function profilemenu.open(parent, x, y, deps)
  local saved = deps.saved
  local list = saved.profiles()
  local active = list.active()
  local w, h = profilemenu.W, profilemenu.H
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x, y)
  draw.size(layer, w, h)
  draw.hitArea(rect(layer, COLOURS.edge, 0, 0, w, h))
  rect(layer, COLOURS.border, 1, 1, w - 2, h - 2)
  rect(layer, COLOURS.popup, 2, 2, w - 4, h - 4)

  local function label(content, ly, font, rgb)
    local t = text(layer, font or FONTS.small, ui.AlignMode.TOPLEFT, PAD, ly, w - 2 * PAD - CLOSE - 8, 20)
    set(t, "content", content)
    set(t, "rgb", rgb or COLOURS.accent)
    return t
  end

  label("Profiles", PAD, FONTS.body)
  controls.closeButton(layer, w - CLOSE - 10, 10, deps.close)
  local profileList = controls.dropdown(layer, PAD, 40, w - 2 * PAD, LIST_H, deps.pick, 0)
  profileList.show(list.list(), active)

  local status = label("", h - PAD - 18, FONTS.small, COLOURS.text)
  local function say(message)
    set(status, "content", MESSAGES[message] or "")
  end

  local fieldW = w - 2 * PAD - GAP - BUTTON_W
  local buttonX = PAD + fieldW + GAP

  -- Name and Rename.
  local nameY = 40 + LIST_H + PAD
  local name = controls.inputField(layer, PAD, nameY, fieldW, ROW, profiles.NAME_MAX)
  name.content = list.name(active)
  local function rename()
    if list.rename(active, name.content) then
      deps.switched()
    else
      say("name")
    end
  end
  controls.gameButton(layer, "Rename", buttonX, nameY, BUTTON_W, ROW, rename)
  draw.on(name, "ONCONTENTCHANGED", function(_, reason)
    if reason == ui.InputFieldActionResult.SUBMIT then
      rename()
    end
  end)

  -- New and Delete.
  local actionsY = nameY + ROW + GAP + 4
  local function act(change)
    return function()
      change()
      deps.switched()
    end
  end
  local actions = {
    { "New", act(saved.newProfile) },
    {
      "Delete",
      function()
        if active == profiles.DEFAULT then
          say("default")
          return
        end
        deps.confirm({
          title = "Delete " .. list.name(active) .. "?",
          body = "This profile and its settings are deleted, and Default is used in its place.",
          cancelLabel = "Cancel",
          confirmLabel = "Delete",
          onConfirm = act(function()
            saved.deleteProfile(active)
          end),
        })
      end,
    },
  }
  for i, action in ipairs(actions) do
    controls.gameButton(layer, action[1], PAD + (i - 1) * (BUTTON_W + GAP), actionsY, BUTTON_W, ROW, action[2])
  end
  rect(layer, COLOURS.line, 2, actionsY + ROW + PAD, w - 4, 1)

  -- Export and Import.
  local exportY = actionsY + ROW + 2 * PAD + 22
  label("Share " .. list.name(active), exportY - 20)
  local exported = controls.inputField(layer, PAD, exportY, fieldW, ROW, profilestring.MAX)
  controls.gameButton(layer, "Export", buttonX, exportY, BUTTON_W, ROW, function()
    local shared, reason = list.export(active)
    exported.content = shared or ""
    say(reason or "exported")
  end)
  local importY = exportY + ROW + 30
  label("Import", importY - 20)
  local pasted = controls.inputField(layer, PAD, importY, fieldW, ROW, profilestring.MAX)
  set(pasted, "emptyText", "Paste a profile string")
  controls.gameButton(layer, "Import", buttonX, importY, BUTTON_W, ROW, function()
    local id, reason = saved.importProfile(pasted.content)
    if id == nil then
      say(reason)
      return
    end
    deps.switched()
  end)

  return {
    destroy = function()
      layer:Destroy()
    end,
  }
end

return profilemenu
