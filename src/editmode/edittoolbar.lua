-- Edit mode's toolbar at the top of the window: a snap toggle, the spacing of the grid, Reset positions and Done over a
-- one line hint with the button of the tour, or the anchor pick's prompt with Cancel.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local savedlayout = require("src/settings/savedlayout")

local edittoolbar = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local hitArea = draw.hitArea
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

local W = 780
local H = 44
local TOP = 14
local HINT_H = 22
local HINT = "Drag to move. Click to anchor. Shift click: H J K L nudges or stack bars. Ctrl Shift click: overlaps."
-- The toolbar's box, from the middle of the window's top.
edittoolbar.BOX = { x = -W // 2, y = TOP, w = W, h = H + HINT_H }

-- edit is what src/editmode/editmode shares with its parts. onReset and onDone run by the buttons.
function edittoolbar.create(edit, onReset, onDone)
  local saved = edit.saved
  local layer = draw.new(ui.Layer, edit.root)
  layer:SetSize(W, H + HINT_H)
  layer:SetPos(-W // 2, TOP, 0.5, 0)
  rect(layer, COLOURS.border, 0, 0, W, H)
  hitArea(rect(layer, COLOURS.panel, 1, 1, W - 2, H - 2))

  -- A line of dim small text.
  local function note(align, x, y, w, h, line)
    local t = text(layer, FONTS.small, align, x, y, w, h)
    set(t, "content", line)
    set(t, "rgb", COLOURS.dimText)
    return t
  end

  local hintEdge = rect(layer, COLOURS.border, 0, H - 1, W, HINT_H + 1)
  local hintBg = hitArea(rect(layer, COLOURS.panel, 1, H, W - 2, HINT_H - 1))
  local hint = note(ui.AlignMode.CENTRE, 1, H, W - 2, HINT_H - 1, HINT)
  local tour = controls.button(layer, "Tour", W - 60, H + 1, 54, HINT_H - 3, "edged", function()
    edit.tour.start()
  end)
  local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 14, 1, 80, H - 2)
  set(title, "content", "Edit mode")
  local snapToggle = hitArea(rect(layer, COLOURS.button, 98, 7, 86, 30))
  local snapLabel = text(layer, FONTS.body, ui.AlignMode.CENTRE, 98, 7, 86, 30)
  -- What is there but while picking, with the spacing on a layer of its own so that all of it hides at once.
  local spacing = draw.new(ui.Layer, layer)
  draw.pos(spacing, 196, 1)
  draw.size(spacing, 200, H - 2)
  set(text(spacing, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 34, H - 2), "content", "Grid")
  local limits = savedlayout.GRID
  local stepper
  stepper = controls.stepper(spacing, 36, (H - 2 - controls.H) // 2, limits.min, limits.max, limits.step, function(step)
    saved.setGridStep(step)
    stepper.show(step)
    edit.grid.show()
  end)
  stepper.show(saved.gridStep())
  local shiftHint = note(ui.AlignMode.TOPLEFT, 408, 1, 160, H - 2, "Hold Shift to move freely")
  local prompt = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 14, 1, 380, H - 2)
  local escHint = note(ui.AlignMode.TOPLEFT, 400, 1, 100, H - 2, "Esc cancels")
  local reset = controls.button(layer, "Reset positions", W - 206, 7, 120, 30, false, onReset)
  local done = controls.button(layer, "Done", W - 79, 7, 72, 30, "accent", onDone)
  local cancel = controls.button(layer, "Cancel", W - 91, 7, 84, 30, false, function()
    edit.pick.cancel()
  end)

  -- The snap toggle reads Snap on in light chip colours or Snap off as a plain button, and the grid shows only while
  -- snapping is on.
  local function showSnap()
    local snap = saved.snap()
    set(snapToggle, "rgb", snap and COLOURS.chip or COLOURS.button)
    set(snapLabel, "content", snap and "Snap on" or "Snap off")
    set(snapLabel, "rgb", snap and COLOURS.accentText or COLOURS.text)
    set(snapLabel, "isShadowed", not snap)
    stepper.fade(not snap)
    edit.grid.show()
  end
  draw.on(snapToggle, "ONCLICK", function()
    saved.setSnap(not saved.snap())
    showSnap()
  end)
  showSnap()

  local toolbar = {}

  -- Shows the prompt while picking, and the buttons otherwise.
  function toolbar.show()
    local picking = edit.pick.name ~= nil
    draw.hideAll({
      title,
      snapToggle,
      snapLabel,
      spacing,
      shiftHint,
      reset.bg,
      reset.label,
      done.bg,
      done.label,
      hintEdge,
      hintBg,
      hint,
    }, picking)
    tour.group.set("hidden", picking)
    draw.hideAll({ prompt, escHint, cancel.bg, cancel.label }, not picking)
  end

  function toolbar.prompt(line)
    set(prompt, "content", line)
  end

  function toolbar.destroy()
    draw.destroy(layer)
  end

  return toolbar
end

return edittoolbar
