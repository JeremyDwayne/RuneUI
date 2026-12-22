-- The Cooldown manager's Ammo entry: a preview of the free-placed ammo icon and ammo text over tabs for both
-- elements' settings, Ammo, Look, Labels and When to show. Each tab builds on its first visit.
local ammo = require("src/ammo")
local ammoicon = require("src/ammoicon")
local draw = require("src/draw")
local form = require("src/form")
local labels = require("src/labels")
local labeltable = require("src/labeltable")
local ruleform = require("src/ruleform")
local savedammo = require("src/savedammo")
local style = require("src/style")
local tabs = require("src/tabs")

local ammopane = {}

local rect = draw.rect
local COLOURS = draw.WINDOW

local PREVIEW_FILL = 0x3c4a40
local PREVIEW_GAP = 60
local TAB_W = 116
local ROW_H = 38
local TABS = {
  { id = "ammo", label = "Ammo" },
  { id = "look", label = "Look" },
  { id = "labels", label = "Labels" },
  { id = "show", label = "When to show" },
}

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
-- src/colourpicker, changed() redrawing the HUD and the page }. state holds the tab in front. Returns { show() }, which
-- draws the pane from settings, building the tab shown on its first visit.
function ammopane.create(layer, width, height, box, deps, state)
  local saved = deps.saved
  local popup = deps.popup
  local x = box.x

  -- The points the ammo text draws at while it follows the Style page.
  local function hudPoints()
    return style.ROLES.body + saved.appearance().textStep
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

  -- Makes form rows for the fields of element id, "icon" or "text".
  local function fieldsOf(id)
    return form.fields(function(name)
      return saved.ammo()[id][name]
    end, function(name, value)
      saved.setAmmo(id, name, value)
      deps.changed()
    end)
  end
  local icon, text = fieldsOf("icon"), fieldsOf("text")
  -- Makes rows for the fields of the text's name label, which sets the text's size and colour.
  local textLabel = form.fields(function(name)
    return saved.ammo().text.labels.name[name]
  end, function(name, value, unsaved)
    if saved.setAmmoLabel("text", "name", name, value, unsaved) then
      deps.changed()
    end
  end)

  -- Two columns of form rows on parent. Returns their redraw.
  local function columns(parent, left, right)
    return form.columns(parent, { x = x, y = box.contentY, w = box.w, rowH = ROW_H }, popup, left, right).show
  end

  -- What fills each tab's layer.
  local BUILD = {}

  -- Both elements on and off, their stacks and short names on the left, and the text's align, size and colour on
  -- the right.
  function BUILD.ammo(parent)
    local size = textLabel("stepper", "Text size", "size", { limits = labels.SIZE })
    local sizeOf, setSize = size.get, size.set
    function size.get()
      return sizeOf() == "hud" and hudPoints() or sizeOf()
    end
    return columns(parent, {
      icon("check", "Show icon", "on"),
      text("check", "Show text", "on"),
      icon("dropdown", "Icon stacks", "stacks", { choices = savedammo.STACKS }),
      text("dropdown", "Text stacks", "stacks", { choices = savedammo.STACKS }),
      icon("check", "Short name on icon", "short"),
      text("check", "Short name in text", "short"),
    }, {
      text("dropdown", "Text align", "align", { choices = savedammo.ALIGNS }),
      size,
      textLabel("check", "Match HUD text size", "size", {
        get = function()
          return sizeOf() == "hud"
        end,
        set = function(ticked)
          setSize(ticked and "hud" or hudPoints())
        end,
      }),
      textLabel("colour", "Text colour", "colour", {
        choices = labels.COLOURS,
        rgbOf = function(value)
          return labels.rgb(value) or labeltable.hudRgb(saved)
        end,
      }),
    })
  end

  -- The icon's size and where its name goes.
  function BUILD.look(parent)
    return columns(parent, {
      icon("stepper", "Icon size", "size", { limits = savedammo.ICON_SIZE }),
      icon("dropdown", "Icon name", "name", { choices = savedammo.NAMES }),
    }, {})
  end

  -- The icon's labels.
  function BUILD.labels(parent)
    return labeltable.create(parent, x, box.contentY, box.w, savedammo.LABELS, {
      popup = popup,
      saved = saved,
      changed = deps.changed,
      get = function(labelID)
        return saved.ammo().icon.labels[labelID]
      end,
      set = function(...)
        return saved.setAmmoLabel("icon", ...)
      end,
      points = function(labelID, step)
        return style.ROLES[ammoicon.ROLES[labelID]] + step
      end,
      reset = function()
        saved.resetAmmoLabels("icon")
      end,
      resetAt = { x = 0, y = 10, w = 150 },
    }).show
  end

  -- When the icon shows on the left, and the text on the right.
  function BUILD.show(parent)
    local function rule(title, field)
      local row = field(nil, title, "rule")
      return ruleform.rows(title, ruleform.SHOWS, row.get, row.set)
    end
    return columns(parent, rule("Show icon", icon), rule("Show text", text))
  end

  local pane = {}
  local showTab = tabs.create(layer, { x = x, y = box.tabsY, w = TAB_W }, width, height, TABS, state, BUILD, function()
    popup.close()
    pane.show()
  end)

  function pane.show()
    showPreview()
    showTab()
  end

  return pane
end

return ammopane
