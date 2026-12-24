-- The Damage meter page.
local autohide = require("src/settings/autohide")
local meterpreview = require("src/options/meterpreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")

local meterpage = {}

function meterpage.create(ctx)
  local saved, look = ctx.saved, ctx.look

  local function sections()
    local text = textrows.element(ctx, { meterRate = "seconds", meterTotal = "smallSeconds" })
    return {
      layout = {
        look.number("Width", "meterWidth", savedappearance.METER_WIDTH),
        look.number("Rows", "meterRows", savedappearance.METER_ROWS),
      },
      style = { look.tick("Ability breakdown", "meterAbilities") },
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
        look.pick("Out of combat", "meterOutOfCombat", autohide.MODES),
        rows.when(saved.appearance().meterOutOfCombat == "fade", {
          look.number("Out of combat opacity", "meterOpacity", savedappearance.HUD_OPACITY),
        }),
      },
    }
  end

  local part = {
    id = "meter",
    label = "Damage meter",
    element = "meter",
    enable = ctx.switch("Enable meter", "meter"),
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
