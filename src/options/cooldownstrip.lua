-- The preview of a cooldown bar: its src/options/iconstrip, under the src/options/cooldownicons lists that pick which
-- of its lists of abilities shows, a button that clears that one and one that copies an action bar to it.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local iconstrip = require("src/options/iconstrip")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")

local cooldownstrip = {}

-- How far in the lists are on their layer, which starts inside the strip's edge line, and their height.
local INSET, LIST_H = previewstage.EDGE - 1, previewstage.CONTROL_H
local CLEAR_W, COPY_W = 52, 118
-- What an icon shows: its ability ready, with nothing running.
local READY = { ready = true }
-- How long each ability takes to cool, in turn, as timer bars, which all have as long left so that they stay in order.
local COOLS, LEFT = { 30, 44, 90 }, 24

-- What the ith model shows as a timer bar. Ammo in use has one here alone, so that it can be picked and taken off.
local function asBar(model, i)
  local cooling = util.copy(model)
  cooling.count, cooling.remaining, cooling.cooldown = nil, LEFT, COOLS[i % #COOLS + 1]
  return cooling
end

-- What shows for keys, the abilities on a bar whose part has icons.
local function sample(icons, keys, asBars)
  local tiles = icons.models(keys)
  for i, model in ipairs(tiles) do
    local locked = icons.locked(keys[i]) or icons.gone(keys[i])
    tiles[i] = asBars and asBar(model, i) or samplefight.tile(model, locked and samplefight.LOCKED or READY)
  end
  return tiles
end

-- That bar as src/options/iconstrip draws it, on layer.
local function drawer(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  local saved, icons = ctx.saved, stage.part.icons
  local bar = {
    element = ctx.view.cooldownBar(layer, tooltip.NONE, nil, function(key)
      return iconstrip.art(saved.tileIcon(key), saved.cooldownBar(name).timers.show == "bars")
    end),
  }

  function bar.timers()
    return saved.cooldownBar(name).timers
  end

  function bar.gap()
    return saved.cooldownBar(name).gap
  end

  function bar.gaps(_, gap)
    return gap, gap
  end

  function bar.size()
    return saved.cooldownBar(name).size
  end

  function bar.show(keys, w, h, per, gap)
    -- A new record of the bar's settings, so that nothing the preview sets here is saved.
    local record = savedcooldownbars.bar(saved.cooldownBar(name))
    local timers, asBars = record.timers, record.timers.show == "bars"
    timers.grow, timers.barsPer, timers.width, timers.height = "rightdown", per, w, h
    record.size, record.gap, record.perRow, record.grow = asBars and record.size or w, gap, per, "rightdown"
    record.abilities, record.readyFlash = "all", false
    record.labels = iconstrip.labels(record.labels, asBars)
    bar.element.setLook(ctx.hudLook(icons.style()))
    bar.element.configure(record)
    bar.element.update(sample(icons, keys, asBars), 0)
  end

  return bar
end

-- Where the ith list starts, in line with the controls of the page.
local function left(i)
  return math.max(INSET, (i - 1) * grid.STEP - 1)
end

function cooldownstrip.create(layer, stage)
  local ctx, part = stage.ctx, stage.part
  local strip = iconstrip.create(layer, stage, drawer(layer, stage))
  local clear = controls.button(stage.over, "Clear", 0, INSET, CLEAR_W, LIST_H, "dark", function()
    ctx.confirm({
      title = "Clear " .. part.label .. "?",
      body = part.icons.clear.body,
      confirmLabel = "Clear",
      onConfirm = part.icons.clear.run,
    })
  end)
  local copy = controls.button(stage.over, "Copy action bar", 0, INSET, COPY_W, LIST_H, "dark", function()
    ctx.find(part.icons.find(true))
  end)
  -- After what they open over.
  local lists = {}
  for i, picker in ipairs(part.icons.pickers) do
    local x, right = left(i), math.min(left(i + 1) - grid.GAP, stage.w - INSET)
    lists[i] = controls.choices(stage.over, x, INSET, right - x, LIST_H, picker.choices, picker.set)
  end
  return {
    show = function(icon)
      strip.show(icon)
      local shown = 0
      for i, picker in ipairs(part.icons.pickers) do
        lists[i].show(picker.get())
        draw.set(lists[i].list, "hidden", not picker.shows())
        shown = picker.shows() and shown + 1 or shown
      end
      -- After the lists, or at the start of the line under them.
      local x, y = stage.down > 0 and INSET or left(shown + 1), INSET + stage.down
      clear.group.place(x, y)
      copy.group.place(x + CLEAR_W + grid.GAP, y)
    end,
    cancel = strip.cancel,
    close = strip.close,
  }
end

return cooldownstrip
