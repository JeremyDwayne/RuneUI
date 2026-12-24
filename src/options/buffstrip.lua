-- The preview of a bar of buffs or debuffs: its src/options/iconstrip, each icon with a sample time and stacks.
local bufficons = require("src/options/bufficons")
local iconstrip = require("src/options/iconstrip")
local labels = require("src/settings/labels")
local savedbuffgroups = require("src/settings/savedbuffgroups")
local tileicon = require("src/settings/tileicon")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")

local buffstrip = {}

-- The most icons a strip draws, and the space between two.
local MOST, GAP = 200, 2
-- The seconds left of every sample, so that timer bars stay in order, and how long each lasts, in turn.
local LEFT, LASTS = 12, { 30, 15, 60, 20 }
-- The picture of an effect the game no longer has.
local UNKNOWN = id.Sprite.AIF_SEARCH_ICON_0

-- The bar of the part on stage, a src/options/previewstage one, as src/options/iconstrip draws it, on layer.
local function drawer(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  -- def is how src/elements/view draws a built-in bar, nil for an added one.
  local saved, def = ctx.saved, ctx.view.AURA_STYLES[name]

  -- What the element draws by in place of its look's size and labels, and the border of each kind of debuff.
  local record, borders = { labels = {} }, {}
  local function drawBy(size)
    record.size = size
    for _, label in ipairs(tileicon.AURA_LABELS) do
      record.labels[label.id] = bufficons.textSetting(saved, name, label.id)
    end
  end
  drawBy(bufficons.size(saved, name))

  local aura = setmetatable({ name = name, align = "left", own = record, most = MOST }, { __index = def })
  local bar = {
    element = ctx.view.auraRow(layer, aura, tooltip.NONE, ctx.auraInfo, function(...)
      return saved.auraBarColour(...)
    end, function(sprite, entry)
      return saved.auraIcon(entry or sprite)
    end),
  }

  function bar.asBars()
    return saved.auraTimers(name).show == "bars"
  end

  function bar.sizes()
    local look, size, texts = ctx.hudLook(), bufficons.size(saved, name), {}
    for _, entry in ipairs(stage.part.icons.list()) do
      local art = saved.auraIcon(entry)
      for _, label in ipairs(tileicon.AURA_LABELS) do
        local setting = art and art.labels and art.labels[label.id] or bufficons.textSetting(saved, name, label.id)
        local points = label.id == "Time" and labels.timePoints(setting, look, size)
          or labels.points(setting, look, "small")
        texts[#texts + 1] = { setting = setting, points = points }
      end
    end
    return size, GAP, texts
  end

  -- What entry, the ith on the strip, shows. The second is near its end, and so is the one being set while it has a
  -- border of its own for that.
  local function sample(entry, i, picked)
    local full, art = LASTS[i % #LASTS + 1], saved.auraIcon(entry)
    return {
      sprite = bufficons.sprite(ctx, entry) or UNKNOWN,
      kind = savedbuffgroups.debuffOf(entry),
      kept = def == nil and saved.keepsUp(entry),
      text = tostring(LEFT),
      left = LEFT,
      full = full,
      fill = LEFT / full,
      stacks = "3",
      highlight = i == 2 or entry == picked and art ~= nil and art.alertBorder ~= nil,
    }
  end

  function bar.show(entries, picked, size, per)
    local timers, models = util.copy(saved.auraTimers(name)), {}
    timers.iconGrow, timers.iconsPer, timers.grow, timers.barsPer = "rightdown", per, "rightdown", per
    timers.width, timers.height = math.min(timers.width, size), math.min(timers.height, iconstrip.BAR_H)
    timers.match = false
    for i, entry in ipairs(entries) do
      models[i] = sample(entry, i, picked)
    end
    drawBy(bar.asBars() and bufficons.size(saved, name) or size)
    if def == nil then
      borders.player, borders.target = saved.rowTile(name, "border", "player"), saved.rowTile(name, "border", "target")
    end
    bar.element.setLook(ctx.hudLook())
    bar.element.update(models, timers, entries, def == nil and borders or nil)
  end

  return bar
end

function buffstrip.create(layer, stage)
  return iconstrip.create(layer, stage, drawer(layer, stage))
end

return buffstrip
