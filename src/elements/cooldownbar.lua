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

-- Starts a tile's flash when its effect kept up, in state upkeep, nears its end or goes, in the colour the bar has for
-- that, or when its ability, the one it last showed, has just come off cooldown, where the bar asks for it. shown is
-- what the tiles draw by, and upkeeps what flash.due keeps.
local function flashTile(parts, model, upkeep, shown, upkeeps)
  local display = shown.display
  local rgb = flash.due(upkeeps, model.key, upkeep)
    and alerts.of("alertFlash", true, nil, display.timers, shown.look.alerts)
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
-- call. Returns whether the bounds or origin moved.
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
  return list.show(n, s)
end

-- A cooldown bar on root, showing nothing until its first update. Hovering a tile shows its src/ui/tooltip, with the
-- description describe(model) gives, and artOf(key) returns the src/settings/tileicon record of how the player changed
-- an ability's icon, or nil; both may be left out. bounds spans the shown tiles from the bar's place, or least tiles
-- when it shows fewer, or one when it shows none while roomy is true, and shownBuffs holds as keys the buff sprites
-- whose time or count a tile shows.
function cooldownbar.create(root, tooltip, describe, artOf)
  local layer = draw.new(ui.Layer, root)
  -- The cooldowntile.layers its tiles build on, nil until the client has room for them, and the tiles built so far.
  local layers, tiles = nil, {}
  -- What the tiles draw by; see cooldowntile.show.
  local shown = { display = savedcooldownbars.bar(), look = DEFAULT_LOOK, since = 0, clock = 0 }
  local current = NONE
  -- The tiles in use, whether step has any to move, and the keybind pressed.
  local count, moving = 0, false
  local pressed = nil
  local bar = { layer = layer, inUse = true, shownBuffs = {}, least = 0, roomy = false }
  bar.bounds, bar.origin = { x = 0, y = 0, w = 0, h = 0 }, { x = 0, y = 0 }
  -- The number of tiles asked for when the client last refused one, so a full pool is tried again only for another.
  local refusedFor = nil
  local looks = tilelooks.create(layer, artOf)
  -- Whether the tiles' labels are built with edge copies, which a look among them needs, whether their icons can zoom,
  -- which takes a layer each, from the first shown that does, and whether they can have a ring, from the first prayer.
  local edged, clipped, ringed = false, false, false
  -- The step the light on running buffs' borders was last drawn at.
  local lightAt = 0
  -- The src/track/bufftimes upkeep state each ability's effect kept up last had, by its key; see flash.due.
  local upkeeps = {}
  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = { text = {} }

  local function showTooltip(i)
    local model = current[i]
    if model == nil or not tiles[i].visible or layer.hidden then
      tooltip.hide()
      return
    end
    local content = tooltipOf(model, tiles[i].secondsShown, describe and describe(model), shown)
    tooltip.show(content, layer, tiles[i].x, tiles[i].y, tiles[i].size)
  end

  local hover = tooltip.hover({}, showTooltip)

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

  local function grid(n)
    local display = shown.display
    n = bar.roomy and math.max(1, n) or n
    return layout.grid(n, display.size, display.gap, display.perRow, display.grow, layout.BASE_TILES, bar.least)
  end

  -- Hides every tile, as for a hidden bar or one that shows timer bars.
  local function hideTiles()
    if count > 0 then
      for _, parts in ipairs(tiles) do
        cooldowntile.hide(parts)
      end
    end
    count, moving = 0, false
    hover.clear()
  end

  -- Shows the current models that are cooling as timer bars, centred on the icons' axis. Returns whether the bounds or
  -- origin moved.
  local function updateList()
    hideTiles()
    list = list or timerlist.create(bar)
    local x = (grid(0).roomW - shown.display.timers.width) // 2
    return showList(list, barSettings, current, shown, looks, x)
  end

  -- Hides the bar in place of an update, keeping the room of room tiles, or for nil none, which leaves a point in the
  -- middle of its place, so what hangs from it moves up and not sideways. Returns whether bounds changed.
  function bar.conceal(room)
    bar.inUse = room ~= nil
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
    local b = grid(room or 0).bounds
    if room == nil then
      return hudparts.setBounds(bar, b.x + b.w // 2, b.y, 0, 0)
    end
    return hudparts.setBounds(bar, b.x, b.y, b.w, b.h)
  end

  -- Builds tiles up to n, or as many as the client allows, and returns how many of the n there are.
  local function build(n)
    if refusedFor ~= n then
      refusedFor = nil
    end
    while #tiles < n and refusedFor == nil do
      layers = layers or cooldowntile.layers(layer)
      local parts = layers and cooldowntile.create(layers, edged, clipped, shown.display.swipe, ringed)
      if parts == nil then
        refusedFor = n
      else
        tiles[#tiles + 1] = parts
        hover.add(parts)
      end
    end
    return math.min(n, #tiles)
  end

  local function showTile(parts, model)
    local by = looks.of(model)
    cooldowntile.show(parts, model, shown, by.styles, by.art)
  end

  -- Destroys every tile, for the next update to build again with what a new text edge, a zoomed icon or a prayer needs.
  local function dropTiles()
    for _, parts in ipairs(tiles) do
      cooldowntile.destroy(parts)
    end
    tiles = {}
    hover.clear()
    hover = tooltip.hover({}, showTooltip)
    refusedFor = nil
  end

  -- Resolves the labels' styles for the display and look shown, building every tile again when their labels
  -- cannot take the edge the look needs, or hold copies they no longer need, and when the wipe was turned on or off.
  -- Returns whether bounds changed.
  local function restyle()
    looks.restyle(shown)
    edged = looks.needs(current)
    if #tiles > 0 and (tiles[1].edged ~= edged or (tiles[1].swipe ~= nil) ~= shown.display.swipe) then
      dropTiles()
      return bar.update(current, shown.since, shown.global)
    end
    return false
  end

  -- Takes the src/settings/savedcooldownbars record the bar shows, which it reads from then on. Call it again after a
  -- change to it. Returns whether bounds changed.
  function bar.configure(record)
    shown.display = record
    return restyle()
  end

  -- Shows src/track/cooldowns tile models read since seconds after the server tick. global is the global cooldown
  -- running then, or nil: { start, remaining, length, still }, start telling one from the next and still holding its
  -- wipe in place. Returns whether bounds changed.
  function bar.update(models, since, global)
    bar.inUse = true
    set(layer, "hidden", false)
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
    local edges, clips, rings = looks.needs(models)
    if edges and not edged or clips and not clipped or rings and not ringed then
      edged, clipped, ringed = edged or edges, clipped or clips, ringed or rings
      dropTiles()
    end
    count, moving = build(#models), false
    -- The ability last marked queued.
    local queued = false
    local g = layout.widen(grid(count), looks.reach(models, count))
    for _, each in pairs(layers or NONE) do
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
        parts.visible = true
        parts.x, parts.y = layout.at(g, i)
        -- An ability with two tiles, as a conjure and its command are, is marked queued once.
        parts.queued = model.queued == true and model.acting ~= queued
        queued = parts.queued and model.acting or queued
        showTile(parts, model)
        local upkeep = cooldowntile.upkeep(model, display)
        flashTile(parts, model, upkeep, shown, upkeeps)
        local sprite = shownBuff(model, upkeep, display, looks.of(model).styles)
        if sprite ~= nil then
          shownBuffs[sprite] = true
        end
        moving = moving or cooldowntile.moves(parts)
      end
    end
    flash.forget(upkeeps, models, count, "key")
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    showPressed()
    return moved
  end

  -- The box in the layer of the icon or timer bar of model i, { x, y, w, h }, or nil for one the client had no room
  -- for. Timer bars take the models' order only while each has as long left.
  function bar.box(i)
    if shown.display.timers.show == "bars" then
      return list.box(i)
    elseif i <= count then
      return { x = tiles[i].x, y = tiles[i].y, w = shown.display.size, h = shown.display.size }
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
    dropTiles()
    current, count, moving = NONE, 0, false
  end

  -- Lets the next update ask again for tiles the client refused, as once another bar has made room.
  function bar.retry()
    refusedFor = nil
  end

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
      if cooldowntile.step(tiles[i], since, seconds, lightMoves and shown.clock or nil) and hover.index == i then
        showTooltip(i)
      end
      moving = moving or cooldowntile.moves(tiles[i])
    end
  end

  restyle()

  function bar.destroy()
    hover.clear()
    draw.destroy(layer)
  end

  return bar
end

return cooldownbar
