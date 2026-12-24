-- The dialog that names a bar or a profile.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local panel = require("src/ui/panel")

local namedialog = {}

local WIDTH, PAD, GAP, FIELD_H, REASON_H = 300, 10, 6, 28, 20
local BUTTON_W, BUTTON_H = 84, 26
local BUTTON_Y = PAD + FIELD_H + REASON_H
local HEIGHT = BUTTON_Y + BUTTON_H + PAD

-- The dialog, on parent, which spans the window. Returns { open(title, name, max, save), isOpen(), close(), follow() }:
-- open shows name in a field of up to max characters, and save(typed) keeps what is typed, or returns why it cannot.
function namedialog.create(parent)
  -- What is typed, nil while closed, and whether Enter was pressed on it.
  local typed, entered = nil, false
  local save, reason = nil, nil
  local box = panel.create(parent, function()
    typed, entered = nil, false
  end)
  local dialog = { isOpen = box.isOpen, close = box.close }

  local function keep()
    local why = save(typed)
    if why == nil then
      box.close()
    else
      draw.set(reason, "content", why)
    end
  end

  function dialog.open(title, name, max, saving)
    box.close()
    local layer = box.open(title, WIDTH, HEIGHT)
    typed, save = name, saving
    local field = controls.inputField(layer, PAD, PAD, WIDTH - 2 * PAD, FIELD_H, max)
    draw.set(field, "content", name)
    controls.onEdit(field, function(_, result, contents)
      if typed == nil then
        return
      end
      typed = contents
      entered = result == ui.InputFieldActionResult.SUBMIT
    end)
    reason = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, PAD, PAD + FIELD_H, WIDTH, REASON_H)
    draw.set(reason, "rgb", draw.WINDOW.accent)
    local x = WIDTH - PAD - BUTTON_W
    controls.button(layer, "Save", x, BUTTON_Y, BUTTON_W, BUTTON_H, "dark", keep)
    controls.button(layer, "Cancel", x - GAP - BUTTON_W, BUTTON_Y, BUTTON_W, BUTTON_H, "dark", box.close)
  end

  -- Runs every frame. Enter saves here, once the field it was pressed in is done with it.
  function dialog.follow()
    if entered then
      entered = false
      keep()
    end
  end

  return dialog
end

return namedialog
