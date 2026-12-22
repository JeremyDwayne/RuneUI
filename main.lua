-- RuneUI: player frame, target frame, resource bars, cast bar, cooldown groups, aura rows and party grid drawn
-- over the game. Each server tick reads the client through src/adapter, and the first Draw frame after it reads the
-- game's buff bars and redraws from the src/frames, src/cooldowns, src/channel, src/auras and src/party models. The
-- cast bar and cooldown groups also redraw on the Logic tick after their vars change, and count down on every Logic
-- tick.

-- Checked before any other module loads, since several read the interface map as they load.
local interfaces = require("src/interfaces")
if #interfaces.missing > 0 then
  log("not started, the game lacks:", table.concat(interfaces.missing, ", "))
  return
end

local abilitybook = require("src/abilitybook")
local adapter = require("src/adapter")
local ammo = require("src/ammo")
local amulets = require("src/amulets")
local auralists = require("src/auralists")
local autohide = require("src/autohide")
local auras = require("src/auras")
local bartips = require("src/bartips")
local buffstyle = require("src/buffstyle")
local buffgroups = require("src/buffgroups")
local catalog = require("src/catalog")
local channel = require("src/channel")
local controls = require("src/controls")
local cooldownbars = require("src/cooldownbars")
local cooldowns = require("src/cooldowns")
local fightlist = require("src/fightlist")
local fights = require("src/fights")
local frames = require("src/frames")
local gameui = require("src/gameui")
local hidemenu = require("src/hidemenu")
local historywindow = require("src/historywindow")
local hudparts = require("src/hudparts")
local icons = require("src/icons")
local keypress = require("src/keypress")
local minimapicon = require("src/minimapicon")
local modules = require("src/modules")
local nameplates = require("src/nameplates")
local options = require("src/options")
local party = require("src/party")
local platemenu = require("src/platemenu")
local presets = require("src/presets")
local profiles = require("src/profiles")
local resourcebars = require("src/resourcebars")
local ribbon = require("src/ribbon")
local savedammo = require("src/savedammo")
local savedfights = require("src/savedfights")
local settings = require("src/settings")
local rolemenu = require("src/rolemenu")
local rolepicker = require("src/rolepicker")
local showrules = require("src/showrules")
local sidebar = require("src/sidebar")
local spirits = require("src/spirits")
local styling = require("src/style")
local targeteffects = require("src/targeteffects")
local templates = require("src/templates")
local view = require("src/view")
local windowskin = require("src/windowskin")

-- Game interfaces such as the bank draw over the game area, so the HUD sits under them. The options window
-- goes on the plugin layer above them. Both span the whole window.
local hud = ui.Interfaces:GetComponent(interfaces.GAME_AREA)
local top = ui.Interfaces:GetComponent(interfaces.PLUGIN_LAYER)
-- Names over heads go on the plugin layer below every game window, since a movable window such as the friends list
-- draws under the game area's own components. They fall back to the game area unless that layer spans the window.
local bottom = ui.Interfaces:GetComponent(interfaces.BOTTOM_LAYER)
if bottom == nil or bottom.width ~= hud.width or bottom.height ~= hud.height then
  bottom = hud
end
local store = adapter.store()
templates.install(store)
local saved = settings.load(store, tonumber(hud.height), tonumber(hud.width))
-- The character's saved boss fights, empty and saving nothing until the character is read.
local fightLog = savedfights.load(store, nil)
-- Whether the character playing is still to be read. Its name picks the profile it last used, read at load and
-- after each login, retried each server tick until it reads.
local characterPending = true
-- Reads the character playing. Returns whether that put another profile in use.
local function readCharacter()
  local name = adapter.playerName()
  if name == nil then
    return false
  end
  characterPending = false
  fightLog = savedfights.load(store, profiles.characterKey(name))
  return saved.setCharacter(name)
end
readCharacter()
-- Which src/modules are on in the profile in use, what the client is read for and which game interfaces are held,
-- refilled by readModules at the start of each server tick and each redraw.
local on, wants, hides = {}, {}, {}
local function readModules()
  modules.state(saved, on)
  modules.reads(on, wants, saved.buffGroupsReadTarget(), saved.groupsReadTarget())
  modules.hides(on, saved.appearance(), hides)
end
readModules()
local auraNames = icons.index(catalog.names, {
  spriteName = adapter.spriteName,
  itemName = adapter.itemName,
  describe = adapter.structInfo,
})
-- Built first, so the names draw under the rest of the HUD.
local names = nameplates.create(bottom, {
  position = adapter.headPosition,
  valid = adapter.entityValid,
  place = adapter.place,
  tileWidth = adapter.tileWidth,
  npcHidden = function(name)
    return saved.npcHidden(name)
  end,
})
local tooltip = view.tooltip(hud, true)
-- Cells over the game's group window rows while it shows, on the plugin layer so they draw over the window, with
-- a tooltip of their own there. Not a HUD element: the rows place them.
local rowTooltip = view.tooltip(top, true)
local rowCells = view.partyGrid(top, rowTooltip)
local NO_ROW_CELLS = { hidden = true }
-- What the damage meter calls as its grip is dragged, set once the functions it needs exist.
local meterDeps = { menuOpen = adapter.menuOpen }
local elements = {
  player = view.playerFrame(hud),
  target = view.targetFrame(hud),
  party = view.partyGrid(hud, tooltip),
  meter = view.meter(hud, meterDeps),
  ammoIcon = view.ammoIcon(hud),
  ammoText = view.ammoText(hud),
}
for name, bar in pairs(view.resourceBars(hud)) do
  elements[name] = bar
end
elements.stacks = view.stackGroup(hud, function()
  return saved.groupedStacks()
end)
-- The minimap button, which no edit mode places: the player drags it. Its other deps are set once the functions
-- they need exist.
local minimapDeps = { image = adapter.image("ribbon"), ring = adapter.image("ring"), menuOpen = adapter.menuOpen }
local minimapIcon = minimapicon.create(hud, minimapDeps)
-- The colour of a buff's bar while its row colours bars per buff or by combat style: the buff's own, saved under
-- entry where a custom group holds it by an ability key, else by style its style's, else nil for the row's colour.
local function barColour(sprite, colourBy, entry)
  local own = saved.auraColour(entry or sprite)
  if own ~= nil or colourBy ~= "style" then
    return own
  end
  local found = buffstyle.of(sprite, saved.auraRule("buffs", sprite))
  return found and saved.styleColour(found)
end
for name, style in pairs(view.AURA_STYLES) do
  elements[name] = view.auraRow(hud, style, tooltip, auraNames.info, barColour)
end
-- The world map draws under the HUD's layer, so the HUD hides while it is open. Out of combat, the Appearance
-- page's setting fades or hides it, but for the party grid, the group sidebar, the minimap button and the damage
-- meter, which has an out of combat setting of its own.
view.holdable(elements)
view.holdable({ elements.party, elements.meter, minimapIcon }, true)
local tracker = cooldowns.tracker(function(key)
  return saved.fromEssence(key)
end)
local essences = amulets.follower()
-- The game's ability books, read one a server tick after login. look is the src/style look every element shows.
local book = abilitybook.create({
  book = adapter.abilityBook,
  struct = adapter.abilityStruct,
  hasCooldown = adapter.hasCooldown,
  weapon = adapter.weaponSpecial,
  level = adapter.skillLevel,
  varbit = adapter.varbit,
  var = adapter.playerVar,
})
-- Whether the abilities the player has unlocked are read again on the next server tick: after a login, a level that
-- changed or an unlock var that changed.
local unlocksStale = false
local look = nil
-- Looked up on each call, as a profile switch replaces it.
local function tileIcon(key)
  return saved.tileIcon(key)
end
local bars = cooldownbars.create({
  elements = elements,
  saved = saved,
  tracker = tracker,
  book = book,
  create = function()
    local bar = view.cooldownGroup(hud, tooltip, adapter.abilityInfo, tileIcon)
    view.holdable({ bar })
    if look ~= nil then
      bar.setLook(look)
    end
    return bar
  end,
})
local resources = resourcebars.create({ elements = elements, saved = saved })
-- The custom buff groups, each made as it gets its first buff.
local buffGroups = buffgroups.create({
  elements = elements,
  saved = saved,
  create = function(name, record)
    local own = { name = name, align = "left", kind = "Buff", own = record }
    local row = view.auraRow(hud, own, tooltip, auraNames.info, barColour)
    view.holdable({ row })
    if look ~= nil then
      row.setLook(look)
    end
    return row
  end,
})
local channelTracker = channel.tracker(adapter.iconStruct)
local auraTracker = auras.tracker()
local effectsTracker = targeteffects.tracker(adapter.varbit)
-- The damage meter's fights, what each server tick reads for them, and whether the game's Metrics window shows
-- precise values, read again on the tick after preciseStale is set.
local fightTracker = fights.tracker()
local fightReads = { inCombat = false, total = nil, shown = false, open = false, boss = nil, target = nil }
local precise = false
local preciseStale = true
-- The group's roster and the players in view, which the party grid dims members out of and the nameplates
-- name.
local partyTracker = party.tracker()
local function playerEntered(player)
  if names.add(player) then
    partyTracker.near(player.name, true)
  end
end
-- Players and NPCs are taken in only while a module wants them, and the entity sync catches up once one does.
if wants.players then
  for _, player in ipairs(adapter.nearbyPlayers()) do
    playerEntered(player)
  end
end
Event.PlayerEntityAdded.Subscribe("party", function(e)
  if wants.players then
    playerEntered(adapter.entityPlayer(e))
  end
end)
Event.PlayerEntityRemoved.Subscribe("party", function(e)
  local player = adapter.entityPlayer(e)
  -- A player who has left may no longer give a name, so the one they entered with is used. One who gives no
  -- uid either is found as an entity that has gone.
  local name = names.remove(player.uid)
  if name ~= nil then
    partyTracker.near(name, false)
    return
  end
  local gone = names.prune()
  for _, left in ipairs(gone) do
    partyTracker.near(left, false)
  end
  if #gone == 0 then
    partyTracker.near(player.name, false)
  end
end)
-- NPCs in view, which names keeps the attackable ones of.
if on.enemyNames then
  for _, npc in ipairs(adapter.nearbyNpcs()) do
    names.addNpc(npc)
  end
end
Event.NPCEntityAdded.Subscribe("nameplates", function(e)
  if on.enemyNames then
    names.addNpc(adapter.entityNpc(e))
  end
end)
Event.NPCEntityRemoved.Subscribe("nameplates", function(e)
  local npc = adapter.entityNpc(e)
  if npc.uid ~= nil then
    names.removeNpc(npc.uid)
  else
    names.pruneNpcs()
  end
end)
local function holdsPlayer(uid)
  return names.holds("player", uid)
end
local function holdsNpc(uid)
  return names.holds("npc", uid)
end
-- Catches up with the players and NPCs in view, since the client's events can miss some on a teleport. Each list
-- is read only while wanted.
local NONE = {}
local function syncEntities(withPlayers, withNpcs)
  local players = withPlayers and adapter.nearbyPlayers(holdsPlayer) or NONE
  local entered, left = names.sync(players, withNpcs and adapter.nearbyNpcs(holdsNpc) or NONE)
  for _, name in ipairs(entered) do
    partyTracker.near(name, true)
  end
  for _, name in ipairs(left) do
    partyTracker.near(name, false)
  end
end
-- Each rendered frame moves every shown plate to its player's or NPC's head, and reads nothing while plates are
-- off.
Event.Draw.Subscribe("nameplates", names.frame)
local optionsWindow
-- Whether the world map is open, COMBATV2_PLAYER_IS_IN_COMBAT as last read, nil while unread, and whether the
-- player has a target, which showHud draws the HUD from.
local mapOpen = adapter.mapOpen()
local inCombat = nil
local hasTarget = false
-- Whether the player has opted into Wilderness PvP, where plates stay off.
local inPvp = false

-- Hides the HUD while the world map is open, and fades or hides it out of combat as src/autohide says, but for
-- the party grid, the group sidebar and the minimap button, which only the world map hides, and the damage meter,
-- which follows its own out of combat setting. Writes nothing while none of it changes.
local function showHud()
  local appearance = saved.appearance()
  local hidden, alpha = autohide.state(appearance, inCombat, hasTarget, optionsWindow.configuring())
  view.hold(mapOpen or hidden, mapOpen)
  view.fade(alpha)
  -- While the HUD is hidden or faded out of combat, the damage meter takes its own setting: shown, faded to its
  -- own opacity, or hidden.
  local meterAway, meterLevel = autohide.meter(appearance, inCombat, hasTarget, optionsWindow.configuring())
  elements.meter.setAway(meterAway)
  view.fadeLayer(elements.meter.layer, meterLevel)
  local plates = not mapOpen and not inPvp
  names.setShown(appearance.nameplates and plates, appearance.enemyNames and plates)
end
tracker.seed(presets.INFO)
tracker.seed(saved.known())
-- These vars send no change until they next differ, so their values at load seed the trackers.
tracker.onVar("COMBATV2_MAINHAND_STYLE", nil, adapter.playerVar("COMBATV2_MAINHAND_STYLE"))
channelTracker.seed(adapter.playerVar)
effectsTracker.seed(adapter.playerVar)
-- Each aura kind's sorted order as { [sprite] = position }, rebuilt only after a saved aura choice changes.
local auraRanks = nil
local ranksVersion = nil
local function rank(kind)
  if ranksVersion ~= saved.auraVersion() then
    local choices = { target = saved.tracked("target"), player = saved.tracked("player") }
    auraRanks = auralists.ranks(auralists.groups(saved.auras(), choices, saved.orders()))
    ranksVersion = saved.auraVersion()
  end
  return auraRanks[kind]
end
-- What the show rules of bars and buffs are checked against, refilled by rules() on each use.
local ruleState = {}
-- What the aura rows show: tracked debuffs in their sorted order, the buffs while the Buff rows module is on, and
-- Keep up and missing family tiles. keepUp, missing and seen are the saved tables
-- themselves, which their setters change in place, and updateAuras sets keepUp and missing each redraw.
local auraFilters = {
  tracked = function(kind, sprite)
    return auralists.tracked(kind, saved.tracked(kind), sprite)
  end,
  -- ruleState is refilled before the rows are built. A buff whose time a cooldown icon shows leaves the rows when that
  -- icon's bar says so.
  shows = function(kind, sprite)
    return not (kind == "buffs" and bars.hidden[sprite])
      and showrules.weaponPasses(saved.auraRule(kind, sprite), ruleState)
  end,
  buffs = true,
  keepUp = NONE,
  missing = nil,
  seen = saved.seenFamilies(),
  rank = rank,
}

-- Whether a var the bars show has changed since they were last drawn. A varbit's change arrives under its base var's
-- name, so a bar's varbits are watched by theirs.
local barsChanged = false
-- Whether stacks a cooldown icon shows have changed since the icons were last drawn.
local iconsChanged = false
-- Whether an ammo's stacks bar is on, which reads the game's buff and debuff bars whatever ammo is in use.
local function ammoBarOn()
  return on.resourceBars and (saved.bars().ammoStacks.on or saved.bars().wenStacks.on)
end
-- Whether the ammo icon or the ammo text is on, or a cooldown bar holds the Ammo in use tile, which read the ammo or
-- spell in use.
local function ammoShown()
  local shown = saved.ammo()
  return shown.icon.on or shown.text.on or on.cooldownBars and bars.holdsAmmo(tracker.style(), adapter.hands())
end
-- The src/ammo model last read, which the Ammo in use tile shows.
local ammoInUse = nil
for _, spender in ipairs(frames.SPENDERS) do
  for _, name in ipairs({ spender.var, spender.balanceVar }) do
    local varbit = adapter.varbit(name)
    if varbit ~= nil then
      frames.VARS[varbit.base] = true
    end
  end
end
Event.VarTransmit.Subscribe("cooldowns", function(e)
  local name, old, new = adapter.varChange(e)
  gameui.varChanged()
  if frames.VARS[name] and old ~= new then
    barsChanged = true
    iconsChanged = iconsChanged or frames.ICON_VARS[name] == true
  end
  -- WORLDMAP_FOCUS holds -1 while the world map is closed and a component id while it is open.
  if name == "WORLDMAP_FOCUS" then
    mapOpen = new ~= -1
    showHud()
  end
  -- The base var of the Metrics window's settings, precise values among them.
  if name == "TELEMETRY_SETUP" then
    preciseStale = true
  end
  if name == "COMBATV2_MAINHAND_STYLE" or name == "COMBATV2_OFFHAND_STYLE" then
    adapter.gearChanged()
    barsChanged = true
  end
  if old ~= new and book.watches(name) then
    unlocksStale = true
  end
  -- A quiver's slot switch changes no worn item, and a spell cast changes the spell shown.
  if (name == "QUIVER_ACTIVE_AMMO" or name == "COMBATV2_LAST_MAGIC_SPELL") and old ~= new then
    adapter.ammoChanged()
    barsChanged = barsChanged or ammoShown() or ammoBarOn()
  end
  tracker.onVar(name, old, new)
  channelTracker.onVar(name, old, new)
  effectsTracker.onVar(name, old, new)
  fightTracker.onVar(name)
end)
Event.Draw.Subscribe("gameui", gameui.onFrame)

-- Event.Logic runs 50 times a second, so each of its ticks is 0.02 s.
local LOGIC_SECONDS = 0.02
-- Logic ticks since the last server tick, and the action bar slots and stacks read on it.
local logicTicks = 0
local slots = {}
local stacks = nil
-- Refills ruleState from the weapon worn and the fight, and returns it.
local function rules()
  ruleState.style = tracker.style()
  ruleState.hands = adapter.hands()
  ruleState.inCombat = nil
  if inCombat ~= nil then
    ruleState.inCombat = inCombat == 1
  end
  ruleState.hasTarget = hasTarget
  ruleState.configuring = optionsWindow ~= nil and optionsWindow.configuring()
  ruleState.stackStyle = optionsWindow ~= nil and optionsWindow.stackStyle() or nil
  return ruleState
end

-- Shows each bar's tiles for the worn weapon's style, with the queued ability's tile marked, each running buff's
-- time and the ammo in use as last read, and runs the global cooldown bar and the swipe over each ready tile. Returns
-- whether a bar's bounds changed.
local globalCooldown = {}
-- The debuffs on the target from the last redraw, whether they are sure to be its own, and the src/auras model of one,
-- which a cooldown icon and a custom buff group show.
local onTarget = NONE
local targetSettled = false
local function targetDebuff(sprite)
  return auraTracker.targetDebuff(sprite, onTarget, effectsTracker.timers(), effectsTracker.debuffs().stacks)
end
local function updateGroups()
  local queuedIcon = adapter.slotSprite(tracker.queued())
  local since = logicTicks * LOGIC_SECONDS
  local g = globalCooldown
  g.remaining, g.length, g.start = tracker.globalCooldown()
  elements.globalbar.setGlobal(since, g.remaining, g.length)
  local running = g.remaining ~= nil and g or nil
  local debuffs = targetSettled and targetDebuff or nil
  return bars.update(rules(), slots, stacks, queuedIcon, since, auraTracker.buff, ammoInUse, running, debuffs)
end

-- Shows a channel, cooldown or queue change on the Logic tick after its vars arrive, and counts the cast bar and
-- cooling tiles down each tick, filling the global cooldown bar, running the queued tile's border, draining the aura
-- rows' timer bars and easing the health, prayer, adrenaline and familiar bars to their new fills. With nothing
-- channelling, cooling, queued, draining, easing or in the global cooldown it makes no client calls.
Event.Logic.Subscribe("hud", function()
  logicTicks = logicTicks + 1
  if wants.channel and channelTracker.changed() then
    elements.castbar.update(channelTracker.model())
  end
  elements.castbar.step(LOGIC_SECONDS)
  if tracker.changed() and updateGroups() then
    optionsWindow.placeAll()
  end
  local since = logicTicks * LOGIC_SECONDS
  elements.globalbar.step(since)
  elements.player.ease(LOGIC_SECONDS)
  elements.target.ease(LOGIC_SECONDS)
  elements.resource.ease(LOGIC_SECONDS)
  elements.familiarLife.ease(LOGIC_SECONDS)
  elements.familiarPoints.ease(LOGIC_SECONDS)
  bars.step(since, LOGIC_SECONDS)
  for name in pairs(view.AURA_STYLES) do
    elements[name].step(since, LOGIC_SECONDS)
  end
  buffGroups.step(since)
end)
-- Lights the cooldown tiles bound to the key pressed, unless it was typed into chat or one of RuneUI's text fields.
local presses = keypress.tracker(function()
  return adapter.typedLength() + controls.edits()
end)
local function showPress()
  bars.press(presses.shown())
end
Event.KeyDown.Subscribe("press", function(e)
  if not e.isRepeat then
    presses.down(e.gameKey)
  end
end)
Event.KeyUp.Subscribe("press", function(e)
  presses.up(e.gameKey)
end)
Event.WindowFocusChanged.Subscribe("press", function(e)
  if not e.hasFocus then
    presses.release()
  end
end)
Event.Logic.Subscribe("press", function()
  presses.step(LOGIC_SECONDS)
  showPress()
end)
-- HUD tooltips show while Shift is held, tracked from Shift's own key events. Losing focus counts as a release,
-- since Shift's KeyUp then goes to another window.
Event.KeyDown.Subscribe("tooltip", function(e)
  if e.gameKey == GameKey.SHIFT then
    tooltip.shift(true)
    rowTooltip.shift(true)
  end
end)
Event.KeyUp.Subscribe("tooltip", function(e)
  if e.gameKey == GameKey.SHIFT then
    tooltip.shift(false)
    rowTooltip.shift(false)
  end
end)
Event.WindowFocusChanged.Subscribe("tooltip", function(e)
  if not e.hasFocus then
    tooltip.shift(false)
    rowTooltip.shift(false)
  end
end)

Event.InventoryAdded.Subscribe("lantern", adapter.inventoryChanged)
Event.InventoryUpdated.Subscribe("lantern", adapter.inventoryChanged)

-- What the look was built from, as it is rebuilt only after an appearance, resource bar or party tier change or a
-- weapon swap.
local lookVersion = nil
local lookBars = nil
local lookParty = nil
local lookStyle = nil

-- Gives every element the current look. Returns whether an element's bounds changed.
local function restyle()
  local equipped = tracker.style()
  local version, barsVersion, partyVersion = saved.appearanceVersion(), saved.barsVersion(), saved.partyVersion()
  if
    look ~= nil
    and lookVersion == version
    and lookBars == barsVersion
    and lookParty == partyVersion
    and lookStyle == equipped
  then
    return false
  end
  look = styling.look(saved.appearance(), equipped, saved.bars(), saved.partyTiers())
  lookVersion, lookBars, lookParty = version, barsVersion, partyVersion
  lookStyle = equipped
  rowCells.setLook(look)
  names.setLook(look.plates)
  return view.setLook(elements, look)
end

-- The player's own name and lifepoints as the party grid's model takes them, refilled each tick, the group
-- window as last read.
local own = {}
local groupReads = { open = false }
-- Server ticks between reads of the game's friends, clan and chat lists, 30 s, and the ticks since the last.
local RELATION_TICKS = 50
local relationTicks = RELATION_TICKS
-- Server ticks between catching up with the entities in view and the ignore list, which send no reliable change.
local SYNC_TICKS = 5
local syncTicks = SYNC_TICKS
local groupSidebar

-- Redraws the party grid from the game's group window and the player's own lifepoints, reading neither and hiding
-- the grid while the Party frames module is off. Returns whether its bounds changed.
local GROUP_CLOSED = { open = false }
local NO_PARTY = { hidden = true }
local function updateParty(playerReads)
  groupReads = wants.group and adapter.groupReads() or GROUP_CLOSED
  partyTracker.read(groupReads)
  own.name = playerReads.name
  names.setSelf(own.name)
  own.lifepoints = playerReads.lifepoints
  own.max = frames.labelMax(playerReads.lifepointsLabel)
  elements.party.inUse = on.party
  return elements.party.update(on.party and partyTracker.model(own, saved.partyTiers()) or NO_PARTY)
end

-- Stands the party grid and the sidebar in for the game's group window while the setting is on, by
-- src/sidebar's mode, each server tick. With the setting off or the world map open, everything goes back.
-- - Alone in a window frame of its own, the window is held transparent, so no window tabbed beside it is
--   touched. The hold outlasts a closed window, so the window is never seen on opening. While it is open, each
--   of its buttons sits under a tile of the sidebar, or Leave Group alone under the folded sidebar's one tile,
--   and the layers above its rows are sized round the party cells, so each member row's click area sits under
--   that member's cell. The layers take the sidebar in only while the cursor is on it.
-- - Sharing its frame, the window shows as the game draws it, the sidebar shows only the group's size and Ready
--   text, and a party cell covers each member row's name, number and bar.
local function updateSidebar()
  local state = saved.sidebar()
  local open = groupReads.open
  local mode = sidebar.mode({
    on = state.on,
    collapsed = state.collapsed,
    map = mapOpen,
    frame = state.on and not mapOpen and adapter.groupFrame() or nil,
    open = open,
    members = open and #groupReads.rows or 0,
    canDraw = groupSidebar.canDraw(),
  })
  local held = mode.held
  -- The window's buttons and rows are moved only while it is held and open.
  local placed = held and open
  local rows = placed and #groupReads.rows or 0
  gameui.holdGroupWindow(held, rows, open, mode.tiles)
  local buttons = nil
  if placed then
    buttons = adapter.groupButtons()
  elseif mode.sidebar == "status" and not state.collapsed then
    buttons = sidebar.status(adapter.groupButtons())
  end
  local column, moved = groupSidebar.update(mode.sidebar ~= nil, buttons)
  if moved then
    optionsWindow.placeAll()
  end
  local boxes = placed and elements.party.rowBoxes() or nil
  gameui.spreadGroupWindow(boxes, rows, held and column or nil, groupSidebar.hovered)
  if held and column ~= nil then
    gameui.placeGroupButtons(column)
  end
  gameui.placeGroupRows(boxes, rows)
  local cellBoxes = mode.cells and adapter.groupRowBoxes(#groupReads.rows) or nil
  local model = NO_ROW_CELLS
  if cellBoxes ~= nil then
    local left, up = hudparts.screenPos(rowCells.layer, 0, 0)
    model = partyTracker.rowModel(own, saved.partyTiers(), cellBoxes, left, up)
  end
  rowCells.update(model)
end

-- The src/ammo model of the ammo or spell in use for the worn weapon's style, or nil with none or while
-- nothing shows it, which then reads nothing.
local function ammoModel()
  if not (ammoShown() or ammoBarOn()) then
    return nil
  end
  local style = tracker.style()
  local reads = style == "ranged" and adapter.ammo() or style == "magic" and adapter.spell() or nil
  return ammo.model(reads, auraTracker.buff, auraTracker.debuff)
end

-- A unit frame's model while its module is off, the reads of a player not read, the target's debuffs while the
-- Target debuffs module is off, and the resource models while neither the resource bars nor the cooldown bars want
-- them.
local NO_FRAME = { hidden = true }
local NO_PLAYER = {}
local NO_DEBUFFS = { sprites = {}, complete = true }
local NO_RESOURCES = { byAbility = {} }
-- The models the frames and resource bars last drew, which their tooltips read: { player, target, bars }.
local drawn = { bars = NO_RESOURCES }

-- Redraws the player frame, target frame and resource bars from the client, the target with a src/targeteffects
-- debuffs() result, reading only what the modules on want. Returns the player and target reads, the target model and
-- whether an element's bounds changed.
local function updateBars(appearance, debuffs)
  local playerReads = wants.player and adapter.playerReads() or NO_PLAYER
  elements.player.inUse = on.playerFrame
  drawn.player = on.playerFrame and frames.player(playerReads, appearance.lifepoints, appearance.prayerText) or NO_FRAME
  elements.player.update(drawn.player)
  local targetReads = adapter.targetReads(wants.effects and debuffs or NO_DEBUFFS, not wants.target)
  local target = frames.target(targetReads, appearance.lifepoints)
  elements.target.inUse = on.targetFrame
  drawn.target = on.targetFrame and target or NO_FRAME
  elements.target.update(drawn.target)
  hasTarget = not target.hidden
  local inUse = ammoModel()
  ammoInUse = inUse
  local models = NO_RESOURCES
  if wants.resources then
    local resourceReads = adapter.resourceReads(frames.SPENDERS)
    resourceReads.ammo = ammoBarOn() and ammo.rows(auraTracker.buff, auraTracker.debuff, inUse and inUse.bar) or nil
    models = frames.resources(resourceReads, saved.markers())
  end
  stacks = models.byAbility
  drawn.bars = models
  local state = rules()
  local moved = resources.update(models, state)
  for _, def in ipairs(savedammo.ELEMENTS) do
    local element = saved.ammo()[def.id]
    local shows = state.configuring or showrules.passes(element.rule, state)
    moved = elements[def.element].update(inUse, element, shows) or moved
  end
  return playerReads, targetReads, target, moved
end

-- updateBars, then the party grid and the target's debuff timers. Returns the target model and whether an element's
-- bounds changed.
local function updateFrames(appearance)
  barsChanged = false
  local playerReads, targetReads, target, moved = updateBars(appearance, effectsTracker.debuffs())
  if wants.effects then
    effectsTracker.observe(targetReads.target, target.debuffs or NONE)
  end
  if updateParty(playerReads) then
    moved = true
  end
  return target, moved
end

-- Redraws the bars on the Logic tick after a var they show changes. A server tick's changes arrive right after its
-- ServerLogic, so the redraw there alone would show them a tick late. The debuff rows keep to the server tick.
Event.Logic.Subscribe("bars", function()
  if not barsChanged then
    return
  end
  barsChanged = false
  local had = hasTarget
  local _, _, _, moved = updateBars(saved.appearance(), NO_DEBUFFS)
  -- A cooldown bar can show only with a target.
  local stale = iconsChanged or hasTarget ~= had
  iconsChanged = false
  -- The debuffs read on the server tick are not a new target's.
  targetSettled = targetSettled and hasTarget == had
  if stale and updateGroups() then
    moved = true
  end
  if moved then
    optionsWindow.placeAll()
  end
end)

-- Redraws the cast bar and cooldown groups from the trackers and the action bars. Returns whether a group's
-- bounds changed.
local function updateCooldowns()
  -- This redraw covers any change waiting for the next Logic tick.
  channelTracker.changed()
  tracker.changed()
  if wants.channel then
    elements.castbar.update(channelTracker.model())
  end
  slots = wants.slots and adapter.barSlots() or NONE
  return updateGroups()
end

-- The src/modules module each aura row shows under. The upkeep row also shows under Missing buffs, holding only
-- the missing tiles while the Buff rows module is off.
local ROW_MODULES = {
  combatBuffs = "buffRows",
  upkeepBuffs = "buffRows",
  playerDebuffs = "playerDebuffs",
  targetDebuffs = "targetDebuffs",
}

-- Where the custom buff groups find what they hold.
local groupModels = {
  buff = auraTracker.buff,
  ability = function(key)
    return tracker.buff(key, auraTracker.buff)
  end,
  player = auraTracker.debuff,
  target = targetDebuff,
}

-- Redraws each aura row for the debuffs onTarget and each custom buff group, and empties each row whose module is off.
-- Returns whether a row's bounds changed.
local function updateAuras(asBars)
  local conjures = 0
  for _, spirit in ipairs(spirits.LIST) do
    conjures = conjures + (book.unlocked(spirit.conjure) and 1 or 0)
  end
  auraTracker.setConjures(conjures)
  auraFilters.buffs = on.buffRows
  auraFilters.keepUp = on.missingBuffs and saved.keepUp() or NONE
  auraFilters.missing = on.missingBuffs and saved.missingBuffs() or nil
  rules()
  -- Listing each debuff seen puts it on the Buffs page; seeDebuff saves only a new one.
  for _, sprite in ipairs(onTarget) do
    saved.seeDebuff("target", sprite)
  end
  local moved = false
  local timers, counts = effectsTracker.timers(), effectsTracker.debuffs().stacks
  for name, models in pairs(auraTracker.rows(saved.auras(), onTarget, auraFilters, timers, counts)) do
    local shown = on[ROW_MODULES[name]] or name == "upkeepBuffs" and on.missingBuffs
    elements[name].inUse = shown
    if elements[name].update(shown and models or NONE, asBars, saved.auraTimers(name)) then
      moved = true
    end
  end
  return buffGroups.update(groupModels, asBars, on.buffRows) or moved
end

-- Whether the meter was on, and the appearance version and precise values setting it was last drawn from.
local meterOn = false
local meterVersion = nil
local meterPrecise = nil

-- Redraws the damage meter when its fight, the appearance or the precise values setting changed. Returns whether
-- its bounds changed.
local function updateMeter(appearance)
  -- Turning the meter on starts from no fight, since casts and damage went untracked while it was off.
  if appearance.meter and not meterOn then
    fightTracker = fights.tracker()
  end
  meterOn = appearance.meter
  local changed = fightTracker.changed()
  local version = saved.appearanceVersion()
  if not changed and version == meterVersion and precise == meterPrecise then
    return false
  end
  meterVersion = version
  meterPrecise = precise
  return elements.meter.update(appearance, fightTracker.model(), precise)
end

-- The minimap's box as last read and whether it showed, the server ticks until it is read again, and the
-- appearance version the button was last drawn from. The minimap moves only when the player rearranges the game's
-- interface, so a button on its border reads the box every MAP_WAIT ticks and a free or hidden one never does.
local MAP_WAIT = 5
local mapBox = { x = 0, y = 0, w = 0, h = 0 }
local mapWait = 0
local mapVersion = nil

local function readMinimap()
  local x, y, w, h = adapter.minimapBox()
  if x == nil then
    return nil
  end
  mapBox.x, mapBox.y, mapBox.w, mapBox.h = x, y, w, h
  return mapBox
end

-- Places the minimap button after an appearance change, and on its schedule while it rides the border.
local function updateMinimap(appearance)
  local version = saved.appearanceVersion()
  local locked = appearance.minimapButton and appearance.minimapLock
  mapWait = mapWait - 1
  if version == mapVersion and (not locked or mapWait > 0) then
    return
  end
  mapVersion = version
  mapWait = MAP_WAIT
  minimapIcon.update(appearance, locked and readMinimap() or nil)
end

-- Feeds the fight tracker one server tick: combat is COMBATV2_PLAYER_IS_IN_COMBAT as just read. The Metrics total
-- and the boss bar are read only while a fight runs or still waits for its total, so a tick out of combat reads
-- neither. Saves a boss fight on the tick it ends.
local function tickMeter(combat)
  if preciseStale then
    preciseStale = false
    precise = adapter.preciseValues()
  end
  fightReads.inCombat = combat == 1
  if fightReads.inCombat or fightTracker.wantsTotal() then
    fightReads.total, fightReads.shown, fightReads.open = adapter.metricsDamage()
    fightReads.boss = adapter.bossName()
  else
    fightReads.total, fightReads.shown, fightReads.open, fightReads.boss = nil, false, false, nil
  end
  local finished = fightTracker.onTick(fightReads, adapter.justUsed)
  -- A fight is saved when a boss bar showed in it and its damage was read.
  if finished ~= nil and finished.boss and finished.damage ~= nil then
    fightLog.add(finished, adapter.runeday(), adapter.clockText())
  end
end

-- The tooltips of the frames, resource bars, cast bar and ammo in use.
local barTips = bartips.create({
  elements = elements,
  tooltip = tooltip,
  model = function(name)
    if name == "castbar" then
      return channelTracker.model()
    elseif name == "ammoIcon" or name == "ammoText" then
      return ammoInUse
    end
    return drawn[name] or drawn.bars[name]
  end,
  look = function()
    return look
  end,
})

-- Redraws the whole HUD from the client, each server tick and after a settings change.
local function refresh()
  readModules()
  local appearance = saved.appearance()
  gameui.apply(appearance, saved.windowOpacities(), hides)
  local moved = restyle()
  local target, framesMoved = updateFrames(appearance)
  moved = moved or framesMoved
  onTarget = wants.effects and target.debuffs or NONE
  targetSettled = effectsTracker.settled()
  moved = updateCooldowns() or moved
  moved = updateAuras(appearance.auraBars) or moved
  fightReads.target = hasTarget and target.name ~= "" and target.name or nil
  moved = updateMeter(appearance) or moved
  updateMinimap(appearance)
  showHud()
  -- Anchored elements follow an element whose shown bounds changed.
  if moved then
    optionsWindow.placeAll()
  end
  barTips.update()
  updateSidebar()
  optionsWindow.redrawPage()
end

-- Redraws the HUD from the profile now in use, dropping the look and buff orders built from the last one and
-- taking its Keep up list and families.
local function profileChanged()
  look = nil
  ranksVersion = nil
  auraFilters.seen = saved.seenFamilies()
  refresh()
  optionsWindow.placeAll()
end

-- The role picker, opened from src/rolemenu's Set role entry in a party member's right click menu. Esc closes it
-- before anything under it.
local rolePicker = rolepicker.create(top, {
  tags = partyTracker.tags,
  toggleTag = partyTracker.toggleTag,
  clearTags = partyTracker.clearTags,
  bosses = require("src/bossroles"),
  refresh = refresh,
})

-- The fight history window and the quick list under the damage meter's fights button. Both sit on the plugin
-- layer and hold nothing while closed.
local history = historywindow.create(top, {
  fights = function()
    return fightLog
  end,
  rate = function()
    return saved.appearance().meterRate
  end,
})
local fightList = fightlist.create(top, {
  pick = history.open,
  changed = elements.meter.setListOpen,
})
meterDeps.fights = function()
  local at = elements.meter.layer.xyGlobal
  if fightList.isOpen() or at == nil then
    fightList.close()
    return
  end
  local bounds = elements.meter.bounds
  fightList.open({ x = at.x, y = at.y, w = bounds.w, h = bounds.h }, fightLog.list(), saved.appearance().meterRate)
end

optionsWindow = options.create(top, {
  saved = saved,
  typed = adapter.typedLength,
  history = history.open,
  tracker = tracker,
  elements = elements,
  view = view,
  stackAway = resources.away,
  auraInfo = auraNames.info,
  readItem = adapter.readItem,
  describe = adapter.structInfo,
  book = book,
  cooldown = adapter.abilityCooldown,
  room = function(tiles)
    return view.roomFor(hud, tiles)
  end,
  windows = windowskin.windows,
  refresh = refresh,
  configured = showHud,
  profileChanged = profileChanged,
  escape = function()
    local open = rolePicker.isOpen()
    rolePicker.close()
    if minimapIcon.cancel() or elements.meter.cancel() or open then
      return true
    end
    -- Esc closes the quick list, then puts a dragged history window back, then closes it.
    if fightList.isOpen() then
      fightList.close()
      return true
    end
    if history.isOpen() then
      if not history.cancel() then
        history.close()
      end
      return true
    end
    return false
  end,
})
-- A drag of the damage meter's grip re-places what is anchored to it, and its release saves the size.
meterDeps.moved = optionsWindow.placeAll
meterDeps.resized = function(width, rows)
  saved.setAppearance("meterWidth", width)
  saved.setAppearance("meterRows", rows)
  refresh()
end
-- A click on the minimap button opens the options, and a drag saves where it was left.
minimapDeps.open = function()
  optionsWindow.open()
end
minimapDeps.box = readMinimap
minimapDeps.moved = function(lock, spot, x, y)
  saved.setAppearance("minimapLock", lock)
  if lock then
    saved.setAppearance("minimapSpot", spot)
  else
    saved.setAppearance("minimapX", x)
    saved.setAppearance("minimapY", y)
  end
  refresh()
end
-- The right click menu over the minimap button gets Edit mode, unless it is open, and the ribbon's switches: out
-- of combat fading, action bar fading and hiding the button.
Event.MiniMenuReady.Subscribe("runeuiMinimap", function(e)
  if minimapIcon.hovered then
    if not optionsWindow.editing() then
      adapter.addMenuEntry(e, "Edit mode", optionsWindow.edit)
    end
    local appearance = saved.appearance()
    for _, switch in ipairs(ribbon.SWITCHES) do
      adapter.addMenuEntry(e, ribbon.menuText(switch, appearance), optionsWindow.flip, switch)
    end
  end
end)
-- Moves a held grip or scrollbar thumb on the damage meter, a held history window or its thumb, and a held
-- minimap button. Each returns before reading the mouse while nothing is held.
Event.Draw.Subscribe("meter", function()
  elements.meter.follow()
  history.follow()
  minimapIcon.follow()
end)

-- The sidebar draws over the game's own buttons, so it sits on the plugin layer, and is one of the elements so
-- edit mode places it.
groupSidebar = sidebar.create(top, {
  saved = saved,
  blocked = optionsWindow.configuring,
  changed = refresh,
})
elements.sidebar = groupSidebar
view.holdable({ groupSidebar }, true)

-- Opens the picker for the member called name beside their cell over the game's group window, else their party cell,
-- or mid screen when they have left the group while the menu was open.
local function pickRole(name)
  local x, y = rowCells.cornerOf(name)
  if x == nil then
    x, y = elements.party.cornerOf(name)
  end
  if x ~= nil then
    rolePicker.open(name, x + 4, y)
  else
    rolePicker.open(name, (tonumber(top.width) or 0) // 2, (tonumber(top.height) or 0) // 3)
  end
end

-- Set role over a party member. The row makes no client call while the group window is closed or lists no one, and two
-- reads for an entry that is not on an interface, and a hovered cell makes none.
local roleMenu = rolemenu.create({
  row = function(e)
    if not groupReads.open or #groupReads.rows == 0 then
      return nil
    end
    local row = adapter.groupRowEntry(e)
    local member = row and groupReads.rows[row]
    return member and member.name
  end,
  hovered = function()
    return rowCells.hovered() or elements.party.hovered()
  end,
  pick = pickRole,
  add = adapter.addMenuEntry,
})
Event.MiniMenuEntryAdded.Subscribe("runeuiRole", roleMenu.entry)
Event.MiniMenuReady.Subscribe("runeuiRole", roleMenu.ready)

-- The Hide nameplate and Show nameplate entries at the bottom of an NPC's or player's right click menu. find
-- gives no name while that kind's names are off, and nothing is read while both are.
local plateMenu = platemenu.create({
  find = names.find,
  toggle = {
    npc = function(name)
      saved.setNpcHidden(name, not saved.npcHidden(name))
    end,
    player = names.togglePlayer,
  },
  add = adapter.addMenuEntry,
})
Event.MiniMenuEntryAdded.Subscribe("runeuiPlates", function(e)
  local appearance = saved.appearance()
  if appearance.nameplates or appearance.enemyNames then
    plateMenu.entry(adapter.entityEntry(e))
  end
end)
Event.MiniMenuReady.Subscribe("runeuiPlates", plateMenu.ready)
-- Hide <buff> at the bottom of the right click menu over a HUD buff or debuff while Shift shows its tooltip.
local hideMenu = hidemenu.create({
  saved = saved,
  elements = elements,
  groups = buffGroups,
  info = auraNames.info,
  add = adapter.addMenuEntry,
  changed = refresh,
})
Event.MiniMenuReady.Subscribe("runeuiHide", hideMenu.ready)
-- Remove <name>, on the Buffs page Bar colour, and in the Cooldown manager Change icon and Background colour, at the
-- bottom of the right click menu over an icon on the options window.
Event.MiniMenuReady.Subscribe("runeuiRemove", function(e)
  optionsWindow.menuEntries(e, adapter.addMenuEntry)
end)

Event.GameStateChanged.Subscribe("profiles", function(e)
  if e.newState == GameState.GAME then
    characterPending = true
    preciseStale = true
    unlocksStale = true
    book.retry()
  end
end)

-- XP sends a change on every hit, and only a level that changed can unlock an ability.
Event.SkillTransmit.Subscribe("unlocks", function(e)
  if e.oldGameplayLevel ~= e.newGameplayLevel then
    unlocksStale = true
  end
end)

-- The buff bars' reads while no module wants them.
local NO_AURAS = { buffs = {}, debuffs = {} }
-- Whether the first Draw frame since the last server tick has read the buff bars and redrawn the HUD.
local tickArrived = true

Event.ServerLogic.Subscribe("refresh", function()
  if characterPending and readCharacter() then
    profileChanged()
  end
  readModules()
  logicTicks = 0
  if wants.channel then
    channelTracker.onTick()
  end
  if wants.effects then
    effectsTracker.onTick(adapter.iconStruct)
  end
  -- The var sends no changes, so it is read each tick, and only while the Out of combat setting, a bar's show rule
  -- or the damage meter uses it.
  local needed = autohide.reads(saved.appearance()) or bars.usesCombat() or resources.usesCombat()
  local metered = saved.appearance().meter
  local combat = (needed or metered) and adapter.playerVar("COMBATV2_PLAYER_IS_IN_COMBAT") or nil
  inCombat = needed and combat or nil
  if metered then
    tickMeter(combat)
  end
  -- The game's friends, clan and chat lists send no change, so they are read every RELATION_TICKS while names
  -- are shown, and on the first tick after they are turned on.
  local appearance = saved.appearance()
  local named = appearance.nameplates
  relationTicks = named and relationTicks + 1 or RELATION_TICKS
  if relationTicks > RELATION_TICKS then
    relationTicks = 0
    names.setRelations(adapter.relationNames(), adapter.chatColours())
  end
  syncTicks = syncTicks + 1
  if syncTicks > SYNC_TICKS then
    syncTicks = 0
    syncEntities(wants.players, appearance.enemyNames)
    local ignored = named and adapter.ignoredNames()
    if ignored then
      names.setIgnored(ignored)
    end
  end
  inPvp = (named or appearance.enemyNames) and adapter.playerVar("WILDY_PVP_OPTED_IN") == 1
  if appearance.enemyNames then
    names.setBoss(adapter.bossName())
    names.tick(adapter.selfPlace())
  else
    names.tick(nil)
  end
  rolePicker.tick()
  if not characterPending and book.step() then
    tracker.seed(book.info())
    tracker.seed(saved.known())
    -- Cooldowns running since before the plugin loaded send no change until they next fire.
    for _, name in ipairs(cooldowns.loadVars(book.rows())) do
      local value = adapter.playerVar(name)
      if type(value) == "number" then
        tracker.seedVar(name, math.floor(value))
      end
    end
  elseif unlocksStale and not characterPending then
    unlocksStale = false
    book.relock()
  end
  tracker.wear(adapter.weapons(), essences.update(adapter.amuletChange()))
  local learned = tracker.onTick(adapter.justUsed)
  if learned ~= nil then
    saved.learn(learned.key, learned.name, learned.icon)
  end
  -- The cooldown tiles count down from this tick, so they are rebuilt from it now, as the HUD's redraw waits for
  -- the next frame.
  if updateGroups() then
    optionsWindow.placeAll()
  end
  tickArrived = false
end)

-- Reads the game's buff bars and redraws the HUD on the first Draw frame after a server tick. The tick's changes
-- arrive after its ServerLogic and before that frame, so the buff rows and action bar slots read then show the same
-- tick as the game's own interfaces. Every other frame returns before any client call.
Event.Draw.Subscribe("tick", function()
  if tickArrived then
    return
  end
  tickArrived = true
  local auraReads = (wants.auras or ammoShown() or ammoBarOn()) and adapter.auraReads() or NO_AURAS
  for _, found in ipairs(auraTracker.onTick(auraReads)) do
    saved.learnAura(found.sprite, found.category)
    saved.seeBuff(found.sprite)
  end
  for _, read in ipairs(auraReads.debuffs) do
    saved.seeDebuff("player", read.sprite)
  end
  refresh()
end)
refresh()

function PluginShutdown()
  rolePicker.close()
  rolePicker.tick()
  gameui.restore()
  optionsWindow.shutdown()
  names.destroy()
  fightList.close()
  history.destroy()
  minimapIcon.destroy()
  elements.meter.destroy()
  for _, element in pairs(elements) do
    element.layer:Destroy()
  end
  rowCells.layer:Destroy()
  tooltip.destroy()
  rowTooltip.destroy()
end

log("loaded")
