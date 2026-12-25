-- The Unit frames page: a tab for the player's frame and one for the target's.
local frames = require("src/track/frames")
local framespreview = require("src/options/framespreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tilelook = require("src/options/tilelook")

local framespage = {}

-- A frame's part. name, "player" or "target", starts the names of its fields.
local function unit(ctx, name, label)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local isPlayer = name == "player"

  local function rgbOf(field)
    return function(value)
      return style.barRgb(field, value, ctx.style())
    end
  end

  local function sections()
    local texts = textrows.element(ctx, { playerPrayer = "small" })
    -- The row of a text that has formats. choices lists them, and the appearance setting called field keeps the one
    -- picked.
    local function format(title, id, field, choices)
      return texts.pick(title, id, choices, function()
        return saved.appearance()[field]
      end, function(value)
        ctx.saves("setAppearance")(field, value)
      end)
    end
    local colour, health = name .. "Colour", name .. "HealthColour"
    local appearance = saved.appearance()
    local side = math.min(appearance[name .. "Width"], appearance[name .. "Height"])
    return {
      layout = {
        hudRows.number("Width", name .. "Width", savedappearance.FRAME_WIDTH),
        hudRows.number("Height", name .. "Height", savedappearance.FRAME_HEIGHT),
        isPlayer and hudRows.number("Prayer bar height", "prayerHeight", savedappearance.PRAYER_HEIGHT),
      },
      style = {
        hudRows.healthColour("Lifepoints colour", colour, health, style.BAR_COLOURS, rgbOf(colour)),
        isPlayer and hudRows.colour("Prayer colour", "prayerColour", style.BAR_COLOURS, rgbOf("prayerColour")),
        tilelook.box(hudRows, name .. "Border", appearance.hudBorder, { side = side, game = true }),
        hudRows.tick("Reverse fill", name .. "Reversed"),
      },
      text = {
        texts.tick("Name text", name .. "Name"),
        format("Lifepoints text", name .. "Value", name .. "Lifepoints", frames.LIFEPOINTS),
        isPlayer and format("Prayer text", "playerPrayer", "prayerText", frames.PRAYER),
      },
      visibility = { rows.onGlobal(ctx, "Out of combat") },
    }
  end

  return {
    id = name,
    label = label,
    group = "unit frames",
    element = name,
    enable = ctx.switch("Enable frame", name .. "Frame"),
    fades = true,
    waits = function(state)
      return not isPlayer and not state.hasTarget and "no target" or nil
    end,
    preview = framespreview.create,
    sections = sections,
  }
end

function framespage.create(ctx)
  return {
    id = "frames",
    label = "Unit frames",
    switch = ctx.switch("Unit frames", "unitFrames"),
    tabs = {
      { id = "player", label = "Player", parts = { unit(ctx, "player", "Player") } },
      { id = "target", label = "Target", parts = { unit(ctx, "target", "Target") } },
    },
  }
end

return framespage
