-- A cooldown bar: a grid of ability tiles that shows which are ready, how long the others take, and what their
-- effects have left, as its src/settings/savedgroups record and the src/settings/style look say. While the record's
-- src/settings/timerbars part shows bars, it is instead a src/elements/timerlist of the abilities that are cooling.
local cooldowngroup = {}

local alerts = require("src/settings/alerts")
local buffmatch = require("src/track/buffmatch")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local layout = require("src/lib/layout")
local savedgroups = require("src/settings/savedgroups")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local timerlist = require("src/elements/timerlist")
local set = draw.set
local screenPos = hudparts.screenPos
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- How often, in seconds, the light on running buffs' borders moves.
local LIGHT_STEP = 0.04
-- The models of a group concealed while it shows bars, which keeps one bar's room.
local NO_MODELS = {}

-- Whether a group set to show abilities, "all", "ready" or "cooling", shows model.
local function wanted(abilities, model)
  return abilities == "all" or (abilities == "ready") == (model.ready == true)
end

-- A cooldown bar on root, showing nothing until its first update. Hovering a tile shows its src/ui/tooltip, with the
-- description describe(model) gives, and artOf(key) returns the src/settings/tileicon record of how the player changed
-- an ability's icon, or nil; both may be left out. bounds spans the shown tiles from the bar's place, or least tiles
-- when it shows fewer, or one when it shows none while roomy is true, and shownBuffs holds as keys the buff sprites
-- whose time or count a tile shows.
function cooldowngroup.create(root, tooltip, describe, artOf)
  local layer = draw.new(ui.Layer, root)
  local tiles = {}
  -- What every bar's icons take, or nil for the defaults, and what the tiles draw by; see cooldowntile.show.
  local all = nil
  local shown = { display = savedgroups.bar(), look = DEFAULT_LOOK, since = 0, clock = 0 }
  local current = {}
  -- The tiles in use, whether step has any to move, and the keybind pressed.
  local count, moving = 0, false
  local pressed = nil
  local group = {
    layer = layer,
    bounds = { x = 0, y = 0, w = 0, h = 0 },
    origin = { x = 0, y = 0 },
    inUse = true,
    shownBuffs = {},
    least = 0,
    roomy = false,
  }
  -- The number of tiles asked for when the client last refused one, so a full pool is tried again only for another.
  local refusedFor = nil
  -- Whether the tiles' labels are built with edge copies, which the bar's own settings need in the look shown, or an
  -- icon's.
  local edged, barEdged = false, false
  -- What each icon the player changed draws by, { art, styles, own, edged, text, unnamed } by key: its
  -- cooldowntile.ownStyles for the record and the bar's styles they were worked out from, and as a timer bar its
  -- src/elements/timerlist labels and whether it hides its name.
  local ownStyles = {}
  -- The step the light on running buffs' borders was last drawn at.
  local lightAt = 0
  -- The src/track/auras upkeep state each ability's effect kept up last had, by its key; see flash.due.
  local upkeeps = {}
  -- Whether the tiles' icons can zoom, which takes a layer each, from the first shown that does.
  local clipped = false
  local restyle, updateList
  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = { text = {} }

  local function showTooltip(i)
    local model = current[i]
    if model == nil or not tiles[i].visible or layer.hidden then
      tooltip.hide()
      return
    end
    local x, y = screenPos(layer, tiles[i].x, tiles[i].y)
    tooltip.show({
      title = model.name,
      left = model.cooldown and ("Cooldown " .. model.cooldown .. "s") or nil,
      right = model.keybind and ("Key " .. model.keybind) or nil,
      info = describe and describe(model),
      foot = model.locked and "Not unlocked" or model.ready and "Ready" or ("Ready in " .. tiles[i].shown .. "s"),
    }, x, y, shown.display.size)
  end

  local hover = tooltip.hover({}, showTooltip)

  local function showPressed()
    for i, parts in ipairs(tiles) do
      local keybind = i <= count and parts.visible and current[i].keybind or nil
      cooldowntile.showPressed(parts, keybind == pressed and pressed or nil, shown.look.highlights.queued.rgb)
    end
  end

  -- Lights the tiles with keybind until the next press, nil for none.
  function group.press(keybind)
    if keybind ~= pressed then
      pressed = keybind
      showPressed()
    end
  end

  -- Takes the src/settings/savedgroups record the bar shows, which it reads from then on, and its tileColours, or nil
  -- for the defaults. Call it again after a change to either. Returns whether bounds changed.
  function group.configure(record, colours)
    shown.display, all = record, colours
    return restyle()
  end

  local function grid(n)
    local display = shown.display
    n = group.roomy and math.max(1, n) or n
    return layout.grid(n, display.size, display.gap, display.perRow, display.grow, layout.BASE_TILES, group.least)
  end

  -- Hides the bar in place of an update, keeping the room of room tiles, or for nil none, which leaves a point in the
  -- middle of its place, so what hangs from it moves up and not sideways. Returns whether bounds changed.
  function group.conceal(room)
    group.inUse = room ~= nil
    set(layer, "hidden", true)
    if list ~= nil then
      list.hide()
    end
    if count > 0 then
      for _, parts in ipairs(tiles) do
        cooldowntile.hide(parts)
      end
    end
    current = {}
    count, moving = 0, false
    flash.forget(upkeeps, current, 0, "key")
    for sprite in pairs(group.shownBuffs) do
      group.shownBuffs[sprite] = nil
    end
    hover.clear()
    showPressed()
    local timers = shown.display.timers
    if timers.show == "bars" and room ~= nil then
      return updateList(NO_MODELS, timers)
    end
    local b = grid(room or 0).bounds
    if room == nil then
      return hudparts.setBounds(group, b.x + b.w // 2, b.y, 0, 0)
    end
    return hudparts.setBounds(group, b.x, b.y, b.w, b.h)
  end

  -- Builds tiles up to n, or as many as the client allows, and returns how many of the n there are.
  local function build(n)
    if refusedFor ~= n then
      refusedFor = nil
    end
    while #tiles < n and refusedFor == nil do
      local parts = cooldowntile.create(layer, edged, clipped, shown.look.globalSwipe)
      if parts == nil then
        refusedFor = n
      else
        tiles[#tiles + 1] = parts
        hover.add(parts)
      end
    end
    return math.min(n, #tiles)
  end

  local function art(model)
    return artOf and artOf(model.key) or nil
  end

  -- What the icon of model draws by in place of the bar's styles, or nil for one the player has not changed.
  local function ownOf(model)
    local changed, styles = art(model), shown.styles
    if changed == nil then
      return nil
    end
    local held = ownStyles[model.key]
    if held == nil or held.art ~= changed or held.styles ~= styles then
      held = { art = changed, styles = styles }
      held.own, held.edged = cooldowntile.ownStyles(styles, changed, shown.display.size, shown.look)
      local id = model.item and "itemName" or "name"
      local name = changed.labels and changed.labels[id]
      held.unnamed = name ~= nil and not name.on
      held.text = { name = name and held.own[id] or styles.name, time = held.own.seconds, stacks = held.own.count }
      ownStyles[model.key] = held
    end
    return held
  end

  -- What the tile of model draws by, the bar's styles or the icon's own, and whether the icon's need edge copies.
  local function stylesOf(model)
    local held = ownOf(model)
    if held == nil then
      return shown.styles, false
    end
    return held.own, held.edged
  end

  -- Whether the tiles of models need edge copies, and whether an icon among them can zoom.
  local function needs(models)
    local edges, clips = barEdged, false
    for _, model in ipairs(models) do
      edges = edges or select(2, stylesOf(model))
      clips = clips or tileicon.clips(art(model))
    end
    return edges, clips
  end

  -- How far the borders of the tiles of models reach past them.
  local function reach(models)
    local out = 0
    for i = 1, count do
      out = math.max(out, icontile.reach(stylesOf(models[i]).border, shown.display.size))
    end
    return out
  end

  local function showTile(parts, model)
    cooldowntile.show(parts, model, shown, stylesOf(model), art(model))
  end

  -- Destroys every tile, for the next update to build again with what a new text edge or a zoomed icon needs.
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
  function restyle()
    shown.styles, barEdged = cooldowntile.styles(shown.display, all, shown.look)
    edged = needs(current)
    if #tiles > 0 and (tiles[1].edged ~= edged or (tiles[1].swipe == nil) == (shown.look.globalSwipe ~= false)) then
      dropTiles()
      return group.update(current, shown.since, shown.global)
    end
    return false
  end

  -- What model shows, for telling whether a tile still shows it. Ammo in use keeps one key whatever the ammo, so its
  -- name counts.
  local function shownBy(model)
    return model.name or model.key
  end

  -- Starts a tile's flash when its effect kept up, in state upkeep, nears its end or goes, in the colour the bar has
  -- for that, or when its ability, the one it last showed, has just come off cooldown, where the bar asks for it.
  local function flashTile(parts, model, upkeep)
    local display = shown.display
    local rgb = flash.due(upkeeps, model.key, upkeep)
      and alerts.of("alertFlash", true, nil, display.timers, shown.look.alerts)
    if rgb or display.readyFlash and model.ready and parts.cooling == shownBy(model) then
      flash.start(parts, rgb or draw.COLOURS.highlight)
    elseif not model.ready and upkeep ~= "ending" then
      flash.stop(parts)
    end
    parts.cooling = not model.ready and shownBy(model) or nil
  end

  -- Shows the cooling abilities among models as timer bars by t, a src/settings/timerbars record, centred on the
  -- icons' axis. Returns whether the bounds or origin moved.
  function updateList(models, t)
    for _, parts in ipairs(tiles) do
      if parts.visible then
        cooldowntile.hide(parts)
      end
    end
    hover.clear()
    count, moving = 0, false
    list = list or timerlist.create(group)
    local n = 0
    for i, model in ipairs(models) do
      if model.remaining ~= nil then
        n = n + 1
        local e = list.entry(n)
        e.art = art(model)
        local own = ownOf(model)
        e.icon, e.name = e.art and e.art.icon or model.icon, e.art and e.art.text or model.name
        e.labels = own and own.text
        if own ~= nil and own.unnamed then
          e.name = nil
        end
        e.stacks, e.rank = model.count, i
        e.left, e.full, e.count = model.remaining, model.cooldown, true
      end
    end
    local s = barSettings
    local styles = shown.styles
    s.t, s.look, s.rgb = t, shown.look, timerbars.rgb(t.colour, "cooldown")
    s.background, s.border = styles.background, styles.border
    s.x, s.y, s.capacity, s.since = (grid(0).roomW - t.width) // 2, 0, math.max(1, #models), shown.since
    s.text.name, s.text.time, s.text.stacks = styles.name, styles.seconds, styles.count
    return list.show(n, s)
  end

  -- Shows src/track/cooldowns tile models read since seconds after the server tick. global is the global cooldown
  -- running then, or nil: { start, remaining, length, still }, start telling one from the next and still holding its
  -- wipe in place. Returns whether bounds changed.
  function group.update(models, since, global)
    group.inUse = true
    set(layer, "hidden", false)
    current = models
    shown.since, shown.global = since or 0, global
    local display = shown.display
    local shownBuffs = group.shownBuffs
    for sprite in pairs(shownBuffs) do
      shownBuffs[sprite] = nil
    end
    if display.timers.show == "bars" then
      return updateList(models, display.timers)
    end
    if list ~= nil then
      list.hide()
    end
    local edges, clips = needs(models)
    if edges and not edged or clips and not clipped then
      edged, clipped = edged or edges, clipped or clips
      dropTiles()
    end
    count, moving = build(#models), false
    -- The ability last marked queued.
    local queued = false
    local g = layout.widen(grid(count), reach(models))
    draw.size(layer, g.layerW, g.layerH)
    local b = g.bounds
    local moved = hudparts.setBounds(group, b.x, b.y, b.w, b.h)
    moved = hudparts.setOrigin(group, g.originX, g.originY) or moved
    for i, parts in ipairs(tiles) do
      local model = i <= count and models[i] or nil
      if model == nil or not wanted(display.abilities, model) then
        cooldowntile.hide(parts)
        -- A group that shows only ready tiles still flashes one as it appears.
        parts.cooling = model ~= nil and not model.ready and shownBy(model) or nil
      else
        parts.visible = true
        local x, y = layout.at(g, i)
        cooldowntile.place(parts, x, y, display.size)
        showTile(parts, model)
        local timeOn = stylesOf(model).buff.on
        local upkeep = cooldowntile.upkeep(model, display)
        flashTile(parts, model, upkeep)
        if model.buff ~= nil and display.buffStyle ~= "off" and timeOn then
          shownBuffs[model.buff.sprite] = true
        elseif upkeep == "missing" and buffmatch.DEBUFFS[model.key] == nil and timeOn then
          -- Marked missing here, the spirits' tracker is not needed in its row.
          shownBuffs[model.icon] = true
        end
        -- An ability with two tiles, as a conjure and its command are, is marked queued once.
        local marked = model.queued and model.acting ~= queued
        cooldowntile.showQueued(parts, marked and shown or nil)
        queued = marked and model.acting or queued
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

  -- Forgets which abilities were cooling and which effects were ending, so the next update flashes none, as after a
  -- weapon swap.
  function group.settle()
    flash.forget(upkeeps, current, 0, "key")
    for _, parts in ipairs(tiles) do
      parts.cooling = nil
    end
  end

  -- Destroys the tiles, for the next update to build only those it shows, as after one that showed more than the bar
  -- does in play.
  function group.release()
    dropTiles()
    current, count, moving = {}, 0, false
  end

  -- Lets the next update ask again for tiles the client refused, as once another bar has made room.
  function group.retry()
    refusedFor = nil
  end

  -- Restyles the tiles for a src/settings/style look. Returns false, as it moves no bounds.
  function group.setLook(newLook)
    if newLook == shown.look then
      return false
    end
    shown.look = newLook
    restyle()
    if shown.display.timers.show == "bars" then
      updateList(current, shown.display.timers)
      return false
    end
    for i = 1, count do
      if tiles[i].visible then
        showTile(tiles[i], current[i])
        cooldowntile.showQueued(tiles[i], tiles[i].queued and shown or nil)
      end
    end
    showPressed()
    return false
  end

  -- Counts the cooling tiles down since seconds after the server tick, and plays flashes and lights on by seconds.
  -- Returns at once while nothing moves.
  function group.step(since, seconds)
    if list ~= nil then
      list.step(since, seconds)
    end
    if not moving then
      return
    end
    shown.clock = (shown.clock + (seconds or 0)) % cooldowntile.LAP
    local lit = shown.clock // LIGHT_STEP ~= lightAt
    lightAt = shown.clock // LIGHT_STEP
    moving = false
    for i = 1, count do
      if cooldowntile.step(tiles[i], since, seconds, lit and shown.clock or nil) and hover.index == i then
        showTooltip(i)
      end
      moving = moving or cooldowntile.moves(tiles[i])
    end
  end

  restyle()

  function group.destroy()
    hover.clear()
    draw.destroy(layer)
  end

  return group
end

return cooldowngroup
