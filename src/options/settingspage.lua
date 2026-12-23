-- A page of settings of the options window that scroll, under a preview strip of HUD elements over a Dark or Light
-- backdrop: the headings, rows and controls src/options/appearancepage defines its pages with. Every change saves,
-- then redraws the page and the HUD.
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local previewstrip = require("src/options/previewstrip")
local settingsrows = require("src/options/settingsrows")
local style = require("src/settings/style")

local settingspage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

-- The space beside the rows, a heading row's height and a row button's.
settingspage.MARGIN = 16
settingspage.HEADING_H = 40
settingspage.BUTTON_H = 28
local STRIP_H = 168
local ROW_H = 50
local OPTION_H = 28
-- A line of a note row, and the space under its last.
local NOTE_LINE_H = 18
local NOTE_FOOT = 12
-- A check box's side.
local CHECK = 24
local COLUMNS_H = 30
-- A colour row's bar, which opens the src/options/colourpicker popup.
local COLOUR_BAR_W = 240
local COLOUR_BAR_H = 26

-- A src/options/pageset page of settings that scroll, with a preview strip above them unless plain is true. deps: {
-- saved = src/settings/settings, view = src/elements/view, tooltip = view.tooltip, auraInfo(sprite), tracker =
-- src/track/cooldowns tracker, refresh() redrawing the HUD }. define(b) adds the rows through b, the builder below,
-- and the preview's elements on b.preview, and returns drawPreview(look, appearance), run on each redraw, and what to
-- run each server tick while the page shows, if anything. state.scroll is how far the rows are scrolled.
function settingspage.create(page, width, height, deps, state, define, plain)
  local saved = deps.saved
  local redraw
  -- What shows the appearance on each radio group, stepper, check box and colour bar.
  local shown = {}

  -- The page's popups, each { close, isOpen, follow, destroy }, and the colour popup when built.
  local popups = {}
  local colourPopup = nil

  -- Redraws the page and the HUD after a change.
  local function changed()
    redraw()
    deps.refresh()
  end

  -- Saves value to the appearance field, or with unsaved only shows it, and redraws, unless the field already holds it.
  local function choose(field, value, unsaved)
    if saved.setAppearance(field, value, unsaved) then
      changed()
    end
  end

  -- Where the settings start: under the strip and its edge, or at the top of a plain page.
  local viewY = plain and 0 or STRIP_H + 1
  local strip = not plain and previewstrip.create(page, width, STRIP_H)

  -- Rows ------------------------------------------------------------------------------------------------

  local rowW = width - 2 * settingspage.MARGIN - settingsrows.BAR_SPACE
  local rowRight = settingspage.MARGIN + rowW - 12
  local rows = settingsrows.create(page, viewY, width, height - viewY, state, function()
    if colourPopup ~= nil then
      colourPopup.close()
    end
  end)
  local wheel, shows = rows.wheel, rows.shows

  local shade = false

  local function heading(label)
    local row = rows.add(settingspage.HEADING_H)
    local t = text(
      row.layer,
      FONTS.smallSeconds,
      ui.AlignMode.TOPLEFT,
      settingspage.MARGIN,
      14,
      rowW,
      settingspage.HEADING_H - 14
    )
    set(t, "content", label)
    set(t, "rgb", COLOURS.accent)
    shade = false
    return row
  end

  -- A settings row with its label, whose background takes the wheel.
  local function settingRow(label)
    local row = rows.add(ROW_H)
    wheel(hitArea(rect(row.layer, shade and COLOURS.rowAlt or COLOURS.row, settingspage.MARGIN, 0, rowW, ROW_H)))
    set(text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, settingspage.MARGIN + 16, 0, 200, ROW_H), "content", label)
    shade = not shade
    return row
  end

  -- A settings row with text at its right, which the function returned sets.
  local function statusRow(label)
    local w = 300
    local t = text(settingRow(label).layer, FONTS.body, ui.AlignMode.BOTTOMRIGHT, rowRight - w, 0, w, ROW_H)
    return function(content)
      set(t, "content", content)
    end
  end

  -- A row of lines of small text that goes with the row over it. Returns it.
  local function noteRow(lines)
    local h = #lines * NOTE_LINE_H + NOTE_FOOT
    local row = rows.add(h)
    local rgb = shade and COLOURS.row or COLOURS.rowAlt
    wheel(hitArea(rect(row.layer, rgb, settingspage.MARGIN, 0, rowW, h)))
    for i, line in ipairs(lines) do
      local x, y = settingspage.MARGIN + 16, (i - 1) * NOTE_LINE_H
      set(text(row.layer, FONTS.small, ui.AlignMode.TOPLEFT, x, y, rowW - 32, NOTE_LINE_H), "content", line)
    end
    return row
  end

  -- A settings row with a radio group at its right, each choice optionW wide, choosing the appearance field from
  -- choices, { { id, label } }.
  local function choiceSetting(label, choices, field, optionW)
    local w, y = #choices * optionW, (ROW_H - OPTION_H) // 2
    local radio = controls.radio(settingRow(label).layer, rowRight - w, y, w, OPTION_H, choices, #choices, function(id)
      choose(field, id)
    end)
    wheel(radio.group)
    shown[#shown + 1] = function(appearance)
      radio.show(appearance[field])
    end
  end

  -- A controls.stepper at x on row, from low to high in steps of step: value(appearance) gives the number shown and
  -- save(n) takes a new one. Returns its fade(faded), which dims the stepper while the setting has no effect.
  local function stepperOn(row, x, low, high, step, value, save)
    local s = controls.stepper(row.layer, x, (ROW_H - OPTION_H) // 2, low, high, step, save)
    wheel(s.buttons[1])
    wheel(s.buttons[2])
    wheel(s.field)
    row.fields[#row.fields + 1] = { y = s.fieldY, h = s.fieldH, clip = s.clip }
    shown[#shown + 1] = function(appearance)
      s.show(value(appearance))
    end
    return s.fade
  end

  -- A check box centred in w at x on row, ticked while the boolean appearance field is true. Returns its
  -- fade(faded).
  local function checkSettingOn(row, x, w, field)
    local box = controls.check(row.layer, x + (w - CHECK) // 2, (ROW_H - CHECK) // 2, CHECK, function(ticked)
      choose(field, ticked)
    end)
    wheel(box.check)
    shown[#shown + 1] = function(appearance)
      box.show(appearance[field] == true)
    end
    return box.fade
  end

  -- A settings row with a check box at its right for the boolean appearance field. Returns its fade(faded).
  local function checkSetting(label, field)
    return checkSettingOn(settingRow(label), rowRight - CHECK, CHECK, field)
  end

  -- A dark button w wide at row's right end, y down it, or centred down a settingRow when nil, whose click lands only
  -- where it shows. Returns the controls.button.
  local function rowButton(row, label, w, onClick, y)
    y = y or (ROW_H - settingspage.BUTTON_H) // 2
    local button = controls.button(row.layer, label, rowRight - w, y, w, settingspage.BUTTON_H, "dark", function(_, cy)
      if shows(row, y + cy) then
        onClick()
      end
    end)
    wheel(button.bg)
    return button
  end

  -- A row of column labels, each { label, x, w } centred over its column, under the first, which sits left.
  local function columns(heads)
    local row = rows.add(COLUMNS_H)
    for i, head in ipairs(heads) do
      local align = i == 1 and ui.AlignMode.TOPLEFT or ui.AlignMode.CENTRE
      local t = text(row.layer, FONTS.small, align, head[2], 0, head[3], COLUMNS_H)
      set(t, "content", head[1])
      set(t, "rgb", COLOURS.mutedText)
    end
  end

  -- A settings row with a stepper at its right for the appearance field, from low to high in steps of step or 1.
  -- Returns its fade(faded).
  local function stepperSetting(label, field, low, high, step)
    local function value(appearance)
      return appearance[field]
    end
    return stepperOn(settingRow(label), rowRight - controls.STEPPER_W, low, high, step or 1, value, function(n)
      choose(field, n)
    end)
  end

  -- The field whose colour popup is open.
  local openField = nil

  -- Builds the page's colour popup unless it is built.
  local function buildColourPopup()
    if colourPopup == nil then
      colourPopup = colourpicker.create(page, width, height, saved, function()
        openField = nil
        redraw()
      end)
      popups[#popups + 1] = colourPopup
    end
  end

  -- A colour row choosing field from choices, each { id, label }, or a hex number: a bar in the colour with its
  -- name, or its hex, that opens the colour popup under it, or beside it near the page's foot, with a white
  -- ring while open. rgbOf(value) is the colour of a choice's id or a saved value.
  local function colourRow(label, field, choices, rgbOf)
    local row = settingRow(label)
    local barX = rowRight - COLOUR_BAR_W
    local barY = (ROW_H - COLOUR_BAR_H) // 2
    local canvas = draw.new(ui.Canvas, row.layer)
    draw.pos(canvas, barX - 2, barY - 2)
    draw.size(canvas, COLOUR_BAR_W + 4, COLOUR_BAR_H + 4)
    local hit = hitArea(rect(row.layer, COLOURS.border, barX, barY, COLOUR_BAR_W, COLOUR_BAR_H))
    set(hit, "alpha", 0)
    wheel(hit)
    local setting = {
      choices = choices,
      rgbOf = rgbOf,
      get = function()
        return saved.appearance()[field]
      end,
      set = function(value, unsaved)
        choose(field, value, unsaved)
      end,
    }
    on(hit, "ONCLICK", function(_, _, y)
      if not shows(row, barY + y) then
        return
      end
      local top = rows.top(row) + barY
      colourPopup.openBeside(rowRight, top, top + COLOUR_BAR_H, setting, barX)
      openField = field
      redraw()
    end)
    -- The value, colour and ring last drawn, so a redraw that changes none of them writes nothing.
    local drawn = nil
    shown[#shown + 1] = function(appearance)
      local value = appearance[field]
      local rgb = rgbOf(value)
      local ring = openField == field
      local key = tostring(value) .. ":" .. rgb .. ":" .. tostring(ring)
      if key == drawn then
        return
      end
      drawn = key
      local name = form.colourName(setting, value)
      canvas:Clear()
      canvas:AddRectangle(0, 0, COLOUR_BAR_W + 4, COLOUR_BAR_H + 4, draw.opaque(COLOURS.border))
      local edge = ring and COLOURS.ring or COLOURS.mutedText
      canvas:AddRectangle(1, 1, COLOUR_BAR_W + 2, COLOUR_BAR_H + 2, draw.opaque(edge))
      local inset = ring and 3 or 2
      local w, h = COLOUR_BAR_W + 4 - 2 * inset, COLOUR_BAR_H + 4 - 2 * inset
      draw.addSwatch(canvas, inset, inset, w, h, rgb)
      draw.addEdgedText(canvas, 2, 2, COLOUR_BAR_W, COLOUR_BAR_H, name, FONTS.small, 0xffffff, COLOURS.border)
    end
    buildColourPopup()
  end

  local drawPreview, tick = define({
    layer = page,
    preview = strip and strip.layer,
    rowRight = rowRight,
    heading = heading,
    settingRow = settingRow,
    statusRow = statusRow,
    noteRow = noteRow,
    choiceSetting = choiceSetting,
    checkSetting = checkSetting,
    stepperSetting = stepperSetting,
    checkSettingOn = checkSettingOn,
    stepperOn = stepperOn,
    columns = columns,
    colour = colourRow,
    button = rowButton,
    choose = choose,
    top = rows.top,
    hideRow = function(row, hidden)
      row.hidden = hidden
      rows.layout()
    end,
    popup = function(p)
      popups[#popups + 1] = p
    end,
    changed = changed,
  })

  rows.finish()

  function redraw()
    local appearance = saved.appearance()
    local look = style.look(appearance, deps.tracker.style())
    drawPreview(look, appearance)
    for _, show in ipairs(shown) do
      show(appearance)
    end
    if colourPopup ~= nil then
      colourPopup.redraw()
    end
  end

  return {
    open = function()
      redraw()
      if strip then
        strip.show()
      end
      rows.scrollTo(state.scroll)
    end,
    follow = function()
      rows.follow()
      for _, p in ipairs(popups) do
        p.follow()
      end
    end,
    restyle = redraw,
    tick = tick,
    close = rows.cancel,
    destroy = function()
      rows.destroy()
      for _, p in ipairs(popups) do
        p.destroy()
      end
    end,
    closePopups = function()
      for _, p in ipairs(popups) do
        p.close()
      end
    end,
    popupOpen = function()
      for _, p in ipairs(popups) do
        if p.isOpen() then
          return true
        end
      end
      return false
    end,
  }
end

return settingspage
