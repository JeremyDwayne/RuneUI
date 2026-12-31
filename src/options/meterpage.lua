-- The Damage meter page.
local autohide = require("src/settings/autohide")
local meter = require("src/elements/meter")
local meterpreview = require("src/options/meterpreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tileborder = require("src/settings/tileborder")
local tilelook = require("src/options/tilelook")

local meterpage = {}

function meterpage.create(ctx)
  local saved, hudRows = ctx.saved, ctx.hudRows

  local function sections()
    local text = textrows.element(ctx, { meterRate = "seconds", meterTotal = "smallSeconds" }, meter.TEXT_RGB)
    return {
      layout = {
        rows.match(ctx, "meter"),
        rows.fitted(ctx, "meter", hudRows.number("Width", "meterWidth", savedappearance.METER_WIDTH)),
        hudRows.number("Rows", "meterRows", savedappearance.METER_ROWS),
      },
      style = {
        hudRows.tick("Ability breakdown", "meterAbilities"),
        hudRows.tick("Match window skins", "meterMatchWindows"),
        rows.when("Match window skins", not saved.appearance().meterMatchWindows, {
          hudRows.colour("Background", "meterBackground", style.PLATE_COLOURS, function(value)
            return style.barRgb("meterBackground", value)
          end),
          tilelook.box(hudRows, "meterBorder", nil, { start = tileborder.METER, outer = saved.appearance().hudBorder }),
          tilelook.title(hudRows, "meter", saved.appearance()),
        }),
      },
      text = {
        text.tick("Name text", "meterName"),
        text.tick("Duration text", "meterTime"),
        text.pick("Rate text", "meterRate", style.METER_RATES, function()
          return saved.appearance().meterRate
        end, function(rate)
          ctx.saves("setAppearance")("meterRate", rate)
        end),
        text.tick("Total text", "meterTotal"),
      },
      visibility = {
        hudRows.pick("Out of combat", "meterOutOfCombat", autohide.MODES),
        rows.when("Out of combat", saved.appearance().meterOutOfCombat == "fade", {
          hudRows.number("Out of combat opacity", "meterOpacity", savedappearance.HUD_OPACITY),
        }),
      },
    }
  end

  local part = {
    id = "meter",
    label = "Damage meter",
    element = "meter",
    enable = ctx.switch("Enable meter", "meter"),
    -- Nothing but fading keeps it hidden. Without this the preview would not say Showing.
    waits = function() end,
    fades = autohide.meter,
    extra = { label = "Fight history", press = ctx.history },
    preview = meterpreview.create,
    sections = sections,
  }
  return {
    id = "meter",
    label = "Damage meter",
    switch = ctx.switch("Damage meter", "meter"),
    tabs = { { id = "meter", label = "Damage meter", parts = { part } } },
  }
end

return meterpage
