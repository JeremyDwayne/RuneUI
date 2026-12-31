-- RuneUI, a combat HUD. This file builds the parts of the HUD, gives each what it needs, and passes them the game's
-- events. src/game/adapter reads the game client for all of them.
--
-- - A var change marks what it touches, and the next Logic tick, one of 50 a second, redraws that. Logic ticks also
--   run the countdowns.
-- - ServerLogic, every 0.6 s, starts a server tick: cooldowns, fights and the names over heads move on.
-- - The first Draw frame after it reads the game and redraws the whole HUD once, with those changes. Others follow a
--   drag, move the names over heads and the target's nameplate, and keep hidden game interfaces hidden. A buff that
--   fills a slot of a hidden game buff bar later in the tick shows on the next Logic tick.
-- - PluginShutdown puts every game interface back.
--
-- src holds one folder per layer, each requiring only itself and those before it:
--   lib       helpers on plain values
--   data      game facts, such as the combat buffs
--   track     turns var changes and tick reads into what the HUD shows, with the facts that only that needs
--   settings  everything saved, with its defaults and checks
--   game      the only code that reads the game or writes to its interfaces
--   ui        drawing and controls
--   elements  what the HUD is made of
--   hud       joins the elements to what they show
--   editmode  moving, resizing and anchoring the elements
--   options   the options window and its pages

-- Checked before any other module loads, since several read the interface map as they load.
local interfaces = require("src/game/interfaces")
if #interfaces.missing > 0 then
  log("not started, the game lacks:", table.concat(interfaces.missing, ", "))
  return
end

local abilities = require("src/hud/abilities")
local adapter = require("src/game/adapter")
local autohide = require("src/settings/autohide")
local bookfilter = require("src/game/bookfilter")
local bookmenu = require("src/hud/bookmenu")
local books = require("src/data/abilitybooks")
local bossicons = require("src/data/bossicons")
local bosstimer = require("src/game/bosstimer")
local buffhud = require("src/hud/buffhud")
local bufftimes = require("src/track/bufftimes")
local catalog = require("src/data/catalog")
local combathud = require("src/hud/combathud")
local damagemeter = require("src/hud/damagemeter")
local draw = require("src/ui/draw")
local dropdown = require("src/game/dropdown")
local entities = require("src/hud/entities")
local extraaction = require("src/hud/extraaction")
local gameui = require("src/game/gameui")
local grouphud = require("src/hud/grouphud")
local icons = require("src/data/icons")
local keys = require("src/hud/keys")
local menus = require("src/game/menus")
local minimapicon = require("src/elements/minimapicon")
local modules = require("src/data/modules")
local openwindows = require("src/game/openwindows")
local options = require("src/options/options")
local party = require("src/track/party")
local profiles = require("src/settings/profiles")
local ribbon = require("src/options/ribbon")
local samplefight = require("src/track/samplefight")
local savedata = require("src/game/savedata")
local settings = require("src/settings/settings")
local styling = require("src/settings/style")
local targetdeath = require("src/hud/targetdeath")
local targeteffects = require("src/track/targeteffects")
local targetplate = require("src/hud/targetplate")
local templates = require("src/settings/templates")
local view = require("src/elements/view")
local windowpalette = require("src/settings/windowpalette")
local windowskin = require("src/game/windowskin")
local windowtrim = require("src/ui/windowtrim")

-- Layers ----------------------------------------------------------------------------------------------------

-- Game interfaces such as the bank draw over the game area, so the HUD sits under them. The options window goes on
-- the plugin layer above them. Both span the whole window.
local hud = ui.Interfaces:GetComponent(interfaces.GAME_AREA)
local top = ui.Interfaces:GetComponent(interfaces.PLUGIN_LAYER)
-- Names over heads go on the plugin layer below every game window, since a movable window such as the friends list
-- draws under the game area's own components. They fall back to the game area unless that layer spans the window.
local bottom = ui.Interfaces:GetComponent(interfaces.BOTTOM_LAYER)
if bottom == nil or bottom.width ~= hud.width or bottom.height ~= hud.height then
  bottom = hud
end

windowskin.drawWith(windowtrim)

-- Settings --------------------------------------------------------------------------------------------------

local store = savedata.store()
-- The game window's height and width in UI units, each nil when it does not read.
local function windowSize()
  return tonumber(hud.height), tonumber(hud.width)
end
templates.install(store, windowSize())
local windowHeight, windowWidth = windowSize()
local saved = settings.load(store, windowHeight, windowWidth, function()
  return openwindows.boxes(windowSize())
end)
-- The character playing as src/settings/profiles knows it, nil until its name reads: at load, and again after each
-- login.
local character = nil

-- Reads the character playing and puts the profile it last used in use. Returns whether that changed the profile.
local function readCharacter()
  local name = adapter.playerName()
  if name == nil then
    return false
  end
  character = profiles.characterKey(name)
  return saved.setCharacter(name)
end
readCharacter()

-- Which src/data/modules are on in the profile in use and what the client is read for, refilled at the start of each
-- server tick and each redraw, and which game interfaces are held, refilled on each redraw.
local on, wants, hides = {}, {}, {}
local function readModules()
  modules.state(saved, on)
  modules.reads(on, wants, saved.addedBuffRowsReadTarget(), saved.cooldownBarsReadTarget())
end
readModules()

-- The parts of the HUD, built from the back to the front ---------------------------------------------------------

-- What the HUD shows over the game's windows: the group sidebar, the time on the extra action button, and the lists
-- that open from the party frames and the damage meter.
local over = draw.span(top)
-- Draws the HUD at the scale the player set for it, and what is added to it later. Returns whether that changed.
local hudScale = nil
local function scaleHud()
  local scale = saved.hudScale() / 100
  if scale == hudScale then
    return false
  end
  hudScale = scale
  for _, layer in ipairs({ hud, bottom, over }) do
    draw.scale(layer, scale)
  end
  return true
end
scaleHud()

local optionsWindow, refresh
-- What the parts call back, given before the options window exists.
local function placeAll()
  optionsWindow.placeAll()
end
local function redraw()
  refresh()
end
local function configuring()
  return optionsWindow.configuring()
end

-- What icons are called and do, some meaning something else with the game's boss bar.
local iconClient = {
  spriteName = adapter.spriteName,
  itemName = adapter.itemName,
  describe = adapter.structInfo,
  structName = adapter.structName,
}
local iconNames = icons.index(catalog, iconClient, function(...)
  return saved.buffEffect(...)
end)
local bossNames = icons.index({ names = bossicons.NAMES }, iconClient)
-- The group's roster, and which of its players are in view.
local roster = party.tracker()
local nearby =
  entities.create(bottom, { saved = saved, on = on, wants = wants, near = roster.near, inGroup = roster.inGroup })
local names = nearby.names
local tooltip = view.tooltip(hud, true)
-- The target's nameplate, over the names.
local plate = targetplate.create(bottom, {
  saved = saved,
  on = on,
  hides = hides,
  info = iconNames.info,
  place = adapter.targetPlace,
  standIn = names.standIn,
})

-- What runs on the game's buff bars, and the time on its extra action button.
local buffs = bufftimes.tracker()
local extraAction = extraaction.create(over, on, buffs)

-- The outer borders go behind every element.
local behind = draw.span(hud)
draw.setBack(hud, behind)

-- Every element edit mode places, by name.
local elements = {
  player = view.playerFrame(hud),
  target = view.targetFrame(hud),
  boss = view.bossFrame(hud, tooltip, bossNames.info),
}
local partyHud = grouphud.create(hud, over, tooltip, {
  saved = saved,
  on = on,
  wants = wants,
  tracker = roster,
  configuring = configuring,
  placeAll = placeAll,
  refresh = redraw,
  openParty = function()
    optionsWindow.open("party")
  end,
})
elements.party = partyHud.party
elements.sidebar = partyHud.sidebar
local damageMeter = damagemeter.create(hud, over, top, {
  saved = saved,
  store = store,
  character = character,
  placeAll = placeAll,
  refresh = redraw,
})
elements.meter = damageMeter.element
elements.ammoIcon = view.ammoIcon(hud)
elements.ammoText = view.ammoText(hud)
elements.combatMode = view.combatMode(hud)
for name, bar in pairs(view.resourceBars(hud)) do
  elements[name] = bar
end
elements.stacks = view.stackGroup(hud, function()
  return saved.groupedStacks()
end)

-- The minimap's box as last read. It moves only when the player rearranges the game's interface.
local mapBox = { x = 0, y = 0, w = 0, h = 0 }
local function readMinimap()
  local x, y, w, h = adapter.minimapBox()
  if x == nil then
    return nil
  end
  mapBox.x, mapBox.y, mapBox.w, mapBox.h = x, y, w, h
  return mapBox
end
-- The minimap button, which the player drags with no need of edit mode. A click opens the options.
local minimapIcon = minimapicon.create(hud, {
  image = adapter.image("ribbon"),
  ring = adapter.image("ring"),
  box = readMinimap,
  open = function()
    optionsWindow.open()
  end,
  moved = function(lock, spot, x, y)
    saved.setAppearance("minimapLock", lock)
    if lock then
      saved.setAppearance("minimapSpot", spot)
    else
      saved.setAppearance("minimapX", x)
      saved.setAppearance("minimapY", y)
    end
    refresh()
  end,
})

-- Whether the world map is open, whether the player is in a fight, nil while nothing needs that read, whether the
-- player has a target, whether the game shows its boss bar, and whether the HUD draws src/track/samplefight in place of
-- the player's own fight.
local state = { mapOpen = adapter.mapOpen(), inCombat = nil, hasTarget = false, hasBoss = false, sample = false }
local skills = abilities.create(saved)
-- The combat style in hand, or while unknown the sample fight's.
local function handStyle()
  return skills.tracker.style() or state.sample and samplefight.STYLE or nil
end

-- Whether the player is in a fight, or nil while the client does not say. No event tells of it, so what uses it reads
-- it on each server tick.
local function inCombat()
  local value = adapter.playerVar("COMBATV2_PLAYER_IS_IN_COMBAT")
  if value ~= nil then
    return value ~= 0
  end
end
-- The same, with nil counting as a fight, so that the sample never covers a real one.
local function mayBeInCombat()
  return inCombat() ~= false
end

-- What the show rules of bars and buffs are checked against, refilled on each use. The sample is a fight with a target.
local ruleState = {}
local function rules()
  ruleState.style = handStyle()
  ruleState.hands = adapter.hands()
  ruleState.inCombat, ruleState.hasTarget = state.inCombat, state.hasTarget
  if state.sample then
    ruleState.inCombat, ruleState.hasTarget = true, true
  end
  ruleState.configuring = configuring()
  ruleState.stackStyle = optionsWindow.stackStyle()
  return ruleState
end

-- The src/settings/style look every element shows.
local look = nil
-- Readies an element made after load as the rest are: hidden with the HUD and in the current look.
local function adopt(element)
  view.hudLayers({ element })
  if look ~= nil then
    element.setLook(look)
  end
  return element
end

-- What both parts of the HUD below share: src/hud/combathud, which joins it as combat, and src/hud/buffhud.
local shared = {
  saved = saved,
  on = on,
  wants = wants,
  elements = elements,
  tooltip = tooltip,
  info = iconNames.info,
  abilities = skills,
  buffs = buffs,
  effects = targeteffects.tracker(adapter.varbit),
  plate = plate,
  followDeath = targetdeath.create(names, inCombat),
  state = state,
  rules = rules,
  adopt = adopt,
  look = function()
    return look
  end,
}
-- The cooldown bars and buff rows go on a layer of their own, as the player adds more in play. Over it is one for the
-- labels that icons show outside themselves, which no part of the HUD covers.
local barLayer = draw.span(hud)
local outside = draw.span(hud)
draw.setFront(hud, outside)
local combat = combathud.create(barLayer, shared)
shared.combat = combat
local buffRows = buffhud.create(barLayer, shared)

-- The world map draws under the HUD's layer, so the HUD hides while it is open. The Out of combat setting fades or
-- hides it too, but for these: only the world map hides the party grid, the group sidebar, the minimap button, the
-- target's nameplate, the time on the game's extra action button and the boss frame, which stands in for a bar the game
-- also shows out of combat, and the damage meter has an out of combat setting of its own.
view.hudLayers(elements)
view.hudLayers(
  { elements.party, elements.sidebar, elements.meter, elements.boss, minimapIcon, plate, extraAction },
  true
)

-- Drawing ---------------------------------------------------------------------------------------------------

-- Hides, fades or shows the HUD for the world map and the Out of combat setting. Writes nothing while neither
-- changes.
local function showHud()
  local appearance = saved.appearance()
  local inUse = state.sample or configuring()
  local hidden, alpha = autohide.state(appearance, state.inCombat, state.hasTarget, inUse)
  draw.hideHud(state.mapOpen or hidden, state.mapOpen)
  draw.fade(alpha)
  local meterAway, meterLevel = autohide.meter(appearance, state.inCombat, state.hasTarget, inUse)
  elements.meter.setAway(state.mapOpen or meterAway)
  draw.fadeLayer(elements.meter.layer, meterLevel)
  nearby.show(state.mapOpen)
end

-- Gives every element the current look at the HUD's scale, built again only after a scale, appearance, resource bar or
-- party tier change or a weapon swap. Returns whether an element's bounds or the scale changed.
local builtFrom = {}
local function restyle()
  local style = handStyle()
  local version, bars, tiers = saved.appearanceVersion(), saved.resourceBarsVersion(), saved.partyVersion()
  local from = builtFrom
  local scaled = scaleHud()
  local styled = look ~= nil and not scaled
  if styled and from.version == version and from.bars == bars and from.tiers == tiers and from.style == style then
    return false
  end
  from.version, from.bars, from.tiers, from.style = version, bars, tiers, style
  look = styling.look(saved.appearance(), style, saved.resourceBars(), saved.partyTiers())
  partyHud.setLook(look)
  tooltip.setLook(look)
  names.setLook(look.plates)
  plate.setLook(look)
  extraAction.setLook(look)
  draw.recolour(windowpalette.of(saved.appearance(), style))
  return view.setLook(elements, look) or scaled
end

-- The saved.matchVersion the HUD was last placed for.
local placedFor = nil

-- Redraws the whole HUD from the client, each server tick and after a settings change.
function refresh()
  state.sample = optionsWindow.sampling()
  readModules()
  local appearance = saved.appearance()
  modules.hides(on, appearance, hides, adapter.targetDocked(), bosstimer.stays())
  gameui.apply(appearance, saved.windowStyles(), hides, skills.tracker.style(), adapter.windowsUnlocked())
  bookfilter.apply(on, saved.hiddenAbilities())
  local resized, restyled = saved.setWindow(windowSize()), restyle()
  if resized then
    draw.resized()
  end
  local player, target, moved = combat.update()
  names.setSelf(player.name)
  moved = partyHud.update(player) or moved
  moved = buffRows.update() or moved
  moved = damageMeter.update(appearance, target) or moved
  minimapIcon.redraw(appearance, saved.appearanceVersion(), resized)
  extraAction.update()
  showHud()
  -- Elements follow the place and width of one whose shown bounds or border changed, and the ones at an edge of the
  -- game window that.
  local replaced = placedFor ~= saved.matchVersion() or view.bordersChanged(elements, saved)
  if moved or restyled or resized or replaced then
    placedFor = saved.matchVersion()
    placeAll()
  end
  combat.updateTips()
  partyHud.updateSidebar(state.mapOpen)
  optionsWindow.checkPage()
end

-- Draws and places the whole HUD again, as after another profile is put in use.
local function reloadHud()
  refresh()
  placeAll()
end

-- The options window and the right click menu ------------------------------------------------------------------

optionsWindow = options.create(top, {
  saved = saved,
  typed = adapter.typedLength,
  history = damageMeter.openHistory,
  tracker = skills.tracker,
  elements = elements,
  view = view,
  barAway = combat.barAway,
  buffInfo = iconNames.info,
  readItem = adapter.readItem,
  describe = adapter.structInfo,
  book = skills.book,
  cooldown = adapter.abilityCooldown,
  actionBars = adapter.actionBars,
  bookEntries = adapter.bookEntries,
  unlocks = { needsFor = combat.needsFor, version = skills.unlocks.version },
  state = function()
    local now = rules()
    return {
      style = now.style,
      hands = now.hands,
      inCombat = mayBeInCombat(),
      hasTarget = now.hasTarget,
      hasBoss = state.hasBoss,
    }
  end,
  groupSize = roster.size,
  room = function(tiles)
    return view.roomFor(hud, tiles)
  end,
  windows = windowskin.windows,
  targetDocked = adapter.targetDocked,
  refresh = refresh,
  inCombat = mayBeInCombat,
  minimap = minimapIcon,
  configured = showHud,
  reloadHud = reloadHud,
  -- What Esc closes before the options window takes it.
  escape = function()
    return partyHud.closePicker() or damageMeter.escape()
  end,
})

-- What the game's ability books offer of RuneUI's filter of them, in the menu under the funnel and on the right click
-- menu, while the options have it on.
local bookChoices = {
  menu = function()
    local owner = on.filterBooks and adapter.openMenu()
    return bookfilter.page(owner), owner
  end,
  isOn = function(page)
    return on[page.field]
  end,
  set = function(page, filtered)
    modules.show(saved, page.field, filtered)
    optionsWindow.switched()
  end,
  list = function(page)
    optionsWindow.open("books", page.book, page.id)
  end,
}
local bookMenu = bookmenu.create(bookChoices)

local add = adapter.addMenuEntry
menus.subscribe({
  menus.minimap({ icon = minimapIcon, options = optionsWindow, ribbon = ribbon, saved = saved, add = add }),
  menus.role({ row = partyHud.menuMember, hovered = partyHud.hoveredMember, pick = partyHud.pickRole, add = add }),
  menus.plates({
    -- Reads nothing while both kinds of names are off.
    read = function(e)
      if on.nameplates or on.enemyNames then
        return adapter.entityEntry(e)
      end
    end,
    find = names.find,
    toggle = {
      npc = function(name)
        saved.setNpcHidden(name, not saved.npcHidden(name))
      end,
      player = names.togglePlayer,
    },
    add = add,
  }),
  menus.hide({
    saved = saved,
    elements = elements,
    added = buffRows.added,
    info = iconNames.info,
    changed = refresh,
    add = add,
  }),
  menus.bookFilter({
    page = function(e)
      local button = on.filterBooks and adapter.componentEntry(e)
      return button and books.FILTER_BUTTONS[button] and bookfilter.page(button >> 16)
    end,
    isOn = bookChoices.isOn,
    flip = function(page)
      bookChoices.set(page, not bookChoices.isOn(page))
    end,
    list = bookChoices.list,
    add = add,
  }),
})

-- Events ----------------------------------------------------------------------------------------------------

Event.VarTransmit.Subscribe("vars", function(e)
  local name, old, new = adapter.varChange(e)
  gameui.watch()
  -- It holds -1 while the world map is closed and a component id while it is open.
  if name == "WORLDMAP_FOCUS" then
    state.mapOpen = new ~= -1
    showHud()
  end
  combat.onVar(name, old, new)
  skills.onVar(name, old, new)
  damageMeter.onVar(name)
end)

Event.KeyDown.Subscribe("gameui", gameui.pressed)
Event.MiniMenuEntrySelected.Subscribe("gameui", gameui.pressed)
Event.MiniMenuEntrySelected.Subscribe("bookmenu", bookMenu.clicked)

Event.InventoryAdded.Subscribe("gear", adapter.inventoryChanged)
Event.InventoryUpdated.Subscribe("gear", adapter.inventoryChanged)

-- Whether the character has left the game for the lobby or the login screen, so that another may enter it. A reconnect
-- or a change of world keeps the character, and a guided setup that is open.
local away = false
Event.GameStateChanged.Subscribe("login", function(e)
  local entered = e.newState == GameState.GAME
  local left = e.newState == GameState.LOBBY or e.newState == GameState.LOGINSCREEN
  if left or away and entered then
    character = nil
    optionsWindow.changeCharacter()
    nearby.changeCharacter()
  end
  away = left or away and not entered
  if entered then
    damageMeter.onLogin()
    skills.onLogin()
  end
end)

local pressed = keys.follow(function(held)
  tooltip.shift(held)
  partyHud.shift(held)
end)

-- Whether the first Draw frame since the last server tick has redrawn the HUD.
local redrawn = true

-- Each part that runs every frame or logic tick has its own subscription, so one that raises leaves the others.

-- Shows a buff that filled a slot of a hidden game buff bar after this server tick's redraw, before the parts below
-- move the timers on.
Event.Logic.Subscribe("fills", function()
  if not redrawn or not gameui.filled() then
    return
  end
  buffRows.read(true)
  extraAction.update()
  local moved = combat.buffsChanged()
  if buffRows.update() or moved then
    placeAll()
  end
end)
Event.Logic.Subscribe("hud", function()
  local since, moved = combat.step()
  if moved then
    placeAll()
  end
  buffRows.step(since, combathud.LOGIC_SECONDS)
  extraAction.step(since)
end)
Event.Logic.Subscribe("bars", function()
  if combat.redrawChanged() then
    placeAll()
  end
end)
Event.Logic.Subscribe("press", function()
  combat.press(pressed(combathud.LOGIC_SECONDS))
end)
Event.Logic.Subscribe("bookmenu", dropdown.hold)

Event.Draw.Subscribe("gameui", gameui.onFrame)
Event.Draw.Subscribe("bookmenu", bookMenu.frame)

Event.ServerLogic.Subscribe("tick", function()
  gameui.watch()
  if character == nil then
    local switched = readCharacter()
    if character ~= nil then
      damageMeter.setCharacter(character)
    end
    if switched then
      reloadHud()
    end
  end
  if character ~= nil then
    optionsWindow.setupTick()
  end
  state.sample = optionsWindow.sampling()
  readModules()
  combat.tick()
  extraAction.tick()
  -- Read only while the Out of combat setting, a bar's show rule or the damage meter uses it.
  local needed = autohide.reads(saved.appearance()) or combat.usesCombat()
  local metered = damageMeter.follows()
  state.inCombat = nil
  if needed or metered then
    state.inCombat = inCombat()
  end
  if metered then
    damageMeter.tick(state.inCombat == true)
  end
  nearby.tick()
  skills.tick(character ~= nil)
  redrawn = false
end)

-- Redraws the HUD on the first frame after a server tick. The tick's changes arrive after its ServerLogic and before
-- that frame, so the buff rows and action bar slots read then show the same tick as the game's own interfaces.
Event.Draw.Subscribe("tick", function()
  if redrawn then
    return
  end
  redrawn = true
  -- This read covers any slot filled by now.
  gameui.filled()
  buffRows.read()
  refresh()
end)
-- After the redraw, so that no name shows for a frame over a target that is gone.
Event.Draw.Subscribe("nameplates", names.frame)
Event.Draw.Subscribe("targetplate", plate.follow)
refresh()

function PluginShutdown()
  -- Closing the options puts back what is held in them, which can redraw the HUD and hide the game's interfaces again.
  interfaces.runAll({
    optionsWindow.shutdown,
    gameui.restore,
    bookMenu.close,
    partyHud.destroy,
    names.destroy,
    damageMeter.destroy,
    minimapIcon.destroy,
    tooltip.destroy,
    function()
      for _, element in pairs(elements) do
        draw.destroy(element.layer)
      end
      for _, layer in ipairs({ plate.layer, outside, barLayer, over, behind }) do
        draw.destroy(layer)
      end
    end,
  })
end

log("loaded")
