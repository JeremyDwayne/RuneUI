-- The dialog Reset defaults opens: a row for each src/settings/resetmodules module saying what it covers, with a tick
-- that starts on, buttons that tick or untick every one, and a button for each src/settings/templates template the
-- ticked modules can go back to.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local popupwindow = require("src/ui/popupwindow")
local resetmodules = require("src/settings/resetmodules")
local templates = require("src/settings/templates")

local resetwindow = {}

local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local W = 600
local PAD = 12
local GAP = 8
local TOP_H = 26
local TOP_W = 104
-- Where a row says what its module covers, and the space its tick takes at the right.
local COVERS_X = 164
local TICK_W = 36
local BUTTON_H = 28
local BUTTON_W = 92
local CANCEL_W = 80
-- The width of the words before the templates' buttons.
local RESET_TO_W = 72
local ROWS_Y = PAD + TOP_H + GAP
local BUTTONS_Y = ROWS_Y + #resetmodules.LIST * controls.TICK_ROW_H + GAP + 2
local H = popupwindow.TITLE_H + BUTTONS_Y + BUTTON_H + PAD + popupwindow.BORDER

-- Opens the dialog on parent. options: { title, cancelLabel, onPick(template, chosen), onCancel }. A template's button
-- runs onPick with chosen, { [module id] = true } for each one ticked, and does nothing with none ticked. The cancel
-- button or the X runs onCancel. Returns { destroy, follow, cancel }, as src/ui/popupwindow's confirm does.
function resetwindow.open(parent, options)
  options.body = "Ticked modules are reset."
  local win, w, _, destroy = popupwindow.dialog(parent, options, W, H, TOP_H + 2 * PAD, ui.AlignMode.TOPLEFT)
  local content, right = win.content, w - PAD
  local chosen, checks, buttons = {}, {}, {}

  -- Fades the templates' buttons while no module is ticked.
  local function showButtons()
    for _, button in ipairs(buttons) do
      draw.set(button, "alpha", next(chosen) == nil and controls.FADED or 1)
    end
  end
  local function tick(id, on)
    chosen[id] = on or nil
    showButtons()
  end
  local function tickAll(on)
    for i, module in ipairs(resetmodules.LIST) do
      checks[i].show(on)
      tick(module.id, on)
    end
  end

  local deselectX = right - TOP_W
  controls.button(content, "Select all", deselectX - GAP - TOP_W, PAD, TOP_W, TOP_H, "dark", function()
    tickAll(true)
  end)
  controls.button(content, "Deselect all", deselectX, PAD, TOP_W, TOP_H, "dark", function()
    tickAll(false)
  end)

  local rows = draw.new(ui.Layer, content)
  draw.pos(rows, PAD, ROWS_Y)
  draw.size(rows, w - 2 * PAD, #resetmodules.LIST * controls.TICK_ROW_H)
  for i, module in ipairs(resetmodules.LIST) do
    local y = (i - 1) * controls.TICK_ROW_H
    checks[i] = controls.tickRow(rows, module.label, y, w - 2 * PAD, function(ticked)
      tick(module.id, ticked)
    end)
    local coversW = w - 2 * PAD - COVERS_X - TICK_W
    local covers = draw.windowText(rows, FONTS.small, ui.AlignMode.TOPLEFT, COVERS_X, y, coversW, controls.TICK_ROW_H)
    draw.set(covers, "content", module.covers)
    draw.set(covers, "rgb", COLOURS.mutedText)
  end

  local label = draw.windowText(content, FONTS.body, ui.AlignMode.TOPLEFT, PAD, BUTTONS_Y, RESET_TO_W, BUTTON_H)
  draw.set(label, "content", "Reset to")
  draw.set(label, "rgb", COLOURS.accent)
  for i, template in ipairs(templates.LIST) do
    local x = PAD + RESET_TO_W + (i - 1) * (BUTTON_W + GAP)
    buttons[i] = controls.gameButton(content, template.name, x, BUTTONS_Y, BUTTON_W, BUTTON_H, function()
      if next(chosen) ~= nil then
        destroy()
        options.onPick(template, chosen)
      end
    end)
  end
  controls.gameButton(content, options.cancelLabel, right - CANCEL_W, BUTTONS_Y, CANCEL_W, BUTTON_H, win.close)
  tickAll(true)
  return { follow = win.follow, cancel = win.cancel, destroy = destroy }
end

return resetwindow
