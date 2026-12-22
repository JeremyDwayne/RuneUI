-- The Cooldown manager's preview: the first abilities of a bar in one row, as its settings draw them.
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
-- The tiles' keybinds, and the tile showing a count of charges.
local SAMPLE_KEYS = { "Q", "W", "E", "R", "T", "F5", "F6" }
local SAMPLE_COUNT = 3
-- The running buff the first icon shows, 22 s of 30 left.
local SAMPLE_BUFF = { sprite = 0, text = "22", left = 22, full = 30, fill = 22 / 30 }

-- The tile model of the ith ability shown, on cooldown for a sample time or ready.
local function sample(model, i)
  if model.key == ammo.KEY then
    return model
  end
  local cooling = i % 3 == 1 and SAMPLE_SECONDS[i // 3 % #SAMPLE_SECONDS + 1] or nil
  return {
    key = model.key,
    name = model.name,
    initials = model.initials,
    icon = model.icon,
    keybind = SAMPLE_KEYS[(i - 1) % #SAMPLE_KEYS + 1],
    count = i == SAMPLE_COUNT and "2" or nil,
    ready = cooling == nil,
    remaining = cooling,
    cooldown = cooling and cooling + SAMPLE_BACK,
    buff = i == 1 and SAMPLE_BUFF or nil,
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

-- A strip w by h at x, y on parent, for the page's deps. Returns show(group, models, styleName), which draws the
-- saved bar group with the tile models of its abilities in that style's look.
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

  return function(group, models, styleName)
    local count = math.min(#models, (w - 20) // (group.size + group.gap))
    local tiles = {}
    for i = 1, count do
      tiles[i] = sample(models[i], i)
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
