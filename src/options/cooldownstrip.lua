-- The preview of a cooldown bar: its src/options/iconstrip, under the src/options/cooldownicons lists that pick which
-- of its lists of abilities shows, and a button that clears that one.
local ammo = require("src/track/ammo")
local buffmatch = require("src/track/buffmatch")
local controls = require("src/ui/controls")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local iconstrip = require("src/options/iconstrip")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tileicon = require("src/settings/tileicon")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")

local cooldownstrip = {}

-- How far in the lists are on their layer, which starts inside the strip's edge line, and their height.
local INSET, LIST_H = previewstage.EDGE - 1, previewstage.CONTROL_H
local CLEAR_W = 52
local KEYBINDS = { "Q", "W", "E", "R", "T", "F5", "F6" }
-- What the icon being set shows, or the first when none is: its effect running, a count and stacks.
local MAIN = {
  ready = true,
  passive = true,
  count = "2",
  buff = { text = "22", left = 22, full = 30, fill = 22 / 30 },
  stacks = { key = "necrosis", count = 8, max = 12, gold = 6, notch = 6 },
}
-- What the icon being set shows once its Cooldown text is what the player set last.
local COOLING =
  { ready = false, passive = true, remaining = 24, cooldown = 44, count = MAIN.count, stacks = MAIN.stacks }
-- What the others show in turn: cooling, ready under the global cooldown's wipe, an effect running out and ready.
local TURNS = {
  { ready = false, passive = true, remaining = 24, cooldown = 44 },
  { ready = true },
  { ready = true, passive = true, buff = { text = "4", left = 4, full = 30, fill = 4 / 30 }, upkeep = "ending" },
  { ready = true, passive = true },
}
-- How long each ability takes to cool, in turn, as timer bars, which all have as long left so that they stay in order.
local COOLS, LEFT = { 30, 44, 90 }, 24
local DEBUFF = { text = "18" }

-- The place among models of the one that shows MAIN: the one under key, or the first that is not Ammo in use, whose
-- icon is a sample already.
local function mainOf(models, keys, key)
  local first = nil
  for i, model in ipairs(models) do
    if model.key ~= ammo.KEY then
      first = first or i
      if keys[i] == key then
        return i
      end
    end
  end
  return first
end

-- What the ith model of a strip shows as an icon, isMain being whether it is the one that shows MAIN, setting the id of
-- the text the player set for it last, or nil, and locked whether the player cannot use its ability.
local function asIcon(model, i, isMain, setting, locked)
  -- The first icon mostly shows MAIN, so the turns start at the second.
  local state = TURNS[(i - 2) % #TURNS + 1]
  if locked then
    state = samplefight.LOCKED
  elseif isMain then
    state = setting == "seconds" and COOLING or MAIN
  end
  local tile = samplefight.tile(model, state)
  if tile ~= model then
    tile.keybind = KEYBINDS[(i - 1) % #KEYBINDS + 1]
    tile.debuff = buffmatch.DEBUFFS[model.key] and DEBUFF or nil
    -- A time takes the place of an item's name.
    if model.item and setting ~= "buff" then
      tile.buff = nil
    end
  end
  return tile
end

-- What it shows as a timer bar. Ammo in use has one here alone, so that it can be picked and taken off.
local function asBar(model, i, isMain)
  local cooling = util.copy(model)
  cooling.count = isMain and MAIN.count or nil
  cooling.remaining, cooling.cooldown = LEFT, COOLS[i % #COOLS + 1]
  return cooling
end

-- What shows on the bar of the part on stage, a src/options/previewstage one, with the ability kept under key the one
-- being set.
local function sample(stage, keys, key, asBars)
  local icons = stage.part.icons
  local models = icons.models(keys)
  local main, tiles = mainOf(models, keys, key), {}
  for i, model in ipairs(models) do
    if asBars then
      tiles[i] = asBar(model, i, i == main)
    else
      local setting = keys[i] == key and icons.textSet(key) or nil
      tiles[i] = asIcon(model, i, i == main, setting, icons.locked(keys[i]) or icons.gone(keys[i]))
    end
  end
  return tiles
end

-- That bar as src/options/iconstrip draws it, on layer.
local function drawer(layer, stage)
  local ctx, name = stage.ctx, stage.part.id
  local saved, icons = ctx.saved, stage.part.icons
  local bar = {
    element = ctx.view.cooldownBar(layer, tooltip.NONE, nil, function(key)
      return saved.tileIcon(key)
    end),
  }

  function bar.timers()
    return saved.cooldownBar(name).timers
  end

  function bar.gaps()
    local gap = saved.cooldownBar(name).gap
    return gap, gap
  end

  function bar.icons()
    local record, look, texts = saved.cooldownBar(name), ctx.hudLook(icons.style()), {}
    for _, model in ipairs(icons.models(icons.list())) do
      local art = saved.tileIcon(model.key)
      for id, setting in pairs(record.labels) do
        -- An item shows its item name, and an ability its own.
        if id ~= (model.item and "name" or "itemName") then
          setting = tileicon.label(art, id, setting)
          local points = setting.size == "hud" and cooldowntile.points(id, record.size, look) or setting.size
          texts[#texts + 1] = { setting = setting, points = points }
        end
      end
    end
    return record.size, texts
  end

  function bar.show(keys, key, w, h, per)
    -- A new record of the bar's settings, so that nothing the preview sets here is saved.
    local record = savedcooldownbars.bar(saved.cooldownBar(name))
    local timers, asBars = record.timers, record.timers.show == "bars"
    timers.grow, timers.barsPer, timers.width, timers.height = "rightdown", per, w, h
    record.size, record.perRow, record.grow = asBars and record.size or w, per, "rightdown"
    record.abilities, record.readyFlash = "all", false
    bar.element.setLook(ctx.hudLook(icons.style()))
    bar.element.configure(record)
    bar.element.update(sample(stage, keys, key, asBars), 0, samplefight.GLOBAL)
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
  local lists = {}
  for i, picker in ipairs(part.icons.pickers) do
    local x, w = left(i), left(i + 1) - grid.GAP - left(i)
    lists[i] = controls.choices(stage.over, x, INSET, w, LIST_H, picker.choices, picker.set)
  end
  local clear = controls.button(stage.over, "Clear", 0, INSET, CLEAR_W, LIST_H, "dark", function()
    ctx.confirm({
      title = "Clear " .. part.label .. "?",
      body = part.icons.clear.body,
      confirmLabel = "Clear",
      onConfirm = part.icons.clear.run,
    })
  end)
  return {
    show = function(icon)
      strip.show(icon)
      local shown = 0
      for i, picker in ipairs(part.icons.pickers) do
        lists[i].show(picker.get())
        draw.set(lists[i].list, "hidden", not picker.shows())
        shown = picker.shows() and shown + 1 or shown
      end
      clear.group.place(left(shown + 1), INSET)
    end,
    follow = strip.follow,
    cancel = strip.cancel,
    close = strip.close,
  }
end

return cooldownstrip
