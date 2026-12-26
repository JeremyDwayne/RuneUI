-- The preview of the Action bars page: a small copy of each of the game's action bars, as see-through as it fades to.
local draw = require("src/ui/draw")
local presets = require("src/data/presets")
local previewstage = require("src/options/previewstage")
local savedappearance = require("src/settings/savedappearance")

local actionbarspreview = {}

local ICON, STEP, GAP = 13, 15, 6
-- The abilities on each bar.
local KEYS = {}
for _, name in ipairs({ "major", "rotation" }) do
  table.move(presets.STYLES.necromancy[name], 1, #presets.STYLES.necromancy[name], #KEYS + 1, KEYS)
end

-- A copy on parent, as src/options/previewstage's line places one.
local function copy(parent)
  local bar = { layer = draw.new(ui.Layer, parent), bounds = { x = 0, y = 0, w = #KEYS * STEP - 2, h = ICON } }
  draw.size(bar.layer, bar.bounds.w, bar.bounds.h)
  bar.icons = {}
  for i, key in ipairs(KEYS) do
    local icon = draw.new(ui.Sprite, bar.layer)
    draw.pos(icon, (i - 1) * STEP, 0)
    draw.size(icon, ICON, ICON)
    draw.icon(icon, presets.INFO[key].icon)
    bar.icons[i] = icon
  end
  return bar
end

function actionbarspreview.create(layer, stage)
  local bars = {}
  for n = 1, savedappearance.ACTION_BARS do
    bars[n] = copy(layer)
  end
  return {
    show = function()
      local appearance = stage.ctx.saved.appearance()
      for n, bar in ipairs(bars) do
        for _, icon in ipairs(bar.icons) do
          draw.set(icon, "alpha", appearance["fadeBar" .. n] and appearance["barOpacity" .. n] / 100 or 1)
        end
      end
      previewstage.line(bars, stage, GAP, false)
    end,
  }
end

return actionbarspreview
