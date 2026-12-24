-- The Global settings page: what the whole HUD shares. A part that has its own setting for one of them starts out
-- following it, as Inherit (Global).
local alerts = require("src/settings/alerts")
local autohide = require("src/settings/autohide")
local globalpreview = require("src/options/globalpreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local tilelook = require("src/options/tilelook")

local globalpage = {}

-- The combat styles with a colour of their own, as src/settings/style names them, in the order their swatches show.
local STYLES = {
  { id = "necromancy", label = "Necromancy" },
  { id = "ranged", label = "Ranged" },
  { id = "magic", label = "Magic" },
  { id = "melee", label = "Melee" },
  { id = "defensive", label = "Defensive" },
}

function globalpage.create(ctx)
  local saved, look = ctx.saved, ctx.look

  -- The row for what lights an icon: its colour, with its shape, of shapes, in the colour's popup.
  local function glow(label, name, shapes)
    local shape = shapes and style.find(shapes, saved.appearance()[name .. "Border"])
    return look.colour(label, name .. "Colour", style.HIGHLIGHT_COLOURS, function(value)
      return style.colourRgb(value, style.HIGHLIGHT_GOLD)
    end, {
      summary = shape and shape.label,
      summaries = shapes,
      gear = shapes and function()
        return { look.pick("Glow style", name .. "Border", shapes) }
      end,
    })
  end

  local function styleColours()
    local swatches = {}
    for i, name in ipairs(STYLES) do
      swatches[i] = {
        kind = "colour",
        label = name.label,
        style = name.id,
        choices = style.COLOURS,
        rgbOf = style.colourRgb,
        get = function()
          return saved.styleColour(name.id)
        end,
        set = function(value, unsaved)
          ctx.saves("setStyleColour")(name.id, style.colourRgb(value), unsaved)
        end,
      }
    end
    return swatches
  end

  local function sections()
    local appearance = saved.appearance()
    local mode = appearance.outOfCombat
    return {
      visibility = {
        look.pick("Out of combat", "outOfCombat", autohide.MODES),
        rows.when(mode == "fade", {
          look.number("Out of combat opacity", "outOfCombatOpacity", savedappearance.HUD_OPACITY),
        }),
        rows.when(mode ~= "show", { look.tick("Show with a target", "showWithTarget") }),
        look.tick("Minimap button", "minimapButton"),
      },
      style = {
        look.pick("Bar texture", "texture", style.TEXTURES),
        look.pick("Border style", "hudBorder", style.HUD_BORDERS),
        { kind = "swatches", label = "Combat style colours", gear = styleColours },
      },
      glows = {
        glow("Active buff", "run", style.RUN_BORDERS),
        glow("Proc", "next", style.HIGHLIGHT_BORDERS),
        glow("Ready", "ready", style.HIGHLIGHT_BORDERS),
        glow("Queued or pressed", "queued"),
        tilelook.alerts({
          follow = {},
          get = function(field)
            return saved.appearance()[field]
          end,
          above = function(field)
            return alerts.DEFAULTS[field]
          end,
          set = function(field, value, unsaved)
            ctx.saves("setAppearance")(field, value or "default", unsaved)
          end,
        }),
      },
      text = {
        look.pick("Font", "font", style.FAMILIES),
        look.number("Text size", "textStep", savedappearance.TEXT_SIZE, {
          get = function()
            return style.ROLES.body + saved.appearance().textStep
          end,
          set = function(size)
            ctx.saves("setAppearance")("textStep", size - style.ROLES.body)
          end,
          drawn = function(size)
            return style.fontsAt(saved.appearance().font, size)
          end,
        }),
        look.pick("Font outline", "edge", style.EDGES),
        look.colour("Text colour", "textColour", style.TEXT_COLOURS, style.textRgb),
      },
    }
  end

  local part = { id = "global", label = "Global settings", preview = globalpreview.create, sections = sections }
  return {
    id = "global",
    label = "Global settings",
    tabs = { { id = "general", label = "General", parts = { part } } },
  }
end

return globalpage
