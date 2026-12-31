-- The preview of a bar of buffs or debuffs: its src/options/iconstrip.
local bufficons = require("src/options/bufficons")
local buffrow = require("src/elements/buffrow")
local iconstrip = require("src/options/iconstrip")
local icontile = require("src/elements/icontile")
local id = require("src/data/gameids")
local savedbuffrows = require("src/settings/savedbuffrows")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")

local buffstrip = {}

-- The most icons a strip draws.
local MOST = 200
-- The seconds left on every timer bar, so that they stay in order, and how long each lasts, in turn.
local LEFT, LASTS = 12, { 30, 15, 60, 20 }
-- The picture of an effect the game no longer has.
local UNKNOWN = id.Sprite.AIF_SEARCH_ICON_0

-- The bar of the part on stage, a src/options/previewstage one, as src/options/iconstrip draws it, on layer.
local function drawer(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  -- def is how src/elements/view draws a built-in bar, nil for an added one.
  local saved, def = ctx.saved, ctx.view.BUFF_ROWS[name]

  -- What the element draws by in place of its look's size and labels, and the border of each kind of debuff.
  local record, borders = {}, {}
  local function drawBy(size)
    local settings = {}
    for _, label in ipairs(tileicon.BUFF_LABELS) do
      settings[label.id] = bufficons.textSetting(saved, name, label.id)
    end
    record.size, record.labels = size, iconstrip.labels(settings, saved.buffTimers(name).show == "bars")
  end
  drawBy(bufficons.size(saved, name))

  local row = setmetatable({ name = name, align = "left", added = record, most = MOST }, { __index = def })
  local bar = {
    element = ctx.view.buffRow(layer, row, tooltip.NONE, ctx.buffInfo, function(...)
      return saved.buffTimerColour(...)
    end, function(sprite, entry)
      return iconstrip.art(saved.buffIcon(entry or sprite), saved.buffTimers(name).show == "bars")
    end),
  }

  function bar.timers()
    return saved.buffTimers(name)
  end

  function bar.gap()
    return bar.timers().iconGap
  end

  function bar.gaps(size, gap)
    local debuff = def ~= nil and def.debuff
    local border = timerbars.tile(bar.timers(), "border", debuff)
    return buffrow.gaps(gap, icontile.reach(layer, border, size, debuff))
  end

  function bar.size()
    return bufficons.size(saved, name)
  end

  -- What entry, the ith on the strip, shows.
  local function sample(entry, i, asBars)
    local model = {
      sprite = bufficons.sprite(ctx, entry) or UNKNOWN,
      kind = savedbuffrows.debuffOf(entry),
      kept = def == nil and saved.keepsUp(entry),
    }
    if asBars then
      model.left, model.full = LEFT, LASTS[i % #LASTS + 1]
      model.text, model.fill = tostring(LEFT), LEFT / model.full
    end
    return model
  end

  function bar.show(entries, w, h, per, gap)
    local timers, models = util.copy(bar.timers()), {}
    local asBars = timers.show == "bars"
    timers.iconGrow, timers.iconsPer, timers.grow, timers.barsPer = "rightdown", per, "rightdown", per
    timers.width, timers.height, timers.iconGap, timers.iconBar = w, h, gap, false
    for i, entry in ipairs(entries) do
      models[i] = sample(entry, i, asBars)
    end
    drawBy(asBars and bar.size() or w)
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
