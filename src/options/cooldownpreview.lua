-- The Cooldown manager's preview: the first abilities of a bar in one row, as its settings draw them, with a sample
-- of every label on the icon chosen.
local ammo = require("src/track/ammo")
local controls = require("src/ui/controls")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local previewstrip = require("src/options/previewstrip")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")

local cooldownpreview = {}

-- The cooling tiles, every third from the first, by the seconds each has left, and how many each has come back, which
-- its bar shows filled.
local SAMPLE_SECONDS = { 24, 8, 71 }
local SAMPLE_BACK = 20
local SAMPLE_KEYS = { "Q", "W", "E", "R", "T", "F5", "F6" }
local SAMPLE_COUNT = "2"
-- 22 s of 30 left.
local SAMPLE_BUFF = { sprite = 0, text = "22", left = 22, full = 30, fill = 22 / 30 }

local NONE = {}

-- The tile model of the ith ability shown, on cooldown for a sample time or ready, every third ready one under the
-- global cooldown's swipe. chosen has a count and a running buff, or its cooldown alone for the label "seconds". A time
-- hides an item's name, so an item shows none until its "buff" label is changed.
local function sample(model, i, chosen, label)
  if model.key == ammo.KEY then
    return model
  end
  local running = chosen and label ~= "seconds" and (label == "buff" or not model.item)
  local cools = i % 3 == 1
  if chosen then
    cools = label == "seconds"
  end
  local cooling = cools and SAMPLE_SECONDS[i // 3 % #SAMPLE_SECONDS + 1] or nil
  return {
    key = model.key,
    name = model.name,
    initials = model.initials,
    icon = model.icon,
    item = model.item,
    short = model.short,
    keybind = SAMPLE_KEYS[(i - 1) % #SAMPLE_KEYS + 1],
    count = chosen and not cooling and SAMPLE_COUNT or nil,
    ready = cooling == nil,
    passive = i % 3 ~= 2,
    remaining = cooling,
    cooldown = cooling and cooling + SAMPLE_BACK,
    buff = running and SAMPLE_BUFF or nil,
  }
end

-- The first max of tiles that are cooling.
local function firstCooling(tiles, max)
  local cooling = {}
  for _, tile in ipairs(tiles) do
    if tile.remaining ~= nil and #cooling < max then
      cooling[#cooling + 1] = tile
    end
  end
  return cooling
end

-- The index of the icon among models that shows the samples: the chosen one, or the first ability in place of Ammo in
-- use, which takes none.
local function sampled(models, chosen)
  for i = 1, #models do
    if models[i].key ~= ammo.KEY and (i == chosen or models[chosen].key == ammo.KEY) then
      return i
    end
  end
end

-- The labels of the icons in tiles on group in look, as labels.strip takes them. ownOf(key) gives the settings an icon
-- has of its own, which go before the bar's.
local function drawnLabels(tiles, group, look, ownOf)
  local drawn = {}
  for _, tile in ipairs(tiles) do
    local own = ownOf(tile.key)
    for id, setting in pairs(group.labels) do
      -- An item shows its item name, and an ability its own.
      if id ~= (tile.item and "name" or "itemName") then
        setting = own[id] or setting
        local points = setting.size == "hud" and cooldowntile.points(id, group.size, look) or setting.size
        drawn[#drawn + 1] = { setting = setting, points = points }
      end
    end
  end
  return drawn
end

-- A strip w by h at x, y on parent, for the page's deps. Returns show(group, models, styleName, chosen, label), which
-- draws the saved bar group with the tile models of its abilities in that style's look, the icon at chosen among them
-- showing the samples for a change to its label.
function cooldownpreview.create(parent, x, y, w, h, deps)
  local saved = deps.saved
  local stage = controls.stage(parent, x, y, w, h)
  -- The page's tooltip for icons that know only their place on the stage.
  local tooltip = setmetatable({
    show = function(content, tx, ty, size)
      local px, py = deps.toScreen(x + 1 + tx, y + 1 + ty)
      deps.tooltip.show(content, px, py, size)
    end,
  }, { __index = deps.tooltip })
  -- Looked up on each call, as a profile switch replaces it.
  local preview = deps.view.cooldownGroup(stage, tooltip, nil, function(key)
    return saved.tileIcon(key)
  end)

  return function(group, models, styleName, chosen, label)
    local count = math.min(#models, (w - 20) // (group.size + group.gap))
    local tiles, at = {}, sampled(models, chosen)
    -- The icons that do not fit are left off the end, or the start for one past it.
    local skipped = math.max(0, (at or 0) - count)
    for i = 1, count do
      tiles[i] = sample(models[skipped + i], i, skipped + i == at, label)
    end
    local shown, look = savedgroups.bar(group), style.look(saved.appearance(), styleName)
    local above, below = 0, 0
    shown.perRow, shown.grow, shown.readyFlash = math.max(1, count), "centerdown", false
    if shown.timers.show == "bars" then
      tiles = firstCooling(tiles, math.max(1, h // (shown.timers.height + 2)))
      shown.timers.grow = "down"
    else
      local drawn = drawnLabels(tiles, group, look, function(key)
        local art = saved.tileIcon(key)
        return art and art.labels or NONE
      end)
      shown.size, above, below = labels.strip(drawn, group.size, h - 2)
    end
    preview.setLook(look)
    preview.configure(shown, saved.tileColours())
    preview.update(tiles, 0, previewstrip.GLOBAL)
    local b, o = preview.bounds, preview.origin
    draw.pos(preview.layer, (w - 2 - b.w) // 2 - b.x - o.x, above + (h - 2 - above - below - b.h) // 2 - b.y - o.y)
  end
end

return cooldownpreview
