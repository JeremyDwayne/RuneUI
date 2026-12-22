-- The Cooldown manager's preview: the first abilities of a bar in one row, as its settings draw them, with a sample
-- of every label on the icon chosen.
local ammo = require("src/track/ammo")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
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

-- The tile model of the ith ability shown, on cooldown for a sample time or ready. chosen has a count of charges and a
-- running buff, or its cooldown for the label "seconds". A time hides an item's name, so an item shows none until its
-- "buff" label is changed.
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
    count = chosen and SAMPLE_COUNT or nil,
    ready = cooling == nil,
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

-- The index among models of the one with key, or of the first ability while that is Ammo in use, which samples none.
local function sampled(models, key)
  local first = nil
  for i, model in ipairs(models) do
    if model.key ~= ammo.KEY then
      if model.key == key then
        return i
      end
      first = first or i
    end
  end
  return first
end

-- A strip w by h at x, y on parent, for the page's deps. Returns show(group, models, styleName, key, label), which
-- draws the saved bar group with the tile models of its abilities in that style's look, key's icon among them showing
-- the samples for a change to its label.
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

  return function(group, models, styleName, key, label)
    local count = math.min(#models, (w - 20) // (group.size + group.gap))
    local tiles, chosen = {}, sampled(models, key)
    -- The icons that do not fit are left off the end, or the start for one past it.
    local skipped = math.max(0, (chosen or 0) - count)
    for i = 1, count do
      tiles[i] = sample(models[skipped + i], i, skipped + i == chosen, label)
    end
    local shown = savedgroups.bar(group)
    shown.perRow, shown.grow, shown.readyFlash = math.max(1, count), "down", false
    if shown.timers.show == "bars" then
      tiles = firstCooling(tiles, math.max(1, h // (shown.timers.height + 2)))
      shown.timers.grow = "down"
    end
    preview.setLook(style.look(saved.appearance(), styleName))
    preview.configure(shown, saved.tileColours())
    preview.update(tiles)
    local b, o = preview.bounds, preview.origin
    draw.pos(preview.layer, (w - 2 - b.w) // 2 - b.x - o.x, (h - 2 - b.h) // 2 - b.y - o.y)
  end
end

return cooldownpreview
