-- The Resource bars page's Settings tab: the chosen bar's look, its place in the stack bars group, when it shows and
-- when its colour changes, with the buttons under them.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local ruleform = require("src/options/ruleform")
local savedbars = require("src/settings/savedbars")
local style = require("src/settings/style")

local barsettings = {}

local BUTTON_H = 28
-- What a bar's width can come from, by its match setting. Adrenaline has no Match adrenaline.
local MATCHES = {
  { id = false, label = "Own width" },
  { id = true, label = "Match adrenaline" },
  { id = "parent", label = "Match anchored parent" },
}
local MATCH_W = 190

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
-- Each colour setting's choices, and what Default means when it is not the bar's own colour. Full cast colour's
-- Default is the Style page's next hit highlight.
local COLOUR_FIELDS = {
  colour = { choices = style.BAR_COLOURS },
  goldColour = { choices = coloursFrom("Next hit") },
  changeColour = { choices = coloursFrom("White"), rgb = bardefs.CHANGED },
  timerColour = { choices = coloursFrom("Gold"), rgb = bardefs.GOLD },
  cooldownColour = { choices = style.BAR_COLOURS, rgb = bardefs.COOLDOWN },
}

-- The settings every bar of the chosen one's kind has, on layer in box, { x, y, w, rowH, bottom }, the buttons ending
-- above bottom. bar is src/options/barspage's chosen bar. Returns their redraw.
function barsettings.create(layer, box, bar)
  local saved, state = bar.saved, bar.state
  -- Makes form rows for the chosen bar's settings.
  local field = form.fields(function(name)
    return bar.get()[name]
  end, function(name, value, unsaved)
    saved.setBar(state.bar, name, value, unsaved)
    bar.changed()
  end)

  -- A row for one of the chosen bar's colours, a COLOUR_FIELDS name.
  local function colour(label, name)
    return field("colour", label, name, {
      choices = COLOUR_FIELDS[name].choices,
      rgbOf = function(value)
        local default = COLOUR_FIELDS[name].rgb or bardefs.BY_NAME[state.bar].rgb
        if name == "goldColour" then
          default = style.highlightRgb(saved.appearance(), "nextColour")
        end
        return style.colourRgb(value, default, style.STYLE_COLOURS[bar.tracker.style()] or default)
      end,
    })
  end

  local function marker(label, name)
    return {
      kind = "stepper",
      label = label,
      limits = { min = 0, max = 100 },
      get = function()
        return saved.markers()[name]
      end,
      set = function(n)
        saved.setMarker(name, n)
        bar.changed()
      end,
    }
  end

  local move, reset
  -- The buttons under the left column, placed on each redraw.
  local function buttons()
    move = controls.button(layer, "Move in edit mode", box.x, 0, 150, BUTTON_H, "dark", bar.edit)
    reset = controls.askButton(layer, "Reset this bar", "Click to reset", box.x + 160, 0, 120, BUTTON_H, function()
      bar.popup.close()
      saved.resetBar(state.bar)
      if state.bar == "resource" then
        saved.resetMarkers()
      end
      bar.changed()
    end)
  end

  -- The bar's look, then for a stack bar whether it stacks in the group.
  local function leftRows(def)
    local kind, stacks = def.kind, def.kind == "stacks"
    local ammo, cooldown = def.ammo == true, def.cooldown == true
    return {
      { kind = "heading", label = "Look" },
      field("dropdown", "Width from", "match", {
        choices = def.name == "resource" and { MATCHES[1], MATCHES[3] } or MATCHES,
        boxW = MATCH_W,
      }),
      field("stepper", "Width", "width", {
        limits = bardefs.WIDTH,
        get = function()
          return bar.widthOf(state.bar)
        end,
        set = function(n)
          saved.setBar(state.bar, "match", false)
          saved.setBar(state.bar, "width", n)
          bar.changed()
        end,
        faded = function()
          return bar.get().match ~= false
        end,
      }),
      field("stepper", "Height", "height", { limits = bardefs.HEIGHTS[kind] }),
      stacks and field("dropdown", "Shape", "shape", { choices = bardefs.SHAPES }),
      colour(ammo and "Stacks colour" or "Colour", "colour"),
      stacks and colour(ammo and "Full stacks colour" or "Full cast colour", "goldColour"),
      ammo and colour("Buff timer colour", "timerColour"),
      cooldown and colour("Cooldown colour", "cooldownColour"),
      not stacks and kind ~= "global" and field("dropdown", "Shading", "texture", { choices = savedbars.TEXTURES }),
      kind == "cast" and field("dropdown", "Font", "font", { choices = style.OWN_FONTS }),
      def.name == "resource" and {
        marker("Threshold marker", "threshold"),
        marker("Ultimate marker", "ultimate"),
      },
      -- The longest list of colours leaves no room for a heading.
      stacks and not cooldown and { kind = "heading", label = "Group and weapon" },
      stacks and {
        kind = "check",
        label = "In the stack bars group",
        get = function()
          return not saved.stackAlone(state.bar)
        end,
        set = function(ticked)
          saved.setStackAlone(state.bar, not ticked)
          bar.changed()
        end,
      },
      { kind = "foot", build = buttons },
    }
  end

  -- When the bar shows, then for a bar that can when its colour changes.
  local function rightRows(def)
    local stacks = def.kind == "stacks"
    local rule = field(nil, nil, "rule")
    return {
      { kind = "heading", label = "When to show" },
      ruleform.rows("Show", ruleform.SHOWS, rule.get, rule.set),
      stacks and field("check", "Hide at 0 stacks", "hideEmpty"),
      (stacks or def.kind == "fill") and {
        { kind = "heading", label = "Change colour" },
        field("dropdown", "When", "changeWhen", { choices = bardefs.CHANGES }),
        field("stepper", stacks and "Stacks" or "Percent", "changeAt", {
          -- A bar holding fewer stacks than another of its kind keeps its own most, as src/settings/savedbars saves
          -- it.
          limits = { min = 0, max = stacks and bardefs.BY_NAME.necrosis.max or 100 },
          faded = function()
            return bar.get().changeWhen == "off"
          end,
        }),
        colour("Colour", "changeColour"),
      },
    }
  end

  local def = bardefs.BY_NAME[state.bar]
  -- The row for keeping the bar, under the left column on a layer of its own that shows for a bar with the setting.
  local keepRow = draw.new(ui.Layer, layer)
  local columns = form.columns(layer, box, bar.popup, leftRows(def), rightRows(def))
  local bottom = box.y + columns.left.h
  draw.pos(keepRow, box.x, bottom)
  draw.size(keepRow, form.columnW(box.w), box.rowH)
  local keep = form.create(keepRow, { x = 0, y = -box.rowH, w = form.columnW(box.w), rowH = box.rowH }, bar.popup, {
    { kind = "skip", count = 1 },
    field("check", "Keep after swapping weapon", "keep"),
  })
  return function()
    columns.show()
    local keeps = bar.get().keep ~= nil
    draw.set(keepRow, "hidden", not keeps)
    if keeps then
      keep.show()
    end
    local y = math.min(bottom + (keeps and box.rowH or 0) + 10, box.bottom - BUTTON_H - 4)
    move.group.place(box.x, y)
    reset.group.place(box.x + 160, y)
  end
end

return barsettings
