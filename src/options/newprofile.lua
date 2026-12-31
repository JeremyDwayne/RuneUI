-- The dialog that starts a profile: with nothing on, from a copy of the one in use or from a preset, each with what it
-- holds beside it. The name follows what is picked until one is typed.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local panel = require("src/ui/panel")
local profiles = require("src/settings/profiles")
local radiorow = require("src/ui/radiorow")
local templates = require("src/settings/templates")
local textfit = require("src/lib/textfit")
local util = require("src/lib/util")

local newprofile = {}

local PAD, H = panel.PAD, controls.H
local WIDTH, ROW_H, ROW_STEP = 700, 30, 34
-- Where the note on a row starts, and how tall it is under the rows, in a window too narrow for one on each.
local NOTE_X, NOTE_H = 182, 36
local LABEL_W, FIELD_W = 52, 220

-- What a profile can start from, in order, for list, a src/settings/profiles: each { label, about, name, template },
-- name being what it is called unless the player types another, and template nil for the copy.
local function startsOf(list)
  local used = list.name(list.active())
  local copied = list.free(util.copyTitle(used, profiles.NAME_MAX))
  local starts = { { label = "Copy of " .. used, about = "The profile in use, as it is now", name = copied } }
  for _, template in ipairs(templates.LIST) do
    local start =
      { label = template.name, about = template.about, name = list.free(template.name), template = template }
    table.insert(starts, template == templates.BLANK and 1 or #starts + 1, start)
  end
  return starts
end

-- The dialog for saved, src/settings/settings, on parent, a layer over the window whose size is room. started() runs
-- once a profile was made and put in use. Returns { open(), isOpen(), close(), frame() }.
function newprofile.create(parent, room, saved, started)
  -- What is picked and typed, nil for neither, whether Enter was pressed on the name, and the profile in use when the
  -- dialog opened.
  local picked, typed, entered, used = nil, nil, false, nil
  local box = panel.create(parent, room, function()
    picked, typed, entered = nil, nil, false
  end)
  local dialog = { isOpen = box.isOpen, close = box.close }

  local function make()
    local template, name = picked.template, util.title(typed, profiles.NAME_MAX) or picked.name
    box.close()
    saved.newProfile(template, name)
    started()
  end

  function dialog.open()
    box.close()
    used = saved.profiles().active()
    local starts, narrow = startsOf(saved.profiles()), room.w < WIDTH
    local w = math.min(WIDTH, room.w - 2 * PAD)
    local rowW, noteY = w - 2 * PAD, PAD + #starts * ROW_STEP
    local nameY = noteY + (narrow and NOTE_H or PAD)
    local buttonY = nameY + (narrow and H + PAD or 0)
    local layer = box.open("New profile", w, buttonY + H + PAD)
    local shows, note, field = {}, nil, nil

    local function pick(start)
      picked = start
      for i, show in ipairs(shows) do
        show(starts[i] == start)
      end
      if note ~= nil then
        draw.set(note, "content", start.about)
      end
      if typed == nil then
        draw.set(field, "content", start.name)
      end
    end

    for i, start in ipairs(starts) do
      local at = { x = PAD, y = PAD + (i - 1) * ROW_STEP, w = rowW, h = ROW_H }
      local nameW = (narrow and rowW or NOTE_X) - radiorow.NAME_X - PAD
      local label = textfit.windowCut(start.label, nameW, draw.POINTS.body)
      shows[i] = radiorow.create(layer, at, label, function()
        pick(start)
      end, not narrow and start.about or nil, NOTE_X)
    end
    if narrow then
      note = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, PAD, noteY, rowW, NOTE_H)
      draw.set(note, "rgb", draw.WINDOW.mutedText)
    end
    local label = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, PAD, nameY, LABEL_W, H)
    draw.set(label, "content", "Name")
    draw.set(label, "rgb", draw.WINDOW.accent)
    field = controls.inputField(layer, PAD + LABEL_W, nameY, FIELD_W, H, profiles.NAME_MAX)
    controls.onEdit(field, function(_, reason, contents)
      if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
        typed = contents ~= "" and contents or nil
      end
      entered = reason == ui.InputFieldActionResult.SUBMIT
    end)
    controls.buttonLine(layer, w - PAD, buttonY, {
      { label = "Create", press = make },
      { label = "Cancel", press = box.close },
    })
    pick(starts[1])
  end

  -- Runs every frame. Another character's profile put in use closes the dialog, as what it would copy is not that one.
  -- Enter makes the profile here, once the field it was pressed in is done with it.
  function dialog.frame()
    if picked ~= nil and used ~= saved.profiles().active() then
      box.close()
    elseif entered then
      make()
    end
  end

  return dialog
end

return newprofile
