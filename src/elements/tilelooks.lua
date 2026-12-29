-- What each icon of a cooldown bar draws by: its bar's settings, or its own where the player changed it, each worked
-- out once for the look shown.
local cooldowntile = require("src/elements/cooldowntile")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local tileicon = require("src/settings/tileicon")

local tilelooks = {}

-- The looks of the icons of a bar on layer. artOf(key) gives the src/settings/tileicon record of how the player changed
-- an ability's icon, or nil, and may be left out. Each look is { art, styles, edged, text, unnamed }: that record, the
-- cooldowntile.styles or ownStyles it draws in and whether they need edge copies, and as a timer bar its
-- src/elements/timerlist labels, nil for its bar's, and whether its name is off. bar is that of an icon with no
-- changes.
function tilelooks.create(layer, artOf)
  local looks = { bar = nil }
  -- What the bar draws by, as restyle takes it, and the looks of the changed icons by their records.
  local shown, changed = nil, {}

  -- Starts again for new, the { display, look } cooldowntile.show takes. Runs again after a change to either or to an
  -- icon.
  function looks.restyle(new)
    shown, changed = new, {}
    local styles, edged = cooldowntile.styles(layer, shown.display, shown.look)
    looks.bar = { styles = styles, edged = edged }
  end

  -- The look of the icon that shows model, a src/track/cooldowns tile's.
  function looks.of(model)
    local art = artOf and artOf(model.key)
    if art == nil then
      return looks.bar
    end
    if changed[art] == nil then
      local bar = looks.bar.styles
      local own, edged = cooldowntile.ownStyles(layer, bar, art, shown.display, shown.look)
      local id = model.item and "itemName" or "name"
      local name = art.labels and art.labels[id]
      local text = { name = name and own[id] or bar.name, time = own.seconds, stacks = own.count }
      changed[art] = { art = art, styles = own, edged = edged, text = text, unnamed = name and not name.on }
    end
    return changed[art]
  end

  -- Whether the icons of models need edge copies, whether one among them can zoom, and whether one can have a ring.
  function looks.needs(models)
    local edged, clipped, ringed = looks.bar.edged, false, false
    for _, model in ipairs(models) do
      local by = looks.of(model)
      edged, clipped = edged or by.edged, clipped or tileicon.clips(by.art)
      ringed = ringed or cooldowntile.ringed(model, by.art)
    end
    return edged, clipped, ringed
  end

  -- How far the borders, the rings and the nudged labels of the first count of models reach past their icons.
  function looks.reach(models, count)
    local out = 0
    for i = 1, count do
      local by = looks.of(models[i])
      local border = icontile.reach(layer, by.styles.border, shown.display.size)
      out = math.max(out, border, by.styles.reach, cooldowntile.ringReach(layer, models[i], by.art))
    end
    return hudparts.whole(layer, out)
  end

  return looks
end

return tilelooks
