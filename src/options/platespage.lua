-- The Nameplates page: a tab for the player's target, whose nameplate stands in for the game's target panel, one for
-- other players and one for enemies.
local alerts = require("src/settings/alerts")
local bufficons = require("src/options/bufficons")
local frames = require("src/track/frames")
local labels = require("src/settings/labels")
local platespreview = require("src/options/platespreview")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local targetplate = require("src/hud/targetplate")
local textrows = require("src/options/textrows")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")

local platespage = {}

-- Where the target's debuffs can go: along the top or bottom of the nameplate, from its left, middle or right, or
-- beside it. side and align are the settings each saves.
local POSITIONS = {}
for _, side in ipairs(savedappearance.PLATE_SIDES) do
  if side.id == "left" or side.id == "right" then
    POSITIONS[#POSITIONS + 1] = { id = side.id, label = side.label, side = side.id }
  else
    for _, align in ipairs(labels.ALIGNS) do
      local label = align.id == "center" and side.label or side.label .. " " .. align.label:lower()
      POSITIONS[#POSITIONS + 1] = { id = side.id .. align.id, label = label, side = side.id, align = align.id }
    end
  end
end

-- How the player docks the game's target panel to the target, and undocks it.
local DOCK = "To put it over your target, right click its padlock and pick Dock Combat Target."
local UNDOCK = "To move it off your target, untick Hide game target panel and right click its padlock."
-- The game fills its friends and clan lists only while their windows show.
local OPEN_LISTS = "Friends and clan mates take their chat's colour. Open each list once after logging in."

-- The rows for the text of one kind of nameplate. whose is "target", "player" or "enemy", which starts the names of its
-- fields.
local function textRows(ctx, whose)
  local hudRows, family = ctx.hudRows, whose .. "PlateFont"
  return {
    hudRows.pick("Font", family, style.FAMILIES),
    hudRows.number("Text size", whose .. "PlateTextSize", savedappearance.TEXT_SIZE, {
      fontOf = function(size)
        return style.plateFont({ family = ctx.saved.appearance()[family], size = size }, 1)
      end,
    }),
    hudRows.pick("Font outline", whose .. "PlateEdge", style.EDGES),
  }
end

local function nameColour(ctx, label, field)
  return ctx.hudRows.colour(label, field, style.PLATE_COLOURS, function(value)
    return style.colourRgb(value, style.DEFAULT_COLOURS[field])
  end)
end

-- The row for the colour of the target's nameplate.
local function barColour(ctx)
  local colour, health = "targetPlateColour", "targetPlateHealthColour"
  return ctx.hudRows.healthColour("Lifepoints colour", colour, health, style.BAR_COLOURS, function(value)
    return style.barRgb(colour, value, ctx.style())
  end)
end

-- The row for where the target's debuffs go.
local function iconPosition(ctx)
  local set = ctx.saves("setAppearance")
  return {
    kind = "pick",
    label = "Icon position",
    choices = POSITIONS,
    get = function()
      local appearance = ctx.saved.appearance()
      local side, align = appearance.targetPlateSide, appearance.targetPlateAlign
      for _, position in ipairs(POSITIONS) do
        if position.side == side and (position.align or align) == align then
          return position.id
        end
      end
    end,
    set = function(id)
      local position = style.find(POSITIONS, id)
      set("targetPlateSide", position.side)
      set("targetPlateAlign", position.align or ctx.saved.appearance().targetPlateAlign)
    end,
  }
end

-- What the target's debuffs draw by, as src/options/tilelook takes it: the settings a bar of debuffs has for its icons,
-- saved as the nameplate's own.
local DEFAULT = { id = "default", label = "Default" }
local ICONS = {
  named = true,
  follow = { background = DEFAULT, border = DEFAULT },
  unset = DEFAULT.id,
  above = function(field)
    return alerts.OFF[field] or timerbars.tile(nil, field, true)
  end,
}

-- Returns a function giving the rows that name one of the debuffs the Target debuffs bar tracks, which the nameplate
-- shows, on that bar too: a list to pick it from, which saves nothing, and the field for its name.
local function debuffNames(ctx)
  local saved = ctx.saved
  local picked = nil
  return function()
    local choices, entry = {}, nil
    for i, each in ipairs(bufficons.lists(saved).target.tracked) do
      choices[i] = { id = each, label = bufficons.name(ctx, "target", each) }
      entry = each == picked and each or entry
    end
    if #choices == 0 then
      return false
    end
    table.sort(choices, function(a, b)
      return a.label < b.label
    end)
    entry = entry or choices[1].id
    local name = bufficons.nameRow(ctx, "targetDebuffs", entry, bufficons.name(ctx, "target", entry), true)
    -- It is the debuff's, not the nameplate's, so Apply to and Reset leave it.
    name.raw = false
    return {
      {
        kind = "pick",
        label = "Rename debuff",
        choices = choices,
        get = function()
          return entry
        end,
        set = function(each)
          picked, entry = each, each
          ctx.changed()
        end,
        raw = false,
      },
      name,
    }
  end
end

local function target(ctx)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local nameRows = debuffNames(ctx)
  return {
    id = "target",
    label = "Target",
    group = "nameplates",
    enable = ctx.switch("Enable nameplate", "targetPlate"),
    -- It is drawn where the game has its panel.
    waits = function(state)
      if not saved.appearance().hideTargetPanel then
        return "the game's target panel shows"
      end
      return not state.hasTarget and "no target" or nil
    end,
    preview = platespreview.create,
    sections = function()
      local docked, appearance = ctx.targetDocked(), saved.appearance()
      local side = appearance.targetPlateTextSize + targetplate.TEXT_ROOM
      local icons = tilelook.prefixed(hudRows, "targetPlateIcon", ICONS)
      local iconText = textrows.over(bufficons.texts(ctx, "targetPlate"))
      return {
        layout = {
          iconPosition(ctx),
          hudRows.number("Icons per row", "targetPlatePer", savedappearance.PLATE_PER),
          hudRows.number("Icon size", "targetPlateIcon", savedappearance.BUFF_ICON),
          hudRows.number("Icon spacing", "targetPlateIconGap", timerbars.GAP),
        },
        style = {
          barColour(ctx),
          tilelook.texture(hudRows, style.OWN_TEXTURES, "targetPlate"),
          tilelook.box(hudRows, "targetPlateBorder", appearance.hudBorder, { side = side }),
          tilelook.rows(icons),
          hudRows.tick("Icon duration bar", "targetPlateIconBar"),
        },
        glows = tilelook.alerts(icons),
        text = {
          textRows(ctx, "target"),
          hudRows.pick("Lifepoints text", "targetPlateHealth", frames.PLATE_LIFEPOINTS),
          iconText.tick("Icon duration", "Time"),
          iconText.tick("Icon stacks", "Stacks"),
          iconText.tick("Icon name", "Name", { named = true }),
          rows.when("Icon name", appearance.labels.targetPlateName.on, { nameRows() }),
        },
        visibility = {
          hudRows.tick("Hide game target panel", "hideTargetPanel"),
          -- The panel's padlock hides with it while there is no nameplate to put over the target.
          appearance.targetPlate
            and {
              { kind = "note", label = "Game target panel", text = docked and "Docked" or "Undocked" },
              { kind = "help", label = docked and UNDOCK or DOCK },
            },
        },
      }
    end,
  }
end

local function names(ctx, id, label, switch, sections)
  return {
    id = id,
    label = label,
    group = "nameplates",
    enable = ctx.switch("Enable names", switch),
    -- Nothing keeps them hidden. Without this the preview would not say Showing.
    waits = function() end,
    preview = platespreview.create,
    sections = sections,
  }
end

local function players(ctx)
  return names(ctx, "players", "Players", "nameplates", function()
    return {
      style = { nameColour(ctx, "Name colour", "plateNameColour"), { kind = "help", label = OPEN_LISTS } },
      text = textRows(ctx, "player"),
    }
  end)
end

local function enemies(ctx)
  local saved = ctx.saved
  return names(ctx, "enemies", "Enemies", "enemyNames", function()
    local count = saved.hiddenNpcCount()
    return {
      style = {
        nameColour(ctx, "Name colour", "plateEnemyColour"),
        nameColour(ctx, "Boss name colour", "plateBossColour"),
      },
      text = { textRows(ctx, "enemy"), ctx.hudRows.tick("Abbreviate boss names", "shortBossNames") },
      -- Those hidden from the right click menu.
      visibility = rows.when(nil, count > 0, {
        {
          kind = "button",
          label = "Hidden enemies",
          text = "Show " .. count .. " hidden",
          press = ctx.saves("showNpcs"),
        },
      }),
    }
  end)
end

function platespage.create(ctx)
  return {
    id = "plates",
    label = "Nameplates",
    switch = ctx.switch("Nameplates", "plates"),
    tabs = {
      { id = "target", label = "Target", parts = { target(ctx) } },
      { id = "players", label = "Players", parts = { players(ctx) } },
      { id = "enemies", label = "Enemies", parts = { enemies(ctx) } },
    },
  }
end

return platespage
