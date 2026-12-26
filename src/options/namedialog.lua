-- The dialog that names a bar or a group of profiles.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local panel = require("src/ui/panel")

local namedialog = {}

local PAD, REASON_H = panel.PAD, 20
local WIDTH = grid.COLUMN_W + 2 * PAD
local BUTTON_Y = PAD + controls.H + REASON_H
local HEIGHT = BUTTON_Y + controls.H + PAD

-- The dialog, on parent, a layer over the window whose size is room. Returns { open(title, name, max, save, other),
-- isOpen(), close(), frame() }: open shows name in a field of up to max characters, and save(typed) keeps what is
-- typed, or returns why it cannot. other, optional, is { label, about, press } for one more button, about being a line
-- on what it does.
function namedialog.create(parent, room)
  -- What is typed, nil while closed, and whether Enter was pressed on it.
  local typed, entered = nil, false
  local save, reason = nil, nil
  local box = panel.create(parent, room, function()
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

  function dialog.open(title, name, max, saving, other)
    box.close()
    local layer = box.open(title, WIDTH, HEIGHT)
    typed, save = name, saving
    local field = controls.inputField(layer, PAD, PAD, WIDTH - 2 * PAD, controls.H, max)
    draw.set(field, "content", name)
    controls.onEdit(field, function(_, result, contents)
      if typed == nil then
        return
      end
      typed = contents
      entered = result == ui.InputFieldActionResult.SUBMIT
    end)
    reason = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, PAD, PAD + controls.H, WIDTH, REASON_H)
    draw.set(reason, "rgb", draw.WINDOW.accent)
    local buttons = { { label = "Save", press = keep }, { label = "Cancel", press = box.close } }
    if other ~= nil then
      draw.set(reason, "content", other.about)
      buttons[3] = {
        label = other.label,
        press = function()
          box.close()
          other.press()
        end,
      }
    end
    controls.buttonLine(layer, WIDTH - PAD, BUTTON_Y, buttons)
  end

  -- Runs every frame. Enter saves here, once the field it was pressed in is done with it.
  function dialog.frame()
    if entered then
      entered = false
      keep()
    end
  end

  return dialog
end

return namedialog
