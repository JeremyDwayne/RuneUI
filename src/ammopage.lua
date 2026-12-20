-- The options window's Ammo and spell page: the ammo icon and the ammo text in a list beside a preview of both, and
-- the chosen one's look, when it shows and, for the icon, its labels.
local ammoicon = require("src/ammoicon")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local labels = require("src/labels")
local labeltable = require("src/labeltable")
local ruleform = require("src/ruleform")
local savedammo = require("src/savedammo")
local showrules = require("src/showrules")
local style = require("src/style")

local ammopage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_W = 150
local LIST_Y = 8
local LIST_ROW = 44
local DETAIL_X = LIST_W + 14
local PREVIEW_Y = 10
local PREVIEW_H = 110
local PREVIEW_FILL = 0x3c4a40
local PREVIEW_GAP = 60
local HEAD_Y = PREVIEW_Y + PREVIEW_H + 4
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 34
local COLUMN_GAP = 14
local BUTTON_H = 28
local PAD = 14

-- The shows an element offers: its Show tick box stands for Never.
local SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    SHOWS[#SHOWS + 1] = show
  end
end

-- What the preview draws: Deathspore with 7 of its 12 stacks, under its building buff's icon where the client lacks
-- the arrows' name.
local SPORE = id.Obj.EGWD_BIK_CRITICAL_ARROW
local SAMPLE = {
  icon = type(SPORE) == "number" and -SPORE or id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
  name = "Deathspore arrows",
  short = "Spore",
  count = 7,
  max = 12,
}

-- The line under an element's name in the list.
local function note(settings)
  if not settings.on then
    return "Off"
  end
  return showrules.summary(settings.rule) or "Always"
end

-- page: the options window's page layer, width by height. deps: { saved = src/settings, tracker = src/cooldowns
-- tracker, view = src/view, refresh() redrawing the HUD, edit() entering edit mode }. Returns { open, closePopups,
-- popupOpen, follow, cancel, destroy }, as src/barspage's. Each element's settings build the first time it is
-- chosen.
function ammopage.create(page, width, height, deps)
  local saved = deps.saved
  local detailW = width - DETAIL_X - 14
  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  local selected = "icon"
  local redraw, popup

  local function chosen()
    return saved.ammo()[selected]
  end

  local function changed()
    redraw()
    deps.refresh()
  end

  local function setting(field)
    return function(value)
      saved.setAmmo(selected, field, value)
      changed()
    end
  end

  -- The points a label in role draws at while it follows the Style page.
  local function hudPoints(role)
    return style.ROLES[role] + saved.appearance().textStep
  end

  -- List -------------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local listRows = {}
  for i, def in ipairs(savedammo.ELEMENTS) do
    local y = LIST_Y + (i - 1) * LIST_ROW
    local r = {
      def = def,
      hit = hitArea(rect(page, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(page, FONTS.body, ui.AlignMode.TOPLEFT, 12, y + 5, LIST_W - 24, 20),
      note = text(page, FONTS.small, ui.AlignMode.TOPLEFT, 12, y + 24, LIST_W - 24, 14),
    }
    set(r.title, "content", def.label)
    on(r.hit, "ONCLICK", function()
      popup.close()
      selected = def.id
      redraw()
    end)
    listRows[i] = r
  end

  -- Preview ----------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stageW, stageH = detailW - 2, PREVIEW_H - 2
  local stage = draw.new(ui.Layer, page)
  draw.pos(stage, DETAIL_X + 1, PREVIEW_Y + 1)
  draw.size(stage, stageW, stageH)
  rect(stage, PREVIEW_FILL, 0, 0, stageW, stageH)
  local preview = { icon = deps.view.ammoIcon(stage), text = deps.view.ammoText(stage) }

  -- Draws both elements side by side in the middle of the preview, each as its settings make it even while off.
  local function showPreview()
    local look = style.look(saved.appearance(), deps.tracker.style(), saved.bars())
    local total = -PREVIEW_GAP
    for _, def in ipairs(savedammo.ELEMENTS) do
      local element = preview[def.id]
      element.setLook(look)
      element.update(SAMPLE, setmetatable({ on = true }, { __index = saved.ammo()[def.id] }), true)
      total = total + PREVIEW_GAP + element.bounds.w
    end
    local x = (stageW - total) // 2
    for _, def in ipairs(savedammo.ELEMENTS) do
      local element = preview[def.id]
      draw.pos(element.layer, x, (stageH - element.bounds.h) // 2)
      x = x + element.bounds.w + PREVIEW_GAP
    end
  end

  -- Settings ---------------------------------------------------------------------------------------------

  -- The settings of element id on a layer of their own. Returns { layer, show(settings) }.
  local function buildPane(id)
    local layer = draw.new(ui.Layer, page)
    draw.size(layer, width, height)
    local shows = {}
    local dropdowns = {}
    local count = 0
    local isIcon = id == "icon"

    local function heading(label, x, y)
      set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, x, y, columnW, HEAD_H), "content", label)
    end

    local function leftRow(label)
      count = count + 1
      local y = ROWS_Y + (count - 1) * ROW_H
      ruleform.row(layer, count, DETAIL_X, y, columnW, ROW_H, label)
      return y
    end

    local function checkRow(label, field)
      local check = ruleform.check(layer, DETAIL_X, leftRow(label), columnW, ROW_H, setting(field))
      shows[#shows + 1] = function(settings)
        check.show(settings[field])
      end
    end

    local function stepperRow(label, limits, value, save)
      local y = leftRow(label)
      local left = DETAIL_X + columnW - PAD - controls.STEPPER_W
      local stepper = controls.stepper(layer, left, y + (ROW_H - BUTTON_H) // 2, limits.min, limits.max, 1, save)
      shows[#shows + 1] = function(settings)
        stepper.show(value(settings))
      end
    end

    local function dropdownRow(label, choices, field)
      local y = leftRow(label)
      dropdowns[#dropdowns + 1] = function()
        local dropdown = ruleform.dropdown(layer, DETAIL_X, y, columnW, ROW_H, choices, setting(field))
        shows[#shows + 1] = function(settings)
          dropdown.show(settings[field])
        end
      end
    end

    heading(isIcon and "Icon" or "Text", DETAIL_X, HEAD_Y)
    checkRow(isIcon and "Show icon" or "Show text", "on")
    if isIcon then
      stepperRow("Icon size", savedammo.ICON_SIZE, function(settings)
        return settings.size
      end, setting("size"))
      dropdownRow("Name", savedammo.NAMES, "name")
    else
      local function setName(field, unsaved)
        return function(value)
          if saved.setAmmoLabel(id, "name", field, value, unsaved) then
            changed()
          end
        end
      end
      local matchCheck = ruleform.check(
        layer,
        DETAIL_X,
        leftRow("Match HUD text size"),
        columnW,
        ROW_H,
        function(ticked)
          setName("size")(ticked and "hud" or hudPoints("body"))
        end
      )
      stepperRow("Text size", labels.SIZE, function(settings)
        local size = settings.labels.name.size
        return size == "hud" and hudPoints("body") or size
      end, setName("size"))
      local colour = ruleform.swatch(layer, DETAIL_X, leftRow("Colour"), columnW, ROW_H, popup, {
        choices = labels.COLOURS,
        value = function()
          return saved.ammo().text.labels.name.colour
        end,
        rgbOf = function(value)
          return labels.rgb(value) or style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
        end,
        preview = setName("colour", true),
        commit = function(value)
          if type(value) == "number" then
            saved.addRecentColour(value)
          end
          setName("colour")(value)
        end,
        recent = saved.recentColours,
      })
      shows[#shows + 1] = function(settings)
        matchCheck.show(settings.labels.name.size == "hud")
        colour.show()
      end
    end
    if not isIcon then
      dropdownRow("Align", savedammo.ALIGNS, "align")
    end
    dropdownRow("Stacks", savedammo.STACKS, "stacks")
    checkRow("Short names", "short")

    local buttonsY = ROWS_Y + math.max(count, ruleform.ROWS) * ROW_H + 10
    if isIcon then
      local labelsY = ROWS_Y + ruleform.ROWS * ROW_H + 6
      heading("Labels", DETAIL_X, labelsY)
      local labelRows = labeltable.create(layer, DETAIL_X, labelsY + HEAD_H, detailW, savedammo.LABELS, {
        popup = popup,
        value = function(labelID)
          return saved.ammo().icon.labels[labelID]
        end,
        set = function(labelID, field, value, unsaved)
          if saved.setAmmoLabel("icon", labelID, field, value, unsaved) then
            changed()
          end
        end,
        points = function(labelID)
          return hudPoints(ammoicon.ROLES[labelID])
        end,
        hudRgb = function()
          return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
        end,
        recent = saved.recentColours,
        addRecent = saved.addRecentColour,
      })
      shows[#shows + 1] = labelRows.show
      buttonsY = labelsY + HEAD_H + labelRows.h + 10
      controls.button(layer, "Reset labels", DETAIL_X, buttonsY, 150, BUTTON_H, "dark", function()
        popup.close()
        saved.resetAmmoLabels("icon")
        changed()
      end)
    end
    local editX = isIcon and DETAIL_X + 160 or DETAIL_X
    controls.button(layer, "Place it in edit mode", editX, buttonsY, 190, BUTTON_H, "dark", deps.edit)

    heading("When to show", rightX, HEAD_Y)
    local rule = ruleform.create(layer, rightX, ROWS_Y, columnW, ROW_H, "Show", SHOWS, setting("rule"))
    for i = #dropdowns, 1, -1 do
      dropdowns[i]()
    end
    return {
      layer = layer,
      show = function(settings)
        for _, show in ipairs(shows) do
          show(settings)
        end
        rule.show(settings.rule)
      end,
    }
  end

  local panes = {}

  popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })

  function redraw()
    for _, r in ipairs(listRows) do
      local picked = r.def.id == selected
      set(r.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
      set(r.note, "content", note(saved.ammo()[r.def.id]))
      for _, label in ipairs({ r.title, r.note }) do
        set(label, "rgb", picked and COLOURS.accentText or COLOURS.text)
        set(label, "isShadowed", not picked)
      end
    end
    showPreview()
    panes[selected] = panes[selected] or buildPane(selected)
    for id, pane in pairs(panes) do
      set(pane.layer, "hidden", id ~= selected)
    end
    panes[selected].show(chosen())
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

return ammopage
