-- The Unit frames page: a tab for the player's frame, one for the target's, one for the boss's and one for the combat
-- mode.
local frames = require("src/track/frames")
local framespreview = require("src/options/framespreview")
local rows = require("src/options/rows")
local samplefight = require("src/track/samplefight")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")

local framespage = {}

-- What each frame's part says while the HUD has nothing to show on it, and whether it has, by the frame's name.
local WAITS = {
  target = function(state)
    return not state.hasTarget and "no target" or nil
  end,
  boss = function(state)
    return not state.hasBoss and "no boss" or nil
  end,
}

-- The text role of each text that is smaller than the frame's name.
local SMALL = {}
for _, id in ipairs({ "playerPrayer", "bossPhase", "bossEnrage", "bossStacks", "bossOrder", "combatModeLetter" }) do
  SMALL[id] = "small"
end

-- The rows for where the boss's icons go.
local function iconPlaces(hudRows)
  return {
    hudRows.number("Icon size", "bossIcon", savedappearance.BUFF_ICON),
    hudRows.number("Icon spacing", "bossIconGap", timerbars.GAP),
    {
      kind = "gear",
      label = "Icon position",
      gear = function()
        return {
          hudRows.places("Position", "bossIconPlace", "tags"),
          hudRows.number("Icons per row", "bossIconPer", savedappearance.PLATE_PER),
        }
      end,
    },
  }
end

-- The src/options/tilelook sources of icons, whose labels say so, as a border here is otherwise a frame's, and of the
-- box of a badge on an icon, whose border stays inside it.
local NAMED, BOXED = { named = true, follow = {} }, { onBar = true, flat = true, follow = {} }

-- A frame's part. name, "player", "target" or "boss", starts the names of its fields. A boss's health keeps the game's
-- colours, so its part has none to set.
local function unit(ctx, name, label)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local isPlayer, isBoss = name == "player", name == "boss"

  local function rgbOf(field)
    return function(value)
      return style.barRgb(field, value, ctx.style())
    end
  end

  local function sections()
    local texts = textrows.element(ctx, SMALL, { bossTimer = samplefight.BOSS_TIMER.rgb }, { onBar = isBoss })
    local iconTexts = textrows.element(ctx, SMALL, nil, { onIcon = true })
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
        rows.match(ctx, name),
        rows.fitted(ctx, name, hudRows.number("Width", name .. "Width", savedappearance.FRAME_WIDTH)),
        hudRows.number("Height", name .. "Height", savedappearance.FRAME_HEIGHT),
        isPlayer and hudRows.number("Prayer bar height", "prayerHeight", savedappearance.PRAYER_HEIGHT),
        isBoss and iconPlaces(hudRows),
      },
      style = {
        not isBoss and hudRows.healthColour("Lifepoints colour", colour, health, style.BAR_COLOURS, rgbOf(colour)),
        isPlayer and hudRows.colour("Prayer colour", "prayerColour", style.BAR_COLOURS, rgbOf("prayerColour")),
        tilelook.texture(hudRows, style.OWN_TEXTURES, name),
        tilelook.box(hudRows, name .. "Border", appearance.hudBorder, { side = side, game = true }),
        tilelook.title(hudRows, name, appearance),
        hudRows.tick("Reverse fill", name .. "Reversed"),
        isBoss and tilelook.rows(tilelook.prefixed(hudRows, "bossIcon", NAMED)),
      },
      text = {
        texts.tick("Name text", name .. "Name"),
        format("Lifepoints text", name .. "Value", name .. "Lifepoints", frames.LIFEPOINTS),
        isPlayer and format("Prayer text", "playerPrayer", "prayerText", frames.PRAYER),
        isBoss and {
          texts.tick("Phase text", "bossPhase"),
          texts.tick("Enrage text", "bossEnrage"),
          texts.tick("Timer text", "bossTimer"),
          iconTexts.tick("Icon stacks", "bossStacks"),
          iconTexts.tick("Icon order number", "bossOrder", {
            more = tilelook.rows(tilelook.prefixed(hudRows, "bossOrder", BOXED)),
          }),
        },
      },
      -- The boss's shows whenever the game's boss bar would, so the Out of combat setting leaves it.
      visibility = {
        isBoss and {
          hudRows.tick("Hide game boss bar", "hideBossBar"),
          hudRows.tick("Hide game boss timer", "hideBossTimer"),
        } or rows.onGlobal(ctx, "Out of combat"),
      },
    }
  end

  return {
    id = name,
    label = label,
    group = "unit frames",
    element = name,
    enable = ctx.switch("Enable frame", name .. "Frame"),
    fades = not isBoss,
    waits = WAITS[name],
    preview = isBoss and framespreview.boss or framespreview.create,
    sections = sections,
  }
end

-- The part of the combat mode's and auto retaliate's symbols.
local function modes(ctx)
  local hudRows = ctx.hudRows
  return {
    id = "combatMode",
    label = "Combat mode",
    group = "unit frames",
    element = "combatMode",
    enable = ctx.switch("Enable symbols", "combatMode"),
    fades = true,
    preview = framespreview.modes,
    sections = function()
      local revolution = style.highlightRgb(ctx.saved.appearance(), "revolutionColour")
      local text = textrows.element(ctx, SMALL, { combatModeLetter = revolution }, { onIcon = true })
      return {
        layout = {
          rows.match(ctx, "combatMode"),
          rows.fitted(ctx, "combatMode", hudRows.number("Icon size", "combatModeIcon", savedappearance.BUFF_ICON)),
          hudRows.number("Icon spacing", "combatModeGap", timerbars.GAP),
        },
        style = {
          tilelook.rows(tilelook.prefixed(hudRows, "combatMode", NAMED)),
          rows.onGlobal(ctx, "Revolution colour"),
        },
        text = {
          text.tick("Auto Revolution letter", "combatModeLetter", {
            more = tilelook.rows(tilelook.prefixed(hudRows, "combatModeLetter", BOXED)),
          }),
        },
        visibility = {
          hudRows.tick("Combat mode", "combatModeSymbol"),
          hudRows.pick("Auto retaliate", "retaliateSymbol", savedappearance.RETALIATE),
          rows.onGlobal(ctx, "Out of combat"),
        },
      }
    end,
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
      { id = "boss", label = "Boss", parts = { unit(ctx, "boss", "Boss") } },
      { id = "combatMode", label = "Combat mode", parts = { modes(ctx) } },
    },
  }
end

return framespage
