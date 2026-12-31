-- The Party frames page: a tab for each size of group, whose frames are set apart from the others'.
local grows = require("src/lib/grows")
local party = require("src/track/party")
local partypreview = require("src/options/partypreview")
local rows = require("src/options/rows")
local savedparty = require("src/settings/savedparty")
local style = require("src/settings/style")
local tagplaces = require("src/lib/tagplaces")
local textrows = require("src/options/textrows")
local tilelook = require("src/options/tilelook")

local partypage = {}

local LIMITS = savedparty.TIER_RANGES
-- How many players the group of each src/track/party tier has.
local PLAYERS = { duo = "2 players", party = "3 to 5 players", large = "6 to 7 players", raid = "8 or more players" }

-- The part for the groups of tier, a src/track/party one.
local function frames(ctx, tier)
  local saved = ctx.saved

  local function settings()
    return saved.partyTiers()[tier.id]
  end
  local set = ctx.saves("setPartyTier", tier.id)
  local own = rows.over(function(field)
    return settings()[field]
  end, set)

  local function rgbOf(value)
    return style.barRgb("partyColour", value, ctx.style())
  end

  local function texts()
    return textrows.over({
      appearance = saved.appearance(),
      font = settings().font,
      colourOf = function()
        local colour = settings().textColour
        return colour ~= "hud" and style.textRgb(colour) or nil
      end,
      get = function(id)
        return settings().labels[id]
      end,
      set = ctx.saves("setPartyLabel", tier.id),
      points = function(id, step)
        return style.ROLES[style.partyRole(tier.id, id)] + step
      end,
    })
  end

  local function tagRows()
    return {
      own.places("Position", "tagPlace", "tags"),
      own.pick("Grow direction", "tagGrow", tagplaces.grows(settings().tagPlace)),
      own.number("Tags per line", "tagLine", LIMITS.tagLine),
      own.number("Most tags", "tagMost", LIMITS.tagMost),
      own.number("Text size", "tagSize", LIMITS.tagSize),
    }
  end

  -- Why the frames for this size of group do not show, or nil while they do.
  local function waits()
    local players = ctx.groupSize()
    if players == nil then
      return "not in a group"
    end
    return party.tier(players) ~= tier.id and "group of " .. players or nil
  end

  local function sections()
    local text = texts()
    return {
      layout = {
        rows.match(ctx, "party"),
        rows.fitted(ctx, "party", own.number("Width", "w", LIMITS.w), waits() ~= nil),
        own.number("Height", "h", LIMITS.h),
        rows.grow({
          noun = "Frames",
          lines = grows.LINES,
          get = function()
            return settings().grow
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
        tilelook.texture(own, style.OWN_TEXTURES),
        tilelook.box(own, "border", saved.appearance().hudBorder, { side = math.min(settings().w, settings().h) }),
      },
      text = {
        own.pick("Font", "font", style.OWN_FONTS),
        own.pick("Font outline", "edge", style.OWN_EDGES),
        own.colour("Text colour", "textColour", style.OWN_TEXT_COLOURS, function(value)
          return (style.textRgb(style.ownOr(value, saved.appearance().textColour)))
        end),
        text.tick("Name text", "name"),
        text.pick("Lifepoints text", "number", party.LIFEPOINTS, function()
          return settings().lifepoints
        end, function(format)
          set("lifepoints", format)
        end),
        { kind = "gear", label = "Role tags", gear = tagRows },
        tier.id == "raid"
          and { kind = "help", label = "Over the game's group window. Raid frames show no lifepoints." },
      },
      visibility = { own.tick("Show self", "showSelf") },
    }
  end

  return {
    id = tier.id,
    label = tier.label,
    group = "group sizes",
    element = "party",
    -- The one switch for groups of every size.
    enable = ctx.switch("Enable party frames", "party"),
    waits = waits,
    preview = partypreview.create,
    sections = sections,
  }
end

function partypage.create(ctx)
  local tabs = {}
  for i, tier in ipairs(party.TIERS) do
    tabs[i] = { id = tier.id, label = tier.label, note = PLAYERS[tier.id], parts = { frames(ctx, tier) } }
  end
  return { id = "party", label = "Party frames", switch = ctx.switch("Party frames", "party"), tabs = tabs }
end

return partypage
