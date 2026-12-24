-- The options window's Style page: what the whole HUD shares, under a preview of it. Text, bar shading and how the HUD
-- shows out of combat run down the left, and every highlight's colour and border down the right.
local alerts = require("src/settings/alerts")
local autohide = require("src/settings/autohide")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local previewstrip = require("src/options/previewstrip")
local samplefight = require("src/track/samplefight")
local savedappearance = require("src/settings/savedappearance")
local savedbars = require("src/settings/savedbars")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")
local tilelook = require("src/options/tilelook")

local stylepage = {}

local STRIP_H = 168
local MARGIN = 14
local ROWS_Y = STRIP_H + 11
local ROW_H = 34
-- The widths of a highlight's colour and border, and the space between them.
local COLOUR_W, BORDER_W, BESIDE = 128, 125, 6
-- A bar's own shadings, without the first, which follows the one picked here.
local TEXTURES = { table.unpack(savedbars.TEXTURES, 2) }

-- What the preview draws over the frames: tiles with keybinds on light and dark icons, one cooling with its buff
-- running, one in the global cooldown and one queued, and an aura with its timer.
local SAMPLE_TILES = {
  {
    key = "A",
    name = "Living Death",
    initials = "LD",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH,
    keybind = "T",
    ready = true,
    passive = true,
  },
  {
    key = "B",
    name = "Death Skulls",
    initials = "DS",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_SKULLS,
    keybind = "R",
    ready = true,
    passive = true,
  },
  {
    key = "C",
    name = "Split Soul",
    initials = "SS",
    icon = id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL,
    keybind = "V",
    remaining = 12,
    ready = false,
    buff = { sprite = 0, text = "9", left = 9, full = 12, fill = 0.75 },
  },
  {
    key = "D",
    name = "Touch of Death",
    initials = "TD",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_TOUCH,
    keybind = "2",
    ready = true,
  },
  {
    key = "E",
    name = "Soul Sap",
    initials = "SS",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_SAP,
    keybind = "Q",
    ready = true,
    queued = true,
    passive = true,
  },
}
-- A buff running, and one kept up that is running out.
local SAMPLE_AURAS = {
  { sprite = id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR, text = "4m", left = 240, full = 300, fill = 0.8 },
  {
    sprite = id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD,
    text = "8",
    left = 8,
    full = 300,
    fill = 0.1,
    highlight = true,
    kept = true,
  },
}
local TILE_SIZE = 36
local PREVIEW_X = 20
local PREVIEW_Y = 14
local PREVIEW_GAP = 6

-- The preview over the strip's layer. Returns its redraw from look and appearance.
local function preview(layer, deps)
  local view = deps.view
  local tiles = view.cooldownGroup(layer, deps.tooltip)
  tiles.configure(savedgroups.bar({ size = TILE_SIZE, perRow = #SAMPLE_TILES, readyBorder = true }))
  local aura = view.auraRow(layer, view.AURA_STYLES.combatBuffs, deps.tooltip, deps.auraInfo)
  local showFrames = previewstrip.frames(layer, view)
  local icons = { tiles, aura }
  local tilesW = #SAMPLE_TILES * (TILE_SIZE + 2) - 2
  return function(look, appearance)
    view.setLook(icons, look)
    tiles.update(SAMPLE_TILES, 0, samplefight.GLOBAL)
    aura.update(SAMPLE_AURAS, false)
    draw.pos(tiles.layer, PREVIEW_X, PREVIEW_Y)
    draw.pos(aura.layer, PREVIEW_X + tilesW + 2 * PREVIEW_GAP - aura.bounds.x, PREVIEW_Y - aura.bounds.y)
    showFrames(look, appearance, PREVIEW_X, PREVIEW_Y + TILE_SIZE + 2 * PREVIEW_GAP, PREVIEW_GAP)
  end
end

-- A src/options/pageset page. deps: { saved = src/settings/settings, view = src/elements/view, tooltip = view.tooltip,
-- auraInfo(sprite), tracker = src/track/cooldowns tracker, refresh() redrawing the HUD }.
function stylepage.create(page, width, height, deps)
  return previewstrip.page(page, width, height, STRIP_H, deps, function(b)
    local saved, popup, field = deps.saved, b.popup, b.field
    local showPreview = preview(b.layer, deps)

    -- A highlight's colour, with the borders it can take beside it, if any.
    local function highlight(label, kind, borders)
      return field("colour", label, kind .. "Colour", {
        choices = style.HIGHLIGHT_COLOURS,
        rgbOf = function(value)
          return style.colourRgb(value, style.HIGHLIGHT_GOLD)
        end,
        boxW = COLOUR_W,
        inset = BORDER_W + BESIDE,
        beside = borders and field("dropdown", nil, kind .. "Border", { choices = borders, boxW = BORDER_W }),
      })
    end

    local box = { x = MARGIN, y = ROWS_Y, w = width - 2 * MARGIN, rowH = ROW_H }
    local columnW = form.columnW(box.w)
    local rightX = box.x + box.w - columnW
    -- The names of the highlights' two controls, on their heading's line.
    local borderX = box.x + box.w - form.PAD - BORDER_W
    for name, x in pairs({ Colour = borderX - BESIDE - COLOUR_W, Border = borderX }) do
      local t = draw.windowText(page, draw.FONTS.small, ui.AlignMode.TOPLEFT, x, box.y, COLOUR_W, form.HEAD_H)
      draw.set(t, "content", name)
      draw.set(t, "rgb", draw.WINDOW.mutedText)
    end

    local columns = form.columns(page, box, popup, {
      { kind = "heading", label = "Text" },
      field("dropdown", "Font", "font", { choices = style.FAMILIES }),
      field("stepper", "Text size", "textStep", {
        limits = savedappearance.TEXT_SIZE,
        get = function()
          return style.ROLES.body + saved.appearance().textStep
        end,
        set = function(n)
          saved.setAppearance("textStep", n - style.ROLES.body)
          b.changed()
        end,
        drawn = function(n)
          return style.fontsAt(saved.appearance().font, n)
        end,
      }),
      field("dropdown", "Text edge", "edge", { choices = style.EDGES }),
      field("dropdown", "Text colour", "textColour", { choices = style.TEXT_COLOURS }),
      { kind = "heading", label = "Bars, frames and icons" },
      field("dropdown", "Bar shading", "texture", { choices = TEXTURES }),
      field("dropdown", "Border", "hudBorder", { choices = style.HUD_BORDERS }),
      { kind = "heading", label = "Out of combat" },
      field("dropdown", "HUD out of combat", "outOfCombat", { choices = autohide.MODES }),
      field("stepper", "Faded opacity %", "outOfCombatOpacity", {
        limits = savedappearance.HUD_OPACITY,
        step = savedappearance.OPACITY_STEP,
        faded = function()
          return saved.appearance().outOfCombat ~= "fade"
        end,
      }),
      field("check", "Show while you have a target", "showWithTarget", {
        faded = function()
          return saved.appearance().outOfCombat == "show"
        end,
      }),
    }, {
      { kind = "heading", label = "Highlights" },
      highlight("Running buff", "run", style.RUN_BORDERS),
      highlight("Next hit buffed", "next", style.HIGHLIGHT_BORDERS),
      highlight("Ready", "ready", style.HIGHLIGHT_BORDERS),
      highlight("Queued or pressed", "queued"),
      tilelook.ALERTS,
      tilelook.alerts({
        follow = { id = "default", label = "Default" },
        get = function(name)
          return saved.appearance()[name]
        end,
        above = function(name)
          return alerts.DEFAULTS[name]
        end,
        set = function(name, value, unsaved)
          if saved.setAppearance(name, value or "default", unsaved) then
            b.changed()
          end
        end,
      }),
      {
        kind = "foot",
        build = function(y)
          controls.button(page, "Reset highlights", rightX, y + 10, 150, 28, "dark", function()
            popup.close()
            for _, name in ipairs(savedappearance.HIGHLIGHTS) do
              saved.setAppearance(name, nil)
            end
            b.changed()
          end)
        end,
      },
    })

    return function(look, appearance)
      showPreview(look, appearance)
      columns.show()
    end
  end)
end

return stylepage
