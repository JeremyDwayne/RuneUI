-- The Cooldown manager's Ammo entry: a preview of the free-placed ammo icon and ammo text over tabs for both
-- elements' settings, Ammo, Look, Labels and When to show. Each tab builds on its first visit.
local ammo = require("src/track/ammo")
local ammoicon = require("src/elements/ammoicon")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labels = require("src/settings/labels")
local labeltable = require("src/options/labeltable")
local ruleform = require("src/options/ruleform")
local savedammo = require("src/settings/savedammo")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")

local ammopane = {}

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
-- settings start. deps: { saved = src/settings/settings, tracker = src/track/cooldowns tracker, view =
-- src/elements/view, popup = the page's src/options/colourpicker, changed() redrawing the HUD and the page }. state
-- holds the tab in front. Returns { show() }, which draws the pane from settings, building the tab shown on its first
-- visit.
function ammopane.create(layer, width, height, box, deps, state)
  local saved = deps.saved
  local popup = deps.popup
  local x = box.x

  -- The points the ammo text draws at while it follows the Style page.
  local function hudPoints()
    return style.ROLES.body + saved.appearance().textStep
  end

  -- Preview ----------------------------------------------------------------------------------------------

  local stage = controls.stage(layer, x, box.previewY, box.w, box.previewH)
  local stageW, stageH = box.w - 2, box.previewH - 2
  local preview = { icon = deps.view.ammoIcon(stage), text = deps.view.ammoText(stage) }

  -- The labels the icon draws on it or outside it in look, as labels.strip takes them.
  local function drawnLabels(look)
    local settings, drawn = saved.ammo().icon, {}
    for id, shown in pairs({ name = settings.name == "on", stacks = settings.stacks == "number" }) do
      if shown then
        local setting = settings.labels[id]
        drawn[#drawn + 1] = { setting = setting, points = labels.points(setting, look, ammoicon.ROLES[id]) }
      end
    end
    return drawn
  end

  -- Draws the icon in the middle of the preview's left half and the text in its right, each as its settings make it
  -- even while off.
  local function showPreview()
    local look = style.look(saved.appearance(), deps.tracker.style(), saved.bars())
    local size, above, below = labels.strip(drawnLabels(look), saved.ammo().icon.size, stageH)
    for i, def in ipairs(savedammo.ELEMENTS) do
      local element = preview[def.id]
      local top, bottom = 0, 0
      if def.id == "icon" then
        top, bottom = above, below
      end
      element.setLook(look)
      local settings = setmetatable({ on = true, size = size }, { __index = saved.ammo()[def.id] })
      element.update(ammo.SAMPLE, settings, true, saved.tileColours())
      local b, o = element.bounds, element.origin
      local boxX, boxY = (2 * i - 1) * stageW // 4 - b.w // 2, top + (stageH - top - bottom - b.h) // 2
      draw.pos(element.layer, boxX - b.x - o.x, boxY - b.y - o.y)
    end
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  -- What reads and saves the fields of element id, "icon" or "text".
  local function editing(id)
    return function(name)
      return saved.ammo()[id][name]
    end, function(name, value, unsaved)
      if saved.setAmmo(id, name, value, unsaved) then
        deps.changed()
      end
    end
  end
  local icon, text = form.fields(editing("icon")), form.fields(editing("text"))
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
    local size = textLabel("stepper", "Text size", "size", {
      limits = labels.SIZE,
      drawn = function(n)
        return labels.fontAt(saved.appearance().font, n)
      end,
    })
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

  -- The icon's size, colours and where its name goes on the left, and how its picture sits in it on the right.
  function BUILD.look(parent)
    return columns(parent, {
      icon("stepper", "Icon size", "size", { limits = savedammo.ICON_SIZE }),
      tilelook.barRows(saved, editing("icon")),
      icon("dropdown", "Icon name", "name", { choices = savedammo.NAMES }),
    }, {
      icon("stepper", "Zoom %", "zoom", { limits = tileicon.ZOOM, step = tileicon.ZOOM.step }),
      icon("stepper", "Move across %", "x", { limits = tileicon.NUDGE }),
      icon("stepper", "Move down %", "y", { limits = tileicon.NUDGE }),
      icon("stepper", "Cooling opacity %", "cooling", { limits = { min = 0, max = 100 }, step = 2 }),
    })
  end

  -- The icon's labels.
  function BUILD.labels(parent)
    return labeltable.create(parent, x, box.contentY, box.w, savedammo.LABELS, {
      icon = true,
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
