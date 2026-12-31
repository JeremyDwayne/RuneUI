-- The Global settings page: what the whole HUD shares. A part that has its own setting for one of them starts out
-- following it, as Inherit (Global).
local alerts = require("src/settings/alerts")
local autohide = require("src/settings/autohide")
local globalpreview = require("src/options/globalpreview")
local outerborder = require("src/settings/outerborder")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local savedscale = require("src/settings/savedscale")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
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
  local saved, hudRows = ctx.saved, ctx.hudRows

  -- The row for one way an icon lights up: its colour and, in the colour's popup, its shape, picked from shapes. name
  -- starts the names of its fields.
  local function glow(label, name, shapes)
    local shape = shapes and style.find(shapes, saved.appearance()[name .. "Border"])
    return hudRows.colour(label, name .. "Colour", style.HIGHLIGHT_COLOURS, function(value)
      return style.colourRgb(value, style.HIGHLIGHT_GOLD)
    end, {
      summary = shape and shape.label,
      summaries = shapes,
      gear = shapes and function()
        return { hudRows.pick("Glow style", name .. "Border", shapes) }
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
      theme = {
        hudRows.pick("Theme", "hudBorder", outerborder.THEMES, {
          get = function()
            return outerborder.theme(saved.appearance()).id
          end,
          set = ctx.saves("setTheme"),
        }),
        rows.when("Theme", outerborder.titles(appearance), {
          hudRows.pick("Title bars", "titles", outerborder.TITLES),
        }),
      },
      layout = {
        {
          kind = "slider",
          label = "HUD scale",
          limits = savedscale.HUD,
          get = saved.hudScale,
          set = ctx.saves("setHudScale"),
          -- One for every profile, so Reset leaves it alone.
          raw = false,
        },
      },
      visibility = {
        hudRows.pick("Out of combat", "outOfCombat", autohide.MODES),
        rows.when("Out of combat", mode == "fade", {
          hudRows.number("Out of combat opacity", "outOfCombatOpacity", savedappearance.HUD_OPACITY),
        }),
        rows.when("Out of combat", mode ~= "show", { hudRows.tick("Show with a target", "showWithTarget") }),
        hudRows.pick("Ribbon", "ribbon", autohide.MODES),
        rows.when("Ribbon", appearance.ribbon == "fade", {
          hudRows.number("Ribbon opacity", "ribbonOpacity", savedappearance.HUD_OPACITY),
        }),
        hudRows.tick("Minimap button", "minimapButton"),
        hudRows.tick("Hide tooltips of hidden bars", "hideTooltips"),
      },
      style = {
        hudRows.pick("Bar texture", "texture", style.TEXTURES),
        tilelook.box(hudRows, "hudBorder", nil, { start = tileborder.HUD.rounded }),
        { kind = "swatches", label = "Combat style colours", gear = styleColours },
      },
      glows = {
        glow("Active buff", "run", style.RUN_BORDERS),
        glow("Proc", "next", style.HIGHLIGHT_BORDERS),
        glow("Ready", "ready", style.HIGHLIGHT_BORDERS),
        glow("Queued or pressed", "queued"),
        glow("Revolution mark", "revolution"),
        tilelook.alerts({
          follow = {},
          get = function(field)
            return saved.appearance()[field]
          end,
          above = function(field)
            return alerts.DEFAULTS[field]
          end,
          set = ctx.saves("setAppearance"),
          unset = "default",
        }),
      },
      text = {
        hudRows.pick("Font", "font", style.FAMILIES),
        hudRows.number("Text size", "textStep", savedappearance.TEXT_SIZE, {
          get = function()
            return style.ROLES.body + saved.appearance().textStep
          end,
          set = function(size)
            ctx.saves("setAppearance")("textStep", size - style.ROLES.body)
          end,
          fontOf = function(size)
            return style.fontsAt(saved.appearance().font, size)
          end,
        }),
        hudRows.pick("Font outline", "edge", style.EDGES),
        hudRows.colour("Text colour", "textColour", style.TEXT_COLOURS, style.textRgb),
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
