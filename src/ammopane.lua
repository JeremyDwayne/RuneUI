-- The Cooldown manager's Ammo entry: a preview of the free-placed ammo icon and ammo text over tabs for both
-- elements' settings, Ammo, Look, Labels and When to show. Each tab builds on its first visit.
local ammo = require("src/ammo")
local ammoicon = require("src/ammoicon")
local controls = require("src/controls")
local draw = require("src/draw")
local labels = require("src/labels")
local labeltable = require("src/labeltable")
local ruleform = require("src/ruleform")
local savedammo = require("src/savedammo")
local showrules = require("src/showrules")
local style = require("src/style")

local ammopane = {}

local set = draw.set
local rect = draw.rect
local COLOURS = draw.WINDOW

local PREVIEW_FILL = 0x3c4a40
local PREVIEW_GAP = 60
local TAB_W = 116
local TAB_GAP = 6
local ROW_H = 38
local COLUMN_GAP = 14
local BUTTON_H = 28
local PAD = 14
local TABS = {
  { id = "ammo", label = "Ammo" },
  { id = "look", label = "Look" },
  { id = "labels", label = "Labels" },
  { id = "show", label = "When to show" },
}

-- The shows an element offers: its Show tick box stands for Never.
local SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    SHOWS[#SHOWS + 1] = show
  end
end

-- The Ammo entry's line under its name in the bar list: which elements are on.
function ammopane.note(settings)
  local icon, text = settings.icon.on, settings.text.on
  if icon and text then
    return "Icon and text"
  end
  return icon and "Icon" or text and "Text" or "Off"
end

-- layer: an empty layer over the Cooldown manager page, width by height, that the pane fills. box: { x, w, previewY,
-- previewH, tabsY, contentY }, the pane's left and width, its preview's top and height, and where its tabs and their
-- settings start. deps: { saved = src/settings, tracker = src/cooldowns tracker, view = src/view, popup = the page's
-- src/colourpicker, changed() redrawing the HUD and the page }. Returns { show() }, which draws the pane from
-- settings, building the tab shown on its first visit.
function ammopane.create(layer, width, height, box, deps)
  local saved = deps.saved
  local popup = deps.popup
  local x = box.x
  local columnW = (box.w - COLUMN_GAP) // 2
  local rightX = x + columnW + COLUMN_GAP
  local tab = "ammo"

  local function setting(id, field)
    return function(value)
      saved.setAmmo(id, field, value)
      deps.changed()
    end
  end

  -- The points a label in role draws at while it follows the Style page.
  local function hudPoints(role)
    return style.ROLES[role] + saved.appearance().textStep
  end

  local function hudRgb()
    return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
  end

  -- Preview ----------------------------------------------------------------------------------------------

  rect(layer, COLOURS.line, x, box.previewY, box.w, box.previewH)
  local stageW, stageH = box.w - 2, box.previewH - 2
  local stage = draw.new(ui.Layer, layer)
  draw.pos(stage, x + 1, box.previewY + 1)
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
      element.update(ammo.SAMPLE, setmetatable({ on = true }, { __index = saved.ammo()[def.id] }), true)
      total = total + PREVIEW_GAP + element.bounds.w
    end
    local left = (stageW - total) // 2
    for _, def in ipairs(savedammo.ELEMENTS) do
      local element = preview[def.id]
      draw.pos(element.layer, left, (stageH - element.bounds.h) // 2)
      left = left + element.bounds.w + PREVIEW_GAP
    end
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  local pane = {}
  local tabLayers = {}
  -- Each built tab's redraws from settings.
  local shows = {}
  local tabGroup = controls.optionGroup(layer)
  local tabButtons = {}
  for i, t in ipairs(TABS) do
    tabButtons[i] = controls.option(
      layer,
      t.label,
      x + (i - 1) * (TAB_W + TAB_GAP),
      box.tabsY,
      TAB_W,
      BUTTON_H,
      function()
        popup.close()
        tab = t.id
        pane.show()
      end,
      tabGroup
    )
    tabButtons[i].id = t.id
  end

  local function rowY(i)
    return box.contentY + (i - 1) * ROW_H
  end

  -- The settings rows of one tab on parent, from the top of each column. Dropdowns build once the rows under them
  -- have, so each opens over them.
  local function rows(parent)
    local r = { counts = {}, dropdowns = {} }
    local function nextRow(left, label)
      local i = (r.counts[left] or 0) + 1
      r.counts[left] = i
      ruleform.row(parent, i, left, rowY(i), columnW, ROW_H, label)
      return rowY(i)
    end
    function r.check(left, label, id, field)
      local check = ruleform.check(parent, left, nextRow(left, label), columnW, ROW_H, setting(id, field))
      shows[#shows + 1] = function()
        check.show(saved.ammo()[id][field])
      end
      return check
    end
    function r.stepper(left, label, limits, value, save)
      local y = nextRow(left, label)
      local stepperX = left + columnW - PAD - controls.STEPPER_W
      local stepper = controls.stepper(parent, stepperX, y + (ROW_H - BUTTON_H) // 2, limits.min, limits.max, 1, save)
      shows[#shows + 1] = function()
        stepper.show(value())
      end
    end
    function r.dropdown(left, label, choices, id, field)
      local y = nextRow(left, label)
      r.dropdowns[#r.dropdowns + 1] = function()
        local dropdown = ruleform.dropdown(parent, left, y, columnW, ROW_H, choices, setting(id, field))
        shows[#shows + 1] = function()
          dropdown.show(saved.ammo()[id][field])
        end
      end
    end
    function r.row(left, label)
      return nextRow(left, label)
    end
    function r.done()
      for i = #r.dropdowns, 1, -1 do
        r.dropdowns[i]()
      end
    end
    return r
  end

  -- Saves a field of the text's name label, which sets the text's size and colour.
  local function setTextName(field, unsaved)
    return function(value)
      if saved.setAmmoLabel("text", "name", field, value, unsaved) then
        deps.changed()
      end
    end
  end

  local BUILD = {}

  -- Both elements on and off, their stacks and short names on the left, and the text's align, size and colour on
  -- the right.
  function BUILD.ammo(parent)
    local r = rows(parent)
    r.check(x, "Show icon", "icon", "on")
    r.check(x, "Show text", "text", "on")
    r.dropdown(x, "Icon stacks", savedammo.STACKS, "icon", "stacks")
    r.dropdown(x, "Text stacks", savedammo.STACKS, "text", "stacks")
    r.check(x, "Short name on icon", "icon", "short")
    r.check(x, "Short name in text", "text", "short")
    r.dropdown(rightX, "Text align", savedammo.ALIGNS, "text", "align")
    r.stepper(rightX, "Text size", labels.SIZE, function()
      local size = saved.ammo().text.labels.name.size
      return size == "hud" and hudPoints("body") or size
    end, setTextName("size"))
    local match = ruleform.check(parent, rightX, r.row(rightX, "Match HUD text size"), columnW, ROW_H, function(ticked)
      setTextName("size")(ticked and "hud" or hudPoints("body"))
    end)
    local colour = ruleform.swatch(parent, rightX, r.row(rightX, "Text colour"), columnW, ROW_H, popup, {
      choices = labels.COLOURS,
      value = function()
        return saved.ammo().text.labels.name.colour
      end,
      rgbOf = function(value)
        return labels.rgb(value) or hudRgb()
      end,
      preview = setTextName("colour", true),
      commit = function(value)
        if type(value) == "number" then
          saved.addRecentColour(value)
        end
        setTextName("colour")(value)
      end,
      recent = saved.recentColours,
    })
    shows[#shows + 1] = function()
      match.show(saved.ammo().text.labels.name.size == "hud")
      colour.show()
    end
    r.done()
  end

  -- The icon's size and where its name goes.
  function BUILD.look(parent)
    local r = rows(parent)
    r.stepper(x, "Icon size", savedammo.ICON_SIZE, function()
      return saved.ammo().icon.size
    end, setting("icon", "size"))
    r.dropdown(x, "Icon name", savedammo.NAMES, "icon", "name")
    r.done()
  end

  -- The icon's labels, and a button that puts them back.
  function BUILD.labels(parent)
    local labelRows = labeltable.create(parent, x, box.contentY, box.w, savedammo.LABELS, {
      popup = popup,
      value = function(labelID)
        return saved.ammo().icon.labels[labelID]
      end,
      set = function(labelID, field, value, unsaved)
        if saved.setAmmoLabel("icon", labelID, field, value, unsaved) then
          deps.changed()
        end
      end,
      points = function(labelID)
        return hudPoints(ammoicon.ROLES[labelID])
      end,
      hudRgb = hudRgb,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    shows[#shows + 1] = labelRows.show
    controls.button(parent, "Reset labels", x, box.contentY + labelRows.h + 10, 150, BUTTON_H, "dark", function()
      popup.close()
      saved.resetAmmoLabels("icon")
      deps.changed()
    end)
  end

  -- When the icon shows on the left, and the text on the right.
  function BUILD.show(parent)
    for _, def in ipairs(savedammo.ELEMENTS) do
      local left = def.id == "icon" and x or rightX
      local form =
        ruleform.create(parent, left, box.contentY, columnW, ROW_H, "Show " .. def.id, SHOWS, setting(def.id, "rule"))
      shows[#shows + 1] = function()
        form.show(saved.ammo()[def.id].rule)
      end
    end
  end

  function pane.show()
    showPreview()
    if tabLayers[tab] == nil then
      local parent = draw.new(ui.Layer, layer)
      draw.size(parent, width, height)
      tabLayers[tab] = parent
      BUILD[tab](parent)
    end
    for _, t in ipairs(tabButtons) do
      controls.showOption(t, t.id == tab)
    end
    for id, parent in pairs(tabLayers) do
      set(parent, "hidden", id ~= tab)
    end
    for _, show in ipairs(shows) do
      show()
    end
  end

  return pane
end

return ammopane
