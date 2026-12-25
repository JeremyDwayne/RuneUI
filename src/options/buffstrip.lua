-- The preview of a bar of buffs or debuffs: its src/options/iconstrip, each icon with a sample time and stacks.
local bufficons = require("src/options/bufficons")
local buffrow = require("src/elements/buffrow")
local iconstrip = require("src/options/iconstrip")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local savedbuffrows = require("src/settings/savedbuffrows")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")

local buffstrip = {}

-- The most icons a strip draws.
local MOST = 200
-- The seconds left of every sample, so that timer bars stay in order, and how long each lasts, in turn.
local LEFT, LASTS = 12, { 30, 15, 60, 20 }
-- The picture of an effect the game no longer has.
local UNKNOWN = id.Sprite.AIF_SEARCH_ICON_0

-- The bar of the part on stage, a src/options/previewstage one, as src/options/iconstrip draws it, on layer.
local function drawer(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  -- def is how src/elements/view draws a built-in bar, nil for an added one.
  local saved, def = ctx.saved, ctx.view.BUFF_ROWS[name]

  -- What the element draws by in place of its look's size and labels, and the border of each kind of debuff.
  local record, borders = { labels = {} }, {}
  local function drawBy(size)
    record.size = size
    for _, label in ipairs(tileicon.BUFF_LABELS) do
      record.labels[label.id] = bufficons.textSetting(saved, name, label.id)
    end
  end
  drawBy(bufficons.size(saved, name))

  local row = setmetatable({ name = name, align = "left", added = record, most = MOST }, { __index = def })
  local bar = {
    element = ctx.view.buffRow(layer, row, tooltip.NONE, ctx.buffInfo, function(...)
      return saved.buffTimerColour(...)
    end, function(sprite, entry)
      return saved.buffIcon(entry or sprite)
    end),
  }

  function bar.timers()
    return saved.buffTimers(name)
  end

  function bar.gaps(size)
    local timers, debuff = bar.timers(), def ~= nil and def.debuff
    local border = timerbars.tile(timers, "border", debuff)
    return buffrow.gaps(icontile.reach(layer, border, size, debuff), timers.iconBar)
  end

  function bar.icons()
    local look, size, texts = ctx.hudLook(), bufficons.size(saved, name), {}
    for _, entry in ipairs(stage.part.icons.list()) do
      local art = saved.buffIcon(entry)
      for _, label in ipairs(tileicon.BUFF_LABELS) do
        local setting = tileicon.label(art, label.id, bufficons.textSetting(saved, name, label.id))
        local points = label.id == "Time" and labels.timePoints(setting, look, size)
          or labels.points(setting, look, "small")
        texts[#texts + 1] = { setting = setting, points = points }
      end
    end
    return size, texts
  end

  -- What entry, the ith on the strip, shows. The second is near its end, and so is the one being set while it has a
  -- border of its own for that.
  local function sample(entry, i, picked)
    local full, art = LASTS[i % #LASTS + 1], saved.buffIcon(entry)
    return {
      sprite = bufficons.sprite(ctx, entry) or UNKNOWN,
      kind = savedbuffrows.debuffOf(entry),
      kept = def == nil and saved.keepsUp(entry),
      text = tostring(LEFT),
      left = LEFT,
      full = full,
      fill = LEFT / full,
      stacks = "3",
      highlight = i == 2 or entry == picked and art ~= nil and art.alertBorder ~= nil,
    }
  end

  function bar.show(entries, picked, w, h, per)
    local timers, models = util.copy(bar.timers()), {}
    timers.iconGrow, timers.iconsPer, timers.grow, timers.barsPer = "rightdown", per, "rightdown", per
    timers.width, timers.height, timers.match = w, h, false
    for i, entry in ipairs(entries) do
      models[i] = sample(entry, i, picked)
    end
    drawBy(timers.show == "bars" and bufficons.size(saved, name) or w)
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
