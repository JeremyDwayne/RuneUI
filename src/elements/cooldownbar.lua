-- A cooldown bar: a grid of ability tiles that shows which are ready, how long the others take, and what their effects
-- have left, as its src/settings/savedcooldownbars record and the src/settings/style look say. While the record's
-- src/settings/timerbars part shows bars, it is instead a src/elements/timerlist of the abilities that are cooling.
local cooldownbar = {}

local alerts = require("src/settings/alerts")
local buffmatch = require("src/track/buffmatch")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local hudparts = require("src/elements/hudparts")
local ids = require("src/data/ids")
local layout = require("src/lib/layout")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tilelooks = require("src/elements/tilelooks")
local tilepool = require("src/elements/tilepool")
local timerbars = require("src/settings/timerbars")
local timerlist = require("src/elements/timerlist")
local set = draw.set
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- How often, in seconds, the light on running buffs' borders moves.
local LIGHT_STEP = 0.04
-- The models of a bar that shows none, and its layers while the client has no room for them.
local NONE = {}

-- Whether a bar set to show abilities, "all", "ready" or "cooling", shows model.
local function wanted(abilities, model)
  return abilities == "all" or (abilities == "ready") == (model.ready == true)
end

-- What model shows, for telling whether a tile still shows it. Ammo in use keeps one key whatever the ammo, so its name
-- counts.
local function shownBy(model)
  return model.name or model.key
end

-- Empties sprites, a table with buff sprites as keys, in place.
local function empty(sprites)
  for sprite in pairs(sprites) do
    sprites[sprite] = nil
  end
end

-- Starts a tile's flash when its effect kept up, in state upkeep, nears its end or goes, in the colour its icon, by
-- art, its src/settings/tileicon record or nil, or the bar has for that, or when its ability, the one it last showed,
-- has just come off cooldown, where the bar asks for it. shown is what the tiles draw by, and upkeeps what flash.due
-- keeps.
local function flashTile(parts, model, art, upkeep, shown, upkeeps)
  local display = shown.display
  local rgb = flash.due(upkeeps, model.key, upkeep)
    and alerts.of("alertFlash", true, art, display.timers, shown.look.alerts)
  local back = model.ready and parts.cooling == shownBy(model) and not cooldowntile.greyed(model, shown)
  if rgb or display.readyFlash and back then
    flash.start(parts, rgb or draw.COLOURS.highlight)
  elseif not model.ready and upkeep ~= "ending" then
    flash.stop(parts)
  end
  parts.cooling = not model.ready and shownBy(model) or nil
end

-- The sprite of the buff whose time or count the tile of model shows, its effect kept up in state upkeep, or nil. One
-- marked missing on its tile, such as the spirits' tracker, is not needed in its row either. A potion's is, as only the
-- row warns before it runs out.
local function shownBuff(model, upkeep, display, styles)
  if not styles.buff.on or ids.isItem(model.key) then
    return nil
  elseif model.buff ~= nil and display.buffStyle ~= "off" then
    return model.buff.sprite
  end
  return upkeep == "missing" and buffmatch.DEBUFFS[model.key] == nil and model.icon or nil
end

-- What the tooltip of model's tile reads on a bar that draws by shown, left being the seconds the tile shows.
local function tooltipOf(model, left, info, shown)
  local cooling = not model.locked and not model.ready
  local state = model.locked and "Not unlocked"
    or cooldowntile.greyed(model, shown) and "Not on an action bar"
    or "Ready"
  local pressed, rgb = shown.display.revolution and model.revolution, shown.look.highlights.revolution.rgb
  return {
    icon = model.icon,
    title = model.name,
    left = model.keybind and ("Key " .. model.keybind) or nil,
    right = cooling and left .. "s" or state,
    timed = cooling,
    under = model.cooldown and (model.cooldown .. "s cooldown") or nil,
    info = info,
    key = pressed and { { rgb = rgb, label = "Revolution presses it, slot " .. pressed } } or nil,
  }
end

-- Shows the cooling abilities among models as timer bars on list, a src/elements/timerlist, x pixels into its layer, in
-- their looks, a src/elements/tilelooks, and by shown, what the bar draws by. settings is a table filled again on each
-- call. Returns whether the bounds or origin moved and how many bars it shows.
local function showList(list, settings, models, shown, looks, x)
  local n = 0
  for i, model in ipairs(models) do
    if model.remaining ~= nil then
      n = n + 1
      local e, by = list.entry(n), looks.of(model)
      local named = shown.display.timers.name and not by.unnamed
      e.art, e.labels = by.art, by.text
      e.icon = by.art and by.art.icon or model.icon
      e.name = named and (by.art and by.art.text or model.name) or nil
      e.stacks, e.rank = model.count, i
      e.left, e.full, e.cooling = model.remaining, model.cooldown, true
    end
  end
  local s, t, styles = settings, shown.display.timers, looks.bar.styles
  s.t, s.look, s.rgb = t, shown.look, timerbars.rgb(t.colour, "cooldown")
  s.background, s.border = styles.background, styles.border
  s.x, s.y, s.capacity, s.since = x, 0, math.max(1, #models), shown.since
  s.text.name, s.text.time, s.text.stacks = styles.name, styles.seconds, styles.count
  return list.show(n, s), n
end

-- A cooldown bar on root, showing nothing until its first update. Hovering a tile shows its src/ui/tooltip, with the
-- description describe(model) gives, and artOf(key) returns the src/settings/tileicon record of how the player changed
-- an ability's icon, or nil; both may be left out. bounds spans the shown tiles from the bar's place, or least tiles
-- when it shows fewer, or one when it shows none while roomy is true, and shownBuffs holds as keys the buff sprites
-- whose time or count a tile shows.
function cooldownbar.create(root, tooltip, describe, artOf)
  local layer = draw.new(ui.Layer, root)
  -- What the tiles draw by; see cooldowntile.show.
  local shown = { display = savedcooldownbars.bar(), look = DEFAULT_LOOK, since = 0, clock = 0 }
  shown.size = shown.display.size
  -- The width bar.fit gave a line of the bar, or nil, and bar.conceal's room while the bar is hidden, false for none.
  local fitted, kept = nil, nil
  local current = NONE
  -- The tiles in use, whether step has any to move, and the keybind pressed.
  local count, moving = 0, false
  local pressed = nil
  local bar = { layer = layer, inUse = true, shownBuffs = {}, least = 0, roomy = false }
  bar.bounds, bar.origin = { x = 0, y = 0, w = 0, h = 0 }, { x = 0, y = 0 }
  local looks = tilelooks.create(layer, artOf)
  -- The step the light on running buffs' borders was last drawn at.
  local lightAt = 0
  -- The src/track/bufftimes upkeep state each ability's effect kept up last had, by its key; see flash.due.
  local upkeeps = {}
  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = { text = {} }

  local pool
  local function showTooltip(i)
    local model, tile = current[i], pool.tiles[i]
    if model == nil or not tile.visible or layer.hidden then
      tooltip.hide()
      return
    end
    local content = tooltipOf(model, tile.secondsShown, describe and describe(model), shown)
    tooltip.show(content, layer, tile.x, tile.y, tile.size)
  end
  pool = tilepool.create(layer, tooltip, showTooltip, function()
    return shown.display.swipe
  end)
  local tiles = pool.tiles

  local function showPressed()
    for i, parts in ipairs(tiles) do
      local keybind = i <= count and parts.visible and current[i].keybind or nil
      cooldowntile.showPressed(parts, keybind == pressed and pressed or nil, shown.look.highlights.queued.rgb)
    end
  end

  -- Lights the tiles with keybind until the next press, nil for none.
  function bar.press(keybind)
    if keybind ~= pressed then
      pressed = keybind
      showPressed()
    end
  end

  -- The grid of n tiles filling w, or for nil at their own size.
  local function grid(n, w)
    local display = shown.display
    n = bar.roomy and math.max(1, n) or n
    local size, gap, per, grow = display.size, display.gap, display.perRow, display.grow
    return layout.grid(n, size, gap, per, grow, layout.BASE_TILES, bar.least, w)
  end

  -- The grid of n tiles, with their labels sized for it.
  local function sized(n)
    local g, display = grid(n, fitted), shown.display
    shown.step = layout.across(n, display.perRow, display.grow) > 1 and g.stepX or nil
    if g.w ~= shown.size then
      shown.size = g.w
      looks.restyle(shown)
    end
    return g
  end

  -- How wide each timer bar is, or while the bar shows icons each of those.
  function bar.width()
    local t = shown.display.timers
    if t.show ~= "bars" then
      return shown.size
    end
    return fitted and timerlist.each(t, fitted) or t.width
  end

  -- Hides every tile, as for a hidden bar or one that shows timer bars.
  local function hideTiles()
    if count > 0 then
      for _, parts in ipairs(tiles) do
        cooldowntile.hide(parts)
      end
    end
    count, moving = 0, false
    pool.hover.clear()
  end

  -- Shows the current models that are cooling as timer bars, centred on the icons' axis at any width, and hides the
  -- bar while none is. Returns whether the bounds or origin moved.
  local function updateList()
    hideTiles()
    list = list or timerlist.create(bar)
    barSettings.width = bar.width()
    local x = (grid(0).roomW - barSettings.width) // 2
    local moved, n = showList(list, barSettings, current, shown, looks, x)
    set(layer, "hidden", n == 0)
    return moved
  end

  -- Hides the bar in place of an update, keeping the room of room tiles, or for nil none, which leaves a point in the
  -- middle of its place, so what hangs from it moves up and not sideways. Returns whether bounds changed.
  function bar.conceal(room)
    bar.inUse, kept = room ~= nil, room or false
    set(layer, "hidden", true)
    if list ~= nil then
      list.hide()
    end
    hideTiles()
    current = NONE
    flash.forget(upkeeps, current, 0, "key")
    empty(bar.shownBuffs)
    showPressed()
    if shown.display.timers.show == "bars" and room ~= nil then
      return updateList()
    end
    local b = grid(room or 0, fitted).bounds
    if room == nil then
      return hudparts.setBounds(bar, b.x + b.w // 2, b.y, 0, 0)
    end
    return hudparts.setBounds(bar, b.x, b.y, b.w, b.h)
  end

  local function showTile(parts, model)
    local by = looks.of(model)
    cooldowntile.show(parts, model, shown, by.styles, by.art)
  end

  -- Resolves the labels' styles for the display and look shown, building every tile again when their labels
  -- cannot take the edge the look needs, or hold copies they no longer need, and when the wipe was turned on or off.
  -- Returns whether bounds changed.
  local function restyle()
    shown.size = grid(kept or #current, fitted).w
    looks.restyle(shown)
    return pool.restyle((looks.needs(current))) and bar.update(current, shown.since, shown.global)
  end

  -- Takes the src/settings/savedcooldownbars record the bar shows, which it reads from then on. Call it again after a
  -- change to it. Returns whether bounds changed.
  function bar.configure(record)
    shown.display = record
    return restyle()
  end

  -- Shows src/track/cooldowns tile models read since seconds after the server tick. global is the global cooldown
  -- running then, or nil: { start, remaining, length, still }, start telling one from the next and still holding its
  -- wipe in place. With none to draw, as while all are ready on a bar of those on cooldown, it hides in its place.
  -- Returns whether bounds changed.
  function bar.update(models, since, global)
    bar.inUse, kept = true, nil
    current = models
    shown.since, shown.global = since or 0, global
    local display, shownBuffs = shown.display, bar.shownBuffs
    empty(shownBuffs)
    if display.timers.show == "bars" then
      return updateList()
    end
    if list ~= nil then
      list.hide()
    end
    local g = sized(#models)
    pool.need(looks.needs(models))
    count, moving = pool.build(#models), false
    -- The ability last marked queued, and whether no tile shows.
    local queued, bare = false, true
    g = count < #models and sized(count) or g
    layout.widen(g, looks.reach(models, count))
    for _, each in pairs(pool.layers or NONE) do
      draw.size(each, g.layerW, g.layerH)
    end
    local b = g.bounds
    local moved = hudparts.setBounds(bar, b.x, b.y, b.w, b.h)
    moved = hudparts.setOrigin(bar, g.originX, g.originY) or moved
    for i, parts in ipairs(tiles) do
      local model = i <= count and models[i] or nil
      if model == nil or not wanted(display.abilities, model) then
        cooldowntile.hide(parts)
        -- A bar that shows only ready tiles still flashes one as it appears.
        parts.cooling = model ~= nil and not model.ready and shownBy(model) or nil
      else
        parts.visible, bare = true, false
        parts.x, parts.y = layout.at(g, i)
        -- An ability with two tiles, as a conjure and its command are, is marked queued once.
        parts.queued = model.queued == true and model.acting ~= queued
        queued = parts.queued and model.acting or queued
        showTile(parts, model)
        local upkeep = cooldowntile.upkeep(model, display)
        local by = looks.of(model)
        flashTile(parts, model, by.art, upkeep, shown, upkeeps)
        local sprite = shownBuff(model, upkeep, display, by.styles)
        if sprite ~= nil then
          shownBuffs[sprite] = true
        end
        moving = moving or cooldowntile.moves(parts)
      end
    end
    set(layer, "hidden", bare)
    flash.forget(upkeeps, models, count, "key")
    if pool.hover.index ~= nil then
      showTooltip(pool.hover.index)
    end
    showPressed()
    return moved
  end

  -- Makes a line of the bar w wide by the size of its icons or timer bars, or for nil each its own size.
  function bar.fit(w)
    if w == fitted then
      return
    end
    fitted = w
    if kept ~= nil then
      bar.conceal(kept or nil)
    else
      bar.update(current, shown.since, shown.global)
    end
  end

  -- The box in the layer of the icon or timer bar of model i, { x, y, w, h }, or nil for one the client had no room
  -- for. Timer bars take the models' order only while each has as long left.
  function bar.box(i)
    if shown.display.timers.show == "bars" then
      return list.box(i)
    elseif i <= count then
      return { x = tiles[i].x, y = tiles[i].y, w = shown.size, h = shown.size }
    end
  end

  -- Forgets which abilities were cooling and which effects were ending, so the next update flashes none, as after a
  -- weapon swap.
  function bar.settle()
    flash.forget(upkeeps, current, 0, "key")
    for _, parts in ipairs(tiles) do
      parts.cooling = nil
    end
  end

  -- Destroys the tiles, for the next update to build only those it shows, as after one that showed more than the bar
  -- does in play.
  function bar.release()
    pool.drop()
    current, count, moving = NONE, 0, false
  end

  -- Lets the next update ask again for tiles the client refused, as once another bar has made room.
  bar.retry = pool.retry

  -- Restyles the tiles for a src/settings/style look. Returns false, as it moves no bounds.
  function bar.setLook(newLook)
    if newLook == shown.look then
      return false
    end
    shown.look = newLook
    restyle()
    if shown.display.timers.show == "bars" then
      updateList()
      return false
    end
    for i = 1, count do
      if tiles[i].visible then
        showTile(tiles[i], current[i])
      end
    end
    showPressed()
    return false
  end

  -- Counts the cooling tiles down since seconds after the server tick, and plays flashes and lights on by seconds.
  -- Returns at once while nothing moves.
  function bar.step(since, seconds)
    if list ~= nil then
      list.step(since, seconds)
    end
    if not moving then
      return
    end
    shown.clock = (shown.clock + (seconds or 0)) % cooldowntile.LAP
    local lightMoves = shown.clock // LIGHT_STEP ~= lightAt
    lightAt = shown.clock // LIGHT_STEP
    moving = false
    for i = 1, count do
      if cooldowntile.step(tiles[i], since, seconds, lightMoves and shown.clock or nil) and pool.hover.index == i then
        showTooltip(i)
      end
      moving = moving or cooldowntile.moves(tiles[i])
    end
  end

  restyle()

  function bar.destroy()
    pool.hover.clear()
    draw.destroy(layer)
  end

  return bar
end

return cooldownbar
