-- The Party frames page: a tab for each size of group, whose frames are set apart from the others'.
local grows = require("src/lib/grows")
local party = require("src/track/party")
local partypreview = require("src/options/partypreview")
local rows = require("src/options/rows")
local savedparty = require("src/settings/savedparty")
local style = require("src/settings/style")
local tagplaces = require("src/lib/tagplaces")
local textrows = require("src/options/textrows")

local partypage = {}

local LIMITS = savedparty.TIER_RANGES
-- The group sizes each src/track/party tier covers.
local SIZES = { duo = "2 players", party = "3 to 5 players", large = "6 to 7 players", raid = "8 or more players" }

-- The part for one size of group, a src/track/party tier.
local function frames(ctx, size)
  local saved = ctx.saved

  local function tier()
    return saved.partyTiers()[size.id]
  end
  local set = ctx.saves("setPartyTier", size.id)
  local own = rows.over(function(field)
    return tier()[field]
  end, set)

  local function rgbOf(value)
    return style.barRgb("partyColour", value, ctx.style())
  end

  local function texts()
    local appearance = saved.appearance()
    local source = textrows.source(
      appearance,
      function(id)
        return tier().labels[id]
      end,
      ctx.saves("setPartyLabel", size.id),
      function(id, step)
        return style.ROLES[style.partyRole(size.id, id)] + step
      end
    )
    source.family = style.ownOr(tier().font, appearance.font)
    source.rgb = style.textRgb(style.ownOr(tier().textColour, appearance.textColour))
    return textrows.over(source)
  end

  local function tagRows()
    return {
      {
        kind = "places",
        label = "Position",
        picker = "tags",
        get = function()
          return tier().tagPlace
        end,
        set = function(place)
          set("tagPlace", place)
        end,
      },
      own.pick("Grow direction", "tagGrow", tagplaces.grows(tier().tagPlace)),
      own.number("Tags per line", "tagLine", LIMITS.tagLine),
      own.number("Most tags", "tagMost", LIMITS.tagMost),
      own.number("Text size", "tagSize", LIMITS.tagSize),
    }
  end

  local function sections()
    local text = texts()
    return {
      layout = {
        own.number("Width", "w", LIMITS.w),
        own.number("Height", "h", LIMITS.h),
        rows.grow({
          noun = "Frames",
          lines = grows.LINES,
          get = function()
            return tier().grow
          end,
          set = function(way)
            set("grow", way)
          end,
          per = function(column)
            local field = column and "rows" or "columns"
            return own.number(nil, field, LIMITS[field])
          end,
        }),
      },
      style = {
        own.healthColour("Lifepoints colour", "colour", "healthColour", style.BAR_COLOURS, rgbOf),
        own.pick("Border style", "border", style.OWN_BORDERS),
      },
      text = {
        own.pick("Font", "font", style.OWN_FONTS),
        own.pick("Font outline", "edge", style.OWN_EDGES),
        own.colour("Text colour", "textColour", style.OWN_TEXT_COLOURS, function(value)
          return (style.textRgb(style.ownOr(value, saved.appearance().textColour)))
        end),
        text.tick("Name text", "name"),
        text.pick("Lifepoints text", "number", party.LIFEPOINTS, function()
          return tier().lifepoints
        end, function(format)
          set("lifepoints", format)
        end),
        size.id == "raid"
          and { kind = "help", label = "Over the game's group window. Raid frames show no lifepoints." },
        { kind = "more", label = "Role tags", gear = tagRows },
      },
      visibility = { own.tick("Show self", "showSelf") },
    }
  end

  return {
    id = size.id,
    label = size.label,
    group = "group sizes",
    element = "party",
    enable = ctx.switch("Enable frames", "party"),
    waits = function()
      local players = ctx.groupSize()
      if players == nil then
        return "not in a group"
      end
      return party.tier(players) ~= size.id and "group of " .. players or nil
    end,
    preview = partypreview.create,
    sections = sections,
  }
end

function partypage.create(ctx)
  local tabs = {}
  for i, size in ipairs(party.TIERS) do
    tabs[i] = { id = size.id, label = size.label, note = SIZES[size.id], parts = { frames(ctx, size) } }
  end
  return { id = "party", label = "Party frames", switch = ctx.switch("Party frames", "party"), tabs = tabs }
end

return partypage
