-- The options window's Bars page: the list of resource bars, each with a tick box that turns it on or off, beside a
-- preview of them all and the chosen bar's look, when it shows and when its colour changes.
local bardefs = require("src/bardefs")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local frames = require("src/frames")
local ruleform = require("src/ruleform")
local savedbars = require("src/savedbars")
local showrules = require("src/showrules")
local style = require("src/style")
local util = require("src/util")

local barspage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_W = 190
local LIST_Y = 8
local LIST_ROW = 44
local LIST_CHECK = 20
local DETAIL_X = LIST_W + 14
local PREVIEW_Y = 10
local PREVIEW_H = 158
local PREVIEW_FILL = 0x3c4a40
local PREVIEW_GAP = 3
-- The white ring round the chosen bar in the preview: its distance from the bar and its thickness.
local RING_GAP = 2
local RING = 2
local HEAD_Y = PREVIEW_Y + PREVIEW_H + 4
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 34
local COLUMN_GAP = 14
local BUTTON_H = 28
local PAD = 14
local POPUP_GAP = 4

-- The shows a resource bar offers: its tick box stands for Never.
local SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    SHOWS[#SHOWS + 1] = show
  end
end
local FONT_CHOICES = { { id = "hud", label = "Match HUD" }, table.unpack(style.FAMILIES) }
local TEXTS = {
  fill = { { id = "none", label = "None" }, { id = "shown", label = "Percent" } },
  stacks = { { id = "none", label = "None" }, { id = "shown", label = "Number" } },
}

-- style.BAR_COLOURS with Default reading as the colour it stands for, in place of a fixed one of that name.
local function coloursFrom(label)
  local choices = { { id = "default", label = label } }
  for _, choice in ipairs(style.BAR_COLOURS) do
    if choice.id ~= "default" and choice.label ~= label then
      choices[#choices + 1] = choice
    end
  end
  return choices
end
-- Each colour setting's choices, and what Default means when it is not the bar's own colour.
local COLOUR_FIELDS = {
  colour = { choices = style.BAR_COLOURS },
  goldColour = { choices = coloursFrom("Gold"), rgb = bardefs.GOLD },
  changeColour = { choices = coloursFrom("White"), rgb = bardefs.CHANGED },
}

-- What the preview draws: adrenaline at 82%, 3 souls, 8 necrosis, 2 Bloodlust, a familiar short of full, 1.1 s of a
-- global cooldown gone and a channel two ticks from its end.
local SAMPLE = {
  adrenaline = 820,
  lantern = true,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 3,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8,
    COMBATV2_BUFF_MELEE_BLOODLUST_STACKS = 2,
  },
  familiar = { life = 73, lifeMax = 100, points = 24 },
}
local SAMPLE_GLOBAL = { left = 0.7, length = 1.8 }
local SAMPLE_CAST = {
  start = 1,
  name = "Finger of Death",
  icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH,
  style = "necromancy",
  duration = 3.6,
  ticksLeft = 2,
  hits = { 0, 1.2, 2.4 },
}

-- The line under a bar's name in the list.
local function note(def, bar)
  if not bar.on then
    return "Off"
  end
  return showrules.summary(bar.rule) or def.needs or def.kind == "stacks" and "Any style" or "Always"
end

-- page: the options window's page layer, width by height. deps: { saved = src/settings, tracker = src/cooldowns
-- tracker, view = src/view, refresh() redrawing the HUD, edit() entering edit mode }. Returns { open, closePopups,
-- popupOpen, follow, cancel, destroy }: open redraws the page from settings, follow runs every frame to move a held
-- press on the colour popup, cancel ends one, and destroy frees what the popup holds outside the page. The chosen
-- bar's settings build the first time a bar of its kind is chosen.
function barspage.create(page, width, height, deps)
  local saved = deps.saved
  local detailW = width - DETAIL_X - 14
  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  local selected = "resource"
  local redraw, popup

  local function chosen()
    return saved.bars()[selected]
  end

  local function changed()
    redraw()
    deps.refresh()
  end

  -- Saves one of the chosen bar's settings.
  local function setting(field)
    return function(value)
      saved.setBar(selected, field, value)
      changed()
    end
  end

  -- Bars ------------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local listRows = {}
  for i, def in ipairs(bardefs.BARS) do
    local y = LIST_Y + (i - 1) * LIST_ROW
    local r = {
      def = def,
      hit = hitArea(rect(page, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(page, FONTS.body, ui.AlignMode.TOPLEFT, 12, y + 5, LIST_W - 52, 20),
      note = text(page, FONTS.small, ui.AlignMode.TOPLEFT, 12, y + 24, LIST_W - 52, 14),
    }
    set(r.title, "content", def.label)
    on(r.hit, "ONCLICK", function()
      popup.close()
      selected = def.name
      redraw()
    end)
    r.check = controls.check(
      page,
      LIST_W - 12 - LIST_CHECK,
      y + (LIST_ROW - LIST_CHECK) // 2,
      LIST_CHECK,
      function(ticked)
        saved.setBar(def.name, "on", ticked)
        changed()
      end
    )
    listRows[i] = r
  end

  -- Preview ---------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stageW, stageH = detailW - 2, PREVIEW_H - 2
  local stage = draw.new(ui.Layer, page)
  draw.pos(stage, DETAIL_X + 1, PREVIEW_Y + 1)
  draw.size(stage, stageW, stageH)
  rect(stage, PREVIEW_FILL, 0, 0, stageW, stageH)
  local preview = deps.view.resourceBars(stage)
  preview.globalbar.setGlobal(0, SAMPLE_GLOBAL.length, SAMPLE_GLOBAL.length)
  preview.castbar.update(SAMPLE_CAST)
  local ring = {}
  for i = 1, 4 do
    ring[i] = rect(stage, COLOURS.ring, 0, 0, RING, RING)
  end

  local function placeRing(x, y, w, h)
    local out = RING_GAP + RING
    x, y, w, h = x - out, y - out, w + 2 * out, h + 2 * out
    for i, box in ipairs({
      { x, y, w, RING },
      { x, y + h - RING, w, RING },
      { x, y, RING, h },
      { x + w - RING, y, RING, h },
    }) do
      draw.pos(ring[i], box[1], box[2])
      draw.size(ring[i], box[3], box[4])
    end
  end

  -- Stacks the bars that are on, and the chosen one, in the middle of the preview. A stack too tall for it scrolls to
  -- the chosen bar.
  local function showPreview()
    local bars = saved.bars()
    local models = frames.resources(SAMPLE, saved.markers())
    deps.view.setLook(preview, style.look(saved.appearance(), deps.tracker.style(), bars))
    local tall = -PREVIEW_GAP
    local chosenY = 0
    for _, def in ipairs(bardefs.BARS) do
      local element = preview[def.name]
      if bars[def.name].on or def.name == selected then
        element.show(models[def.name])
        if def.name == selected then
          chosenY = tall + PREVIEW_GAP
        end
        tall = tall + PREVIEW_GAP + element.bounds.h
      else
        element.conceal(false)
      end
    end
    preview.globalbar.step(SAMPLE_GLOBAL.length - SAMPLE_GLOBAL.left)
    local y = (stageH - tall) // 2
    if tall > stageH - 12 then
      y = math.max(stageH - 6 - tall, math.min(6, stageH // 2 - chosenY))
    end
    for _, def in ipairs(bardefs.BARS) do
      local element = preview[def.name]
      local b = element.bounds
      if b.h > 0 then
        local x = (stageW - b.w) // 2
        draw.pos(element.layer, x, y)
        if def.name == selected then
          placeRing(x, y, b.w, b.h)
        end
        y = y + b.h + PREVIEW_GAP
      end
    end
  end

  -- Settings --------------------------------------------------------------------------------------------

  -- The colour setting whose popup is open.
  local openField = nil

  local function rgbOf(field, value)
    local def = bardefs.BY_NAME[selected]
    local default = COLOUR_FIELDS[field].rgb or def.rgb
    return style.colourRgb(value, default, style.STYLE_COLOURS[deps.tracker.style()] or default)
  end

  -- A colour setting's box at the right end of the row w wide at x, y: a swatch and the colour's name, opening the
  -- colour popup. Returns { show(value) }.
  local function swatch(parent, x, y, w, field)
    local boxW = ruleform.DROPDOWN_W
    local left, top = x + w - PAD - boxW, y + (ROW_H - BUTTON_H) // 2
    local edge = hitArea(rect(parent, COLOURS.bronze, left, top, boxW, BUTTON_H))
    rect(parent, COLOURS.border, left + 1, top + 1, boxW - 2, BUTTON_H - 2)
    rect(parent, COLOURS.text, left + 8, top + 6, 46, BUTTON_H - 12)
    local fill = rect(parent, COLOURS.border, left + 9, top + 7, 44, BUTTON_H - 14)
    local name = text(parent, FONTS.body, ui.AlignMode.TOPLEFT, left + 62, top, boxW - 66, BUTTON_H)
    local choices = COLOUR_FIELDS[field].choices
    on(edge, "ONCLICK", function()
      local h = colourpicker.layout(#choices).h
      local popupY = top + BUTTON_H + POPUP_GAP
      if popupY + h > height then
        popupY = math.max(0, top - POPUP_GAP - h)
      end
      popup.open(left + boxW - colourpicker.W, popupY, {
        choices = choices,
        rgbOf = function(value)
          return rgbOf(field, value)
        end,
        value = function()
          return chosen()[field]
        end,
        preview = function(value)
          saved.previewBar(selected, field, value)
          changed()
        end,
        commit = function(value)
          if type(value) == "number" then
            saved.addRecentColour(value)
          end
          setting(field)(value)
        end,
        recent = saved.recentColours,
      })
      openField = field
      redraw()
    end)
    return {
      show = function(value)
        local choice = type(value) == "string" and style.find(choices, value)
        set(fill, "rgb", rgbOf(field, value))
        set(name, "content", choice and choice.label or style.formatHex(value))
        set(edge, "rgb", openField == field and COLOURS.ring or COLOURS.bronze)
      end,
    }
  end

  -- The settings of every bar of def's kind on a layer of their own. Returns { layer, show(bar) }.
  local function buildPane(def)
    local kind = def.kind
    local layer = draw.new(ui.Layer, page)
    draw.size(layer, width, height)
    local shows = {}
    -- The left column's dropdowns, built last from the lowest up, so each opens over what is under it.
    local dropdowns = {}
    local count = 0

    local function heading(label, x, y)
      set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, x, y, columnW, HEAD_H), "content", label)
    end

    local function leftRow(label)
      count = count + 1
      local y = ROWS_Y + (count - 1) * ROW_H
      ruleform.row(layer, count, DETAIL_X, y, columnW, ROW_H, label)
      return y
    end

    local function stepperAt(x, y, limits, save)
      local left = x + columnW - PAD - controls.STEPPER_W
      return controls.stepper(layer, left, y + (ROW_H - BUTTON_H) // 2, limits.min, limits.max, 1, save)
    end

    -- A stepper row for field that follows something else while followed(bar), showing value(bar), and stops following
    -- it when stepped.
    local function followingStepper(label, field, limits, followed, value, unfollow)
      local stepper = stepperAt(DETAIL_X, leftRow(label), limits, function(n)
        unfollow()
        setting(field)(n)
      end)
      shows[#shows + 1] = function(bar)
        stepper.show(value(bar))
        stepper.fade(followed(bar))
      end
    end

    local function checkRow(label, ticked, save)
      local check = ruleform.check(layer, DETAIL_X, leftRow(label), columnW, ROW_H, save)
      shows[#shows + 1] = function(bar)
        check.show(ticked(bar))
      end
    end

    local function dropdownRow(label, choices, value, save)
      local y = leftRow(label)
      dropdowns[#dropdowns + 1] = function()
        local dropdown = ruleform.dropdown(layer, DETAIL_X, y, columnW, ROW_H, choices, save)
        shows[#shows + 1] = function(bar)
          dropdown.show(value(bar))
        end
      end
    end

    local function fieldRow(label, field, choices)
      dropdownRow(label, choices, function(bar)
        return bar[field]
      end, setting(field))
    end

    local function colourAt(x, y, field)
      local box = swatch(layer, x, y, columnW, field)
      shows[#shows + 1] = function(bar)
        box.show(bar[field])
      end
    end

    local function never()
      return false
    end

    heading("Look", DETAIL_X, HEAD_Y)
    local matches = def.name ~= "resource"
    if matches then
      checkRow("Match adrenaline width", function(bar)
        return bar.match
      end, setting("match"))
    end
    followingStepper("Width", "width", bardefs.WIDTH, function(bar)
      return bar.match == true
    end, function(bar)
      return bar.match and saved.bars().resource.width or bar.width
    end, function()
      if matches then
        saved.setBar(selected, "match", false)
      end
    end)
    followingStepper("Height", "height", bardefs.HEIGHTS[kind], never, function(bar)
      return bar.height
    end, never)
    if kind == "stacks" then
      fieldRow("Shape", "shape", bardefs.SHAPES)
    end
    colourAt(DETAIL_X, leftRow("Colour"), "colour")
    if kind == "stacks" then
      colourAt(DETAIL_X, leftRow("Full cast colour"), "goldColour")
    elseif kind ~= "global" then
      fieldRow("Shading", "texture", savedbars.TEXTURES)
    end
    if TEXTS[kind] ~= nil then
      dropdownRow(kind == "stacks" and "Count" or "Text", TEXTS[kind], function(bar)
        return bar.text and "shown" or "none"
      end, function(choice)
        setting("text")(choice == "shown")
      end)
    end
    if kind == "cast" then
      fieldRow("Font", "font", FONT_CHOICES)
    end
    if def.role ~= nil then
      local function hudSize()
        local size = style.ROLES[def.role] + saved.appearance().textStep
        return util.whole(clamp(size, savedbars.TEXT_SIZE.min, savedbars.TEXT_SIZE.max))
      end
      checkRow("Match HUD text size", function(bar)
        return bar.textSize == "hud"
      end, function(ticked)
        setting("textSize")(ticked and "hud" or hudSize())
      end)
      followingStepper("Text size", "textSize", savedbars.TEXT_SIZE, function(bar)
        return bar.textSize == "hud"
      end, function(bar)
        return bar.textSize == "hud" and hudSize() or bar.textSize
      end, never)
    end
    if def.name == "resource" then
      for _, marker in ipairs({ { "threshold", "Threshold marker" }, { "ultimate", "Ultimate marker" } }) do
        local stepper = stepperAt(DETAIL_X, leftRow(marker[2]), { min = 0, max = 100 }, function(n)
          saved.setMarker(marker[1], n)
          changed()
        end)
        shows[#shows + 1] = function()
          stepper.show(saved.markers()[marker[1]])
        end
      end
    end
    for i = #dropdowns, 1, -1 do
      dropdowns[i]()
    end
    local buttonsY = ROWS_Y + count * ROW_H + 10
    controls.button(layer, "Move in edit mode", DETAIL_X, buttonsY, 150, BUTTON_H, "dark", deps.edit)
    controls.button(layer, "Reset this bar", DETAIL_X + 160, buttonsY, 120, BUTTON_H, "dark", function()
      popup.close()
      saved.resetBar(selected)
      if selected == "resource" then
        saved.resetMarkers()
      end
      changed()
    end)

    heading("When to show", rightX, HEAD_Y)
    local y = ROWS_Y + ruleform.ROWS * ROW_H
    if kind == "stacks" then
      ruleform.row(layer, ruleform.ROWS + 1, rightX, y, columnW, ROW_H, "Hide at 0 stacks")
      local check = ruleform.check(layer, rightX, y, columnW, ROW_H, setting("hideEmpty"))
      shows[#shows + 1] = function(bar)
        check.show(bar.hideEmpty)
      end
      y = y + ROW_H
    end
    if kind == "stacks" or kind == "fill" then
      heading("Change colour", rightX, y + 4)
      local top = y + 4 + HEAD_H
      for i, label in ipairs({ "When", kind == "stacks" and "Stacks" or "Percent", "Colour" }) do
        ruleform.row(layer, i, rightX, top + (i - 1) * ROW_H, columnW, ROW_H, label)
      end
      colourAt(rightX, top + 2 * ROW_H, "changeColour")
      -- A bar holding fewer stacks than another of its kind keeps its own most, as src/savedbars saves it.
      local limits = { min = 0, max = kind == "stacks" and bardefs.BY_NAME.necrosis.max or 100 }
      local at = stepperAt(rightX, top + ROW_H, limits, setting("changeAt"))
      local when = ruleform.dropdown(layer, rightX, top, columnW, ROW_H, bardefs.CHANGES, setting("changeWhen"))
      shows[#shows + 1] = function(bar)
        when.show(bar.changeWhen)
        at.show(bar.changeAt)
        at.fade(bar.changeWhen == "off")
      end
    end
    local rule = ruleform.create(layer, rightX, ROWS_Y, columnW, ROW_H, "Show", SHOWS, setting("rule"))
    return {
      layer = layer,
      show = function(bar)
        for _, show in ipairs(shows) do
          show(bar)
        end
        rule.show(bar.rule)
      end,
    }
  end

  -- The panes built, by what their bars share: adrenaline has one of its own for its markers.
  local panes = {}
  local function paneFor(def)
    local key = def.name == "resource" and def.name or def.kind
    if panes[key] == nil then
      panes[key] = buildPane(def)
    end
    return panes[key]
  end

  popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      openField = nil
      redraw()
    end,
  })

  function redraw()
    for _, r in ipairs(listRows) do
      local bar = saved.bars()[r.def.name]
      local picked = r.def.name == selected
      set(r.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
      set(r.note, "content", note(r.def, bar))
      r.check.show(bar.on)
      for _, label in ipairs({ r.title, r.note }) do
        set(label, "rgb", picked and COLOURS.accentText or COLOURS.text)
        set(label, "isShadowed", not picked)
      end
    end
    showPreview()
    local pane = paneFor(bardefs.BY_NAME[selected])
    for _, other in pairs(panes) do
      set(other.layer, "hidden", other ~= pane)
    end
    pane.show(chosen())
    popup.redraw()
  end

  return {
    open = redraw,
    closePopups = popup.close,
    popupOpen = popup.isOpen,
    follow = popup.follow,
    cancel = popup.cancel,
    destroy = popup.destroy,
  }
end

return barspage
