-- Reads the game client for the rest of RuneUI: vars, the labels and slots of the game's interfaces, ability
-- and effect structs, worn gear and PersistentDB. Every read goes through pcall and comes back as a plain
-- table or value that the pure modules take, and any read can be nil: interfaces unload, and vars are nil
-- before login. src/game/gameui restyles the game's interfaces; this module only reads them, and adds the right click
-- menu entries src/game/menus lists.
local icons = require("src/data/icons")
local ids = require("src/data/ids")
local interfaces = require("src/game/interfaces")
local sprites = require("src/data/gameids").Sprite
local util = require("src/lib/util")

local adapter = {}

local read = interfaces.read
local component = interfaces.component
local guarded = interfaces.guarded
local label = interfaces.label
local MAIN_BAR = interfaces.MAIN_BAR
local TARGET_PANEL = interfaces.TARGET_PANEL
local ACTION_BARS = interfaces.ACTION_BARS
local BUFF_BARS = interfaces.BUFF_BARS
local GROUP_WINDOW = interfaces.GROUP_WINDOW
local GROUP_LIST = interfaces.GROUP_LIST
local METRICS = interfaces.METRICS
local METRICS_COMBAT = interfaces.METRICS_COMBAT
-- Member rows read from the group window, the most the party grid shows.
local MAX_GROUP_ROWS = 30
-- Slots past the last filled one that a buff can fill at once, such as a potion's several effects.
local FILL_AHEAD = 8
-- Server ticks between reads of every action bar keybind label. A slot's label is also read when its icon
-- changes, so a bar swap shows at once and a rebind within a few seconds.
local KEYBIND_TICKS = 8

local function varValue(domain, name)
  local v = read(var[domain], name)
  if v ~= nil then
    return read(v, "value")
  end
end

-- The value of the VarPlayer var name, such as COMBATV2_MAINHAND_STYLE, or nil before login. A struct var reads as
-- the struct, so this gives its id, which is what the var's changes send.
function adapter.playerVar(name)
  local value = varValue("VarPlayer", name)
  if type(value) == "userdata" or type(value) == "table" then
    return read(value, "id")
  end
  return value
end

-- The text the player is typing in each chat window.
local TYPED = {
  "CHATINPUT",
  "CHATINPUT2",
  "CHATINPUT3",
  "CHATINPUT4",
  "CHATINPUT5",
  "CHATINPUT6",
  "CHATINPUT8",
  "CHATINPUT_GROUP_IRONMAN",
  "CHATINPUT_TWITCH",
}

-- How many characters the player has typed and not sent. Only the count is used, to tell typing from a keybind.
function adapter.typedLength()
  local length = 0
  for _, name in ipairs(TYPED) do
    local text = varValue("VarClient", name)
    length = length + (type(text) == "string" and #text or 0)
  end
  return length
end

-- Whether a game window takes the keyboard, as a number prompt and a message box do, so that no key reaches the action
-- bars. The game's keyboard manager lists there what else is listening, and reads 0 for nothing.
function adapter.keysTaken()
  return (varValue("VarClient", "KEYBOARD_MANAGER_SECONDARY_SYSTEMS_1") or 0) > 0
end

-- The VarPlayer varbit name as { base, mask }: its base var's name and the bits it covers, or nil when the
-- client lacks it.
adapter.varbit = guarded(function(name)
  local varbit = var.VarPlayer[name]
  return { base = varbit.baseVar.configName, mask = varbit.varBitMask }
end)

-- The quest with config name name as { name, finished, base }: whether the player has finished it, and the name of the
-- base var that holds their progress, or nil when the client lacks it.
adapter.quest = guarded(function(name)
  local quest = config.Quest[name]
  local progress = read(quest.masterQuestVars[1], "varPlayer")
  return {
    name = quest.name,
    finished = quest.hasFinishedQuest,
    base = read(read(progress, "baseVar") or progress, "configName"),
  }
end)

-- Name, old value and new value of an Event.VarTransmit payload.
function adapter.varChange(e)
  return read(e.var, "configName") or "", e.oldValue, e.newValue
end

-- Player ----------------------------------------------------------------------------------------------------

-- What src/track/frames builds the player frame from. The maximum lifepoints and prayer come from the main action
-- bar's stat labels, since no var holds them.
function adapter.playerReads()
  local available = Player.IsAvailable()
  local entity = available and Player.GetEntity() or nil
  return {
    available = available,
    name = entity and read(entity, "displayName"),
    lifepoints = varValue("VarPlayer", "LIFEPOINTS"),
    lifepointsLabel = label(MAIN_BAR, table.unpack(interfaces.LIFEPOINTS_LABEL)),
    prayerValue = varValue("VarPlayer", "PRAYER_POINTS"),
    prayerLabel = label(MAIN_BAR, table.unpack(interfaces.PRAYER_LABEL)),
  }
end

-- The player's own display name, or nil while no character is in the game.
function adapter.playerName()
  local entity = Player.IsAvailable() and Player.GetEntity() or nil
  return entity and read(entity, "displayName") or nil
end

-- What adapter.weapons read, until the worn gear changes.
local weapons = nil
-- Whether the worn gear has been read for adapter.hands since it changed, and the hands it gave.
local handsRead = false
local hands = nil

-- Whether the worn gear and the backpack have had an update since adapter.amuletChange last ran, and each one's
-- { ids, marks } as it last read them, by GetSlot's index: see readItems.
local updated = { worn = true, pack = true }
local held = { worn = { ids = {}, marks = {} }, pack = { ids = {}, marks = {} } }

-- What adapter.packCount read, by item id, until the backpack changes.
local packCounts = {}

-- Takes InventoryAdded and InventoryUpdated payloads; a worn gear change makes the next read rescan. An
-- inventory without a readable id also rescans, so a misread never leaves the cache stale.
function adapter.inventoryChanged(e)
  local id = read(e.inv, "id")
  if id == nil or id == interfaces.WORN_INV then
    updated.worn = true
    adapter.gearChanged()
  elseif id == interfaces.BACKPACK_INV then
    updated.pack = true
    packCounts = {}
  end
end

local countInPack = guarded(function(item)
  return Inventory.Find(interfaces.BACKPACK_INV):GetTotal(item)
end)

-- How many of the item with the given id the backpack holds, or nil while it does not read. Reads the client once
-- after each change to the backpack.
function adapter.packCount(item)
  if packCounts[item] == nil then
    packCounts[item] = countInPack(item)
  end
  return packCounts[item]
end

-- Makes the next read of the worn gear read the client again.
function adapter.gearChanged()
  handsRead = false
  weapons = nil
  adapter.ammoChanged()
end

-- The worn ammo slot by the client's 1-based index. It holds the quiver while one is worn.
local AMMO_SLOT = 14
-- The ammo and the spell in use as last read, false for none, or nil until read again.
local ammoRead = nil
local spellRead = nil

-- Makes the next read of the ammo or spell in use read the client again, as after a quiver's slot switch or another
-- spell's selection or cast.
function adapter.ammoChanged()
  ammoRead = nil
  spellRead = nil
end

local function readAmmo()
  local item = adapter.playerVar("QUIVER_ACTIVE_AMMO")
  if type(item) ~= "number" or item < 0 then
    local slot = Inventory.Find(interfaces.WORN_INV):GetSlot(AMMO_SLOT)
    item = slot and slot.obj and read(slot.obj, "id")
  end
  if type(item) ~= "number" or item < 0 then
    return false
  end
  local name = adapter.itemName(item)
  if name == nil or name:lower():find("quiver", 1, true) then
    return false
  end
  return { item = item, name = name }
end

-- The ammo in use as src/track/ammo takes it, { item, name }, or nil with none: the quiver's active ammo, else what
-- the ammo slot holds unless that is an empty quiver. Read again only after a gear or ammo change.
function adapter.ammo()
  if ammoRead == nil then
    local ok, found = pcall(readAmmo)
    ammoRead = ok and found or false
  end
  return ammoRead or nil
end

-- The output of the client's enum name for key.
local function enumValue(name, key)
  return config.Enum[name]:GetOutputValue(key)
end

-- The spell the player selected to cast as their basic attack, by its number in the game's list of magic, or nil with
-- none selected or one the list does not name.
local selectedSpell = guarded(function()
  if adapter.playerVar("AUTOCAST_SET") ~= 1 then
    return nil
  end
  local struct = adapter.iconStruct(enumValue("COMBATV2_ABILITIES_MAGIC", adapter.playerVar("AUTOCAST_SPELL")).id)
  return struct and struct.configName:find("^MAGIC_") and struct or nil
end)

local function readSpell()
  local struct = selectedSpell() or adapter.iconStruct(adapter.playerVar("COMBATV2_LAST_MAGIC_SPELL"))
  return struct and { icon = struct.icon, name = struct.name } or false
end

-- The magic spell in use, as src/track/ammo takes it, { icon, name }: the one selected, else the one last cast, or nil
-- when neither reads. Read again only after it changes or the gear does.
function adapter.spell()
  if spellRead == nil then
    local ok, found = pcall(readSpell)
    spellRead = ok and found or false
  end
  return spellRead or nil
end

-- The worn off-hand slot by the client's 1-based index, and COMBATV2_MAINHAND_STYLE with no main-hand weapon.
local OFFHAND_SLOT = 6

local function offhandWorn()
  local slot = Inventory.Find(interfaces.WORN_INV):GetSlot(OFFHAND_SLOT)
  local obj = slot and slot.obj
  return obj ~= nil and obj.id ~= -1
end

-- The worn main-hand and neck slots by the client's 1-based index, and what every Essence of Finality's name holds,
-- in lower case. Each dye colour of the amulet is an item of its own, and two of one colour are the same item.
local MAINHAND_SLOT = 4
local NECK_SLOT = 3
local ESSENCE_NAME = "essence of finality"

-- The item in the slot at index of inv as { id, name, lower }, or nil when it is empty.
local function readSlot(inv, index)
  local slot = inv:GetSlot(index)
  local obj = slot and slot.obj
  local objID = obj and read(obj, "id")
  if objID ~= nil and objID ~= -1 then
    local name = read(obj, "name") or ""
    return { id = objID, name = name, lower = name:lower() }
  end
end

local function readWeapons()
  local inv = Inventory.Find(interfaces.WORN_INV)
  local out = {}
  for _, index in ipairs({ MAINHAND_SLOT, OFFHAND_SLOT }) do
    out[#out + 1] = readSlot(inv, index)
  end
  return out
end

-- Whether each item id seen is an Essence of Finality's.
local isEssence = {}

-- Every slot of the inventory with invID: ids, each one's item id when it is an Essence of Finality or false, and
-- marks, a number each that changes with its item or count.
local function readItems(invID)
  local essences, marks = {}, {}
  for i, slot in ipairs(Inventory.Find(invID):GetSlots()) do
    local objID = read(slot.obj, "id") or -1
    if isEssence[objID] == nil then
      isEssence[objID] = (read(slot.obj, "name") or ""):lower():find(ESSENCE_NAME, 1, true) ~= nil
    end
    essences[i] = isEssence[objID] and objID
    marks[i] = objID * 0x100000000 + (read(slot, "count") or 0)
  end
  return { ids = essences, marks = marks }
end

-- Whether every slot of now holds the item and count it did in was, both lists of marks.
local function sameItems(was, now)
  for i, mark in ipairs(now) do
    if was[i] ~= mark then
      return false
    end
  end
  return #was == #now
end

local function readAmulets()
  local alike = updated.worn and updated.pack
  for kind, invID in pairs({ worn = interfaces.WORN_INV, pack = interfaces.BACKPACK_INV }) do
    if updated[kind] then
      local now = readItems(invID)
      alike = alike and (kind == "worn" or sameItems(held.pack.marks, now.marks))
      held[kind] = now
    end
  end
  return { worn = held.worn.ids[NECK_SLOT] or nil, pack = held.pack.ids, alike = alike }
end

-- Where each Essence of Finality is after the worn gear or the backpack changed, as src/track/amulets takes it: {
-- worn, pack, alike }, by GetSlot's index. The client updates both at once when two amulets with one item id swap,
-- and no item or count in the backpack changes, which is what alike says. nil when nothing changed since the last
-- call or the client does not read.
function adapter.amuletChange()
  if not (updated.worn or updated.pack) then
    return nil
  end
  local ok, change = pcall(readAmulets)
  if not ok then
    return nil
  end
  updated.worn, updated.pack = false, false
  return change
end

-- The worn weapons as src/track/cooldowns wear takes them: a list of { id, name, lower }, main hand first, with lower
-- the name in lower case, or nil when the gear does not read. The same table comes back until the worn gear changes.
function adapter.weapons()
  if weapons == nil then
    local ok, found = pcall(readWeapons)
    weapons = ok and found or nil
  end
  return weapons
end

-- Whether a worn weapon's name holds one of names, in lower case, such as "bow of the last guardian" for any of its
-- kinds.
function adapter.wears(names)
  for _, weapon in ipairs(adapter.weapons() or {}) do
    for _, name in ipairs(names) do
      if weapon.lower:find(name, 1, true) then
        return true
      end
    end
  end
  return false
end

-- The hands the worn weapons take, as src/track/showrules names them: "dual" with a weapon or defender in the
-- off-hand, "two" with a main-hand weapon and an empty off-hand, so a one-hander held alone too, "one" with a shield
-- or no weapon, or nil when the gear does not read. Reads the client once after each gear change.
function adapter.hands()
  if not handsRead then
    local main, off = adapter.playerVar("COMBATV2_MAINHAND_STYLE"), adapter.playerVar("COMBATV2_OFFHAND_STYLE")
    local ok, filled = pcall(offhandWorn)
    if not ok or main == nil or off == nil then
      return nil
    end
    handsRead = true
    if off ~= -1 then
      hands = "dual"
    else
      hands = (main ~= ids.BARE_HANDED and not filled) and "two" or "one"
    end
  end
  return hands
end

local LANTERN = { "soulbound lantern" }

-- What src/track/frames builds the resource bar from. spenders is frames.SPENDERS; each is read by its var name.
-- wearing marks, by the spender's key, each that needs a weapon and has it worn, and balance is whether a worn one's
-- balanceVar reads on. familiar is the familiar's { life, lifeMax, points }, nil with no familiar out, which reads as
-- no lifepoints. berserk says whether Berserk is running.
function adapter.resourceReads(spenders)
  local counts = {}
  local wearing = {}
  local balance = false
  for _, spender in ipairs(spenders) do
    counts[spender.var] = varValue("VarPlayer", spender.var)
    if spender.weapons ~= nil and adapter.wears(spender.weapons) then
      wearing[spender.key] = true
      balance = balance or spender.balanceVar ~= nil and (varValue("VarPlayer", spender.balanceVar) or 0) > 0
    end
  end
  local familiarLife = varValue("VarPlayer", "LORE_FOLLOWER_LIFEPOINTS")
  local familiar = nil
  if type(familiarLife) == "number" and familiarLife > 0 then
    familiar = {
      life = familiarLife,
      lifeMax = varValue("VarPlayer", "LORE_FOLLOWER_BASE_LIFEPOINTS"),
      points = varValue("VarPlayer", "LORE_SPELL_POINTS"),
    }
  end
  return {
    adrenaline = varValue("VarPlayer", "SA_ENERGY"),
    spenders = counts,
    lantern = adapter.wears(LANTERN),
    berserk = (varValue("VarPlayer", "COMBATV2_BUFF_MELEE_BERSERK_ACTIVE") or 0) > 0,
    familiar = familiar,
    wearing = wearing,
    balance = balance,
  }
end

-- Target ----------------------------------------------------------------------------------------------------

-- The sprite icon component c shows, minus the item id for one that shows an item, or -1 or nil for none.
function adapter.iconOf(c)
  local sprite = read(c, "spriteID")
  if sprite == -1 then
    local objID = read(c, "associatedObjectID")
    if objID ~= nil and objID >= 0 then
      return -objID
    end
  end
  return sprite
end

-- The most lifepoints of the boss the boss bar names.
local BOSS_MAX = "ACTIVITY_PROGRESS_BAR_ACTIVE_MAX_PROGRESS"

-- The percent of its health left that the game's target panel gives the target, still read once there is none.
function adapter.targetPercent()
  return varValue("VarClient", "COMBATV2_TARGET_SIDE_PANEL_HEALTH")
end

-- What src/track/frames builds the target frame from, or { target = -1 } alone with no target. The debuffs come from
-- effects, the src/track/targeteffects debuffs() result, followed while it is not complete by those in the panel's
-- debuff slots that it does not know. With bare true, reads only what tells whether there is a target: its id, and the
-- lifepoints label, which says N/A for one that has none.
function adapter.targetReads(effects, bare)
  -- The var cannot be read before login.
  local target = varValue("VarPlayer", "NPCTARGET") or -1
  if target == -1 then
    return { target = -1 }
  end
  if bare then
    return { target = target, lifepointsLabel = label(TARGET_PANEL, interfaces.TARGET_LIFEPOINTS) }
  end
  local debuffs = effects.sprites
  if not effects.complete then
    debuffs = { table.unpack(effects.sprites) }
    for staticID = interfaces.DEBUFF_FIRST, interfaces.DEBUFF_LAST, interfaces.DEBUFF_STEP do
      local c = component(TARGET_PANEL, staticID)
      local sprite = c and adapter.iconOf(c)
      if sprite ~= nil and sprite ~= -1 and not effects.known[sprite] and read(c, "visibleGlobal") ~= false then
        debuffs[#debuffs + 1] = sprite
      end
    end
  end
  local name = label(TARGET_PANEL, interfaces.TARGET_NAME)
  return {
    target = target,
    name = name,
    lifepointsLabel = label(TARGET_PANEL, interfaces.TARGET_LIFEPOINTS),
    healthPercent = adapter.targetPercent(),
    bossMax = name ~= nil and name == adapter.bossName() and adapter.playerVar(BOSS_MAX) or nil,
    debuffs = debuffs,
  }
end

-- Group -----------------------------------------------------------------------------------------------------

local GROUP_CLOSED = { open = false }

-- The sprite a sprite component shows, or nil when it is missing or shows none, which reads -1.
local function spriteOf(c)
  local sprite = c and read(c, "spriteID")
  if sprite ~= nil and sprite >= 0 then
    return sprite
  end
end

-- The game's group window as src/track/party reads it: { open, title, rows }, with rows a list of
-- { name, rank, lifepoints, status, first, last } in the window's order, up to MAX_GROUP_ROWS: rank is the row's rank
-- sprite, lifepoints its "current/max" text, or status what it says in place of that of a member who is away, and
-- first and last the list's children that its own follow and end with. While the window is closed or unloaded its rows
-- hold stale values, so this returns { open = false } and reads none of them.
function adapter.groupReads()
  local list = component(GROUP_WINDOW, GROUP_LIST)
  if list == nil or read(list, "visibleGlobal") ~= true then
    return GROUP_CLOSED
  end
  local rows, first = {}, 0
  for i = 1, MAX_GROUP_ROWS do
    local name = label(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_NAME)
    if name == nil then
      break
    end
    local status = label(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_STATUS)
    local last = first + (status and interfaces.GROUP_ROW_STATUS or interfaces.GROUP_ROW_LIFEPOINTS)
    rows[i] = {
      name = name,
      rank = spriteOf(component(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_RANK)),
      lifepoints = status == nil and label(GROUP_WINDOW, GROUP_LIST, 0, last) or nil,
      status = status,
      first = first,
      last = last,
    }
    first = last
  end
  return { open = true, title = label(GROUP_WINDOW, GROUP_LIST, 0, interfaces.GROUP_TITLE), rows = rows }
end

-- A component's screen box as x, y, w, h, or nil while it is not shown or has no size.
function adapter.box(c)
  if c == nil or read(c, "visibleGlobal") ~= true then
    return nil
  end
  local at = read(c, "xyGlobal")
  local x, y, w, h = at and read(at, "x"), at and read(at, "y"), read(c, "width"), read(c, "height")
  if x ~= nil and y ~= nil and w ~= nil and h ~= nil and w > 0 and h > 0 then
    return x, y, w, h
  end
end

-- The interface and the static id of the component whose button opened the game's drop-down menu, or nil while no menu
-- is open.
function adapter.openMenu()
  if adapter.box(interfaces.DROPDOWN and interfaces.combined(interfaces.DROPDOWN)) == nil then
    return nil
  end
  -- A component or its combined id.
  local opener = varValue("VarPlayer", "DYNAMIC_DROPDOWN_SELECTED_LAYER")
  if type(opener) == "number" then
    return opener >> 16, opener & 0xFFFF
  end
  return read(opener, "interfaceID"), read(opener, "staticID")
end

-- Each member row's cell box on the screen, reused between calls, for groupRowBoxes.
local rowBoxes, rowBoxPool = {}, {}

-- The screen box, { x, y, w, h }, of a cell over each of rows, the group window's member rows as groupReads lists
-- them. It runs from the right of the row's portrait to the right of its click area, 2 px inside that area's height, so
-- the status icon and portrait stay in view. A row that does not read, or is not wholly in the list's visible area,
-- gets false. The list and its boxes are reused between calls.
function adapter.groupRowBoxes(rows)
  local count = #rows
  local _, top, _, height = adapter.box(component(GROUP_WINDOW, interfaces.GROUP_LIST_AREA))
  for row = count + 1, #rowBoxes do
    rowBoxes[row] = nil
  end
  for row = 1, count do
    rowBoxes[row] = false
  end
  if top == nil then
    return rowBoxes
  end
  for row = 1, count do
    local portrait = rows[row].first + interfaces.GROUP_ROW_PORTRAIT
    local px, _, pw = adapter.box(component(GROUP_WINDOW, GROUP_LIST, 0, portrait))
    local ax, ay, aw, ah = adapter.box(component(GROUP_WINDOW, interfaces.GROUP_CLICK_AREA, 0, row - 1))
    if px ~= nil and ax ~= nil and ay >= top and ay + ah <= top + height then
      local b = rowBoxPool[row] or {}
      rowBoxPool[row] = b
      b.x, b.y = px + pw + 2, ay + 2
      b.w, b.h = ax + aw - 2 - b.x, ah - 4
      rowBoxes[row] = b
    end
  end
  return rowBoxes
end

-- Where the group window sits: "alone" when its base's parents lead into its own window frame and no other
-- window is tabbed beside it, "shared" when other windows' tabs share that frame, and nil when it is docked
-- elsewhere or does not read.
function adapter.groupFrame()
  local c = component(GROUP_WINDOW, interfaces.GROUP_BASE)
  for _ = 1, 6 do
    c = c and read(c, "parentStatic")
    if c == nil then
      return nil
    end
    if read(c, "interfaceID") == interfaces.WINDOWS then
      if read(c, "staticID") ~= interfaces.GROUP_FRAME.content then
        return nil
      end
      local tabs = interfaces.tabCount(component(interfaces.WINDOWS, interfaces.GROUP_FRAME.tabs))
      if tabs == nil then
        return nil
      end
      return tabs <= 1 and "alone" or "shared"
    end
  end
  return nil
end

-- The buttons and the group size the group window shows, for src/elements/sidebar's column, in the game's order. A
-- button is { static, sprite, leave }: its static id, its icon, and leave true for Leave Group. The group size is {
-- text }. Two are left out: the tabs that swap the member list for the banned list, as the party grid shows members
-- only, and the wide Ready button, as set status, the thumb, does the same.
function adapter.groupButtons()
  local buttons = {}
  for _, button in ipairs(interfaces.GROUP_ICON_BUTTONS) do
    local staticID = button[1]
    if adapter.box(component(GROUP_WINDOW, staticID)) ~= nil then
      local leave = staticID == interfaces.GROUP_LEAVE or nil
      buttons[#buttons + 1] =
        { static = staticID, sprite = spriteOf(component(GROUP_WINDOW, button[2])), leave = leave }
    end
  end
  if adapter.box(component(GROUP_WINDOW, interfaces.GROUP_SIZE)) ~= nil then
    buttons[#buttons + 1] = { text = label(GROUP_WINDOW, interfaces.GROUP_SIZE) }
  end
  return buttons
end

-- The right click menu --------------------------------------------------------------------------------------

-- The member row whose Set team entry an Event.MiniMenuEntryAdded payload carries, or nil for any other entry.
function adapter.groupRowEntry(e)
  local data = read(read(e, "entry"), "componentData")
  if data == nil or read(data, "opIndex") ~= interfaces.GROUP_ROW_TEAM_OP then
    return nil
  end
  local c = read(data, "component")
  if read(c, "interfaceID") ~= GROUP_WINDOW or read(c, "staticID") ~= interfaces.GROUP_CLICK_AREA then
    return nil
  end
  local dynamic = read(c, "dynamicID")
  return dynamic and dynamic + 1
end

-- The combined id of the component an Event.MiniMenuEntryAdded payload's entry is for, or nil for anything else.
function adapter.componentEntry(e)
  local c = read(read(read(e, "entry"), "componentData"), "component")
  local interfaceID, staticID = read(c, "interfaceID"), read(c, "staticID")
  return interfaceID and staticID and interfaceID << 16 | staticID
end

-- What an Event.MiniMenuEntryAdded payload's entry is for: "npc" or "player" and the entity's uid, or nil for
-- anything else.
function adapter.entityEntry(e)
  local entry = read(e, "entry")
  local npc = read(entry, "npcData")
  if npc ~= nil then
    return "npc", read(read(npc, "entity"), "uid")
  end
  local player = read(entry, "playerData")
  if player ~= nil then
    return "player", read(read(player, "entity"), "uid")
  end
end

local function addEntry(menu, text, action, arg)
  menu:Add(text, action, arg)
end

-- Adds an entry reading text to the right click menu, under the entry an Event.MiniMenuEntryAdded payload
-- carries, or at the bottom for an Event.MiniMenuReady one. Picking it runs action(arg), which is RuneUI's own
-- code and sends the game nothing. The client builds the menu again each frame, so the entry goes with the menu
-- and nothing is restored.
function adapter.addMenuEntry(e, text, action, arg)
  local menu = read(e, "miniMenu")
  if menu ~= nil then
    pcall(addEntry, menu, text, action, arg)
  end
end

-- Players and NPCs in view ----------------------------------------------------------------------------------

local function allPlayers()
  return PlayerList.All()
end

-- { entity, name, uid } for a PlayerEntity. name or uid is nil when it does not read.
local function playerOf(entity)
  return { entity = entity, name = read(entity, "displayName"), uid = read(entity, "uid") }
end

-- Each entity all lists as describe gives it, but for those known(kind, uid) holds, which cost one read.
local function nearby(all, describe, kind, known)
  local out = {}
  local ok, entities = pcall(all)
  if ok and type(entities) == "table" then
    for _, entity in ipairs(entities) do
      if not known(kind, read(entity, "uid")) then
        out[#out + 1] = describe(entity)
      end
    end
  end
  return out
end

-- Every player in view as { entity, name, uid }, but for those known("player", uid) holds. Read at load, then every
-- few ticks for what Event.PlayerEntityAdded and PlayerEntityRemoved missed, as a teleport can.
function adapter.nearbyPlayers(known)
  return nearby(allPlayers, playerOf, "player", known)
end

-- The player in an Event.PlayerEntityAdded or PlayerEntityRemoved payload, as { entity, name, uid }.
function adapter.entityPlayer(e)
  return playerOf(e.playerEntity)
end

local function allNpcs()
  return NPCList.All()
end

-- Whether an NPC of npcType can be attacked: its type has an attack option, and is active. The game leaves an inactive
-- one off the minimap and out of the right click menu, so the player cannot know its name.
local function canAttack(npcType)
  local option = read(npcType, "attackOpIndex")
  return option ~= nil and option ~= -1 and read(npcType, "isActive") ~= false
end

-- { entity, name, uid, attackable, overlay } for an NPCEntity, overlay being its type's overlayHeight, the height over
-- its feet the game draws its health bar at, or -1 for the top of its model. name, uid or overlay is nil when it does
-- not read.
local function npcOf(entity)
  local npcType = read(entity, "config")
  return {
    entity = entity,
    name = read(entity, "displayName"),
    uid = read(entity, "uid"),
    attackable = npcType ~= nil and canAttack(npcType),
    overlay = npcType and read(npcType, "overlayHeight"),
  }
end

-- Every NPC in view as npcOf gives it, but for those known("npc", uid) holds, read as nearbyPlayers is.
function adapter.nearbyNpcs(known)
  return nearby(allNpcs, npcOf, "npc", known)
end

-- The NPC in an Event.NPCEntityAdded or NPCEntityRemoved payload, as npcOf gives it.
function adapter.entityNpc(e)
  return npcOf(e.npcEntity)
end

-- Nameplates, the target's panel and the rest of the screen -------------------------------------------------

-- The x and z of the tile a player or NPC entity stands on, or nil once it is gone. Runs for every tracked NPC each
-- server tick while NPC names are shown.
adapter.place = guarded(function(entity)
  local tile = entity.coordGrid
  return tile.x, tile.z
end)

-- adapter.place for the player, or nil before login.
adapter.selfPlace = guarded(function()
  return adapter.place(PlayerList.Self())
end)

-- The fine units a tile takes, which the client gives an entity's position and box in.
local TILE = 512
-- Tiles either side of the camera's focus that tileWidth measures across, so a whole screen unit of rounding is
-- a small part of a tile.
local ZOOM_TILES = 2

-- How many UI units wide a tile draws at the camera's focus, which grows as the player zooms in, or nil while the
-- camera does not read. Runs each server tick while plates are shown.
adapter.tileWidth = guarded(function()
  if not Camera.IsAvailable() then
    return nil
  end
  local camera, focus = Camera.GetPosition(), Camera.GetFocusPosition()
  -- Across the view, so the camera's pitch does not shorten it.
  local dx, dz = focus.x - camera.x, focus.z - camera.z
  local length = math.sqrt(dx * dx + dz * dz)
  if length == 0 then
    dx, dz, length = 0, 1, 1
  end
  local reach = ZOOM_TILES * TILE / length
  local x, z = dz * reach, -dx * reach
  local from = ScreenConvert.Vector3ToScreen(Vector3.new(focus.x - x, focus.y, focus.z - z))
  local to = ScreenConvert.Vector3ToScreen(Vector3.new(focus.x + x, focus.y, focus.z + z))
  return math.sqrt((to.x - from.x) ^ 2 + (to.y - from.y) ^ 2) / (2 * ZOOM_TILES)
end)

-- The name the boss bar shows, or nil while none shows.
function adapter.bossName()
  local name = varValue("VarClient", "ACTIVITY_PROGRESS_BAR_ACTIVE_NAME")
  if type(name) == "string" and name ~= "" then
    return name
  end
end

-- Whether the world map is open: the var holds a component id while it is, and -1 once it closed.
function adapter.mapOpen()
  local focus = varValue("VarClient", "WORLDMAP_FOCUS")
  return type(focus) == "number" and focus > 0
end

-- Whether the player can move the game's windows, by the game's own test: the interface is unlocked or in the game's
-- edit mode, and is not the Legacy one, whose windows stay put.
function adapter.windowsUnlocked()
  return varValue("VarPlayer", "TOPLEVEL_V2_LEGACY_INTERFACE") ~= 1
    and (
      varValue("VarPlayer", "TOPLEVEL_V2_CUSTOMIZATION_LOCK") == 0
      or varValue("VarClient", "TOPLEVEL_V2_EDIT_MODE") == true
    )
end

-- The Metrics statistic whose column holds the damage dealt.
local DAMAGE_STATISTIC = 15
-- Calls that read nothing after a walk of the combat row found no damage column, before it is walked again.
local FIND_WAIT = 8
-- The damage column of the Metrics combat row as { header, value, text }: the dynamic ids of its header and value
-- labels and the header's text. findWait counts FIND_WAIT down, and metricsOpen is whether the window last read open.
local damageColumn = nil
local findWait = 0
local metricsOpen = false

-- The names the game gives the damage statistic, short and long, in the client's language.
local function damageNames()
  local names = { Dmg = true, Damage = true }
  for _, enum in ipairs({ "TELEMETRY_ALL_STATISTICS_SHORT", "TELEMETRY_ALL_STATISTICS" }) do
    local ok, name = pcall(enumValue, enum, DAMAGE_STATISTIC)
    if ok and type(name) == "string" then
      names[name] = true
    end
  end
  return names
end

local function byId(a, b)
  return a.id < b.id
end

-- Walks the combat row's labels, which hold each column's header and then each column's value, for the column
-- headed by the damage statistic's name.
local function findDamageColumn()
  local layer = component(METRICS, METRICS_COMBAT)
  if layer == nil then
    return nil
  end
  local labels = {}
  layer:IterateDynamicComponents(function(child)
    local text = read(child, "content")
    if type(text) == "string" and text ~= "" and read(child, "categoryID") == 0 then
      labels[#labels + 1] = { id = read(child, "dynamicID"), text = text }
    end
    return false
  end)
  table.sort(labels, byId)
  local names = damageNames()
  local columns = #labels // 2
  for i = 1, columns do
    if names[labels[i].text] then
      return { header = labels[i].id, value = labels[i + columns].id, text = labels[i].text }
    end
  end
end

local function readDamage()
  if damageColumn == nil or label(METRICS, METRICS_COMBAT, 0, damageColumn.header) ~= damageColumn.text then
    damageColumn = nil
    if findWait > 0 then
      findWait = findWait - 1
      return nil, false
    end
    damageColumn = findDamageColumn()
    if damageColumn == nil then
      findWait = FIND_WAIT
      return nil, false
    end
  end
  local c = component(METRICS, METRICS_COMBAT, 0, damageColumn.value)
  if c == nil then
    return nil, false
  end
  return read(c, "content"), read(c, "visibleGlobal") == true
end

-- The damage total of the game's Metrics window as its label reads, such as "401K" or "101,813", nil with none,
-- whether the label shows, as the game leaves a hidden one stale, and whether the window is open. The column is found
-- by its header, and again when that header moves or the window opens.
function adapter.metricsDamage()
  local content = component(METRICS, interfaces.METRICS_CONTENT)
  local open = content ~= nil and read(content, "visibleGlobal") == true
  if open and not metricsOpen then
    findWait = 0
  end
  metricsOpen = open
  local ok, text, shown = pcall(readDamage)
  if ok then
    return text, shown, open
  end
  return nil, false, open
end

-- Whether the Metrics window shows precise values, so its totals read whole numbers and not "401K".
function adapter.preciseValues()
  return varValue("VarPlayer", "TELEMETRY_SHOW_PRECISE_VALUES") == 1
end

-- Where the game's minimap sits on the screen as x, y, width and height, or nil while it does not show.
function adapter.minimapBox()
  return adapter.box(component(interfaces.MINIMAP, interfaces.MINIMAP_ROOT))
end

-- The image resources/<name>.png, loaded, as a ui.Sprite takes it, or nil when the plugin holds none or it does
-- not load.
adapter.image = guarded(function(name)
  local image = Plugin.resources[name]
  if image ~= nil and not image.loaded then
    image:Load()
  end
  return image ~= nil and image.loaded and image or nil
end)

-- The time on the game's clock, such as "22:43", or nil while its label holds none.
function adapter.clockText()
  local text = label(interfaces.MINIMAP, interfaces.CLOCK_TEXT)
  if text ~= nil and text:match("^%d%d?:%d%d$") then
    return text
  end
end

-- The most fine units up an enemy that its name goes. The top of a large boss can be off the screen while the player
-- fights it: the game has Telos's health bar nearly 7 tiles over its feet, and the Arch-Glacor's bounding box starts 7
-- tiles over its feet and ends 17 over them.
local TALLEST = 5 * TILE

-- Where on screen a player or NPC entity's name goes: over its position, whatever its model reaches past its tile,
-- overlay fine units over its feet, where the game has its health bar. One with no overlay takes the top of its
-- bounding box. Neither goes more than TALLEST over the feet or the bottom of the box. nil once the entity is gone or
-- the point cannot be placed. Runs for every plate in view on every rendered frame while plates are shown, and for the
-- target's.
adapter.headPosition = guarded(function(entity, overlay)
  local feet = entity.position
  local bottom, height = feet.y, overlay
  if overlay == nil or overlay < 0 then
    local body = entity.aabb
    bottom, height = body.minY, body.maxY - body.minY
  end
  local y = bottom + math.min(height, TALLEST)
  local at = ScreenConvert.Vector3ToScreen(Vector3.new(feet.x, y, feet.z))
  return at.x, at.y
end)

-- Whether the player has the game's target panel docked to the target, or nil before login. A plugin can read the
-- setting and not change it, and the client sends no event as it changes.
function adapter.targetDocked()
  local undocked = varValue("VarPlayer", "TOPLEVEL_V2_UNDOCK_TARGET_INFO")
  if undocked ~= nil then
    return undocked == 0
  end
end

-- The left, top, width and height of the game's target panel on screen, and whether the client keeps it over the target
-- and not in a window of its own, or nil while it does not show. Runs on every rendered frame while there is a target
-- and its nameplate or enemies' names are on.
function adapter.targetPlace()
  local panel = component(TARGET_PANEL, interfaces.TARGET_WHOLE)
  local x, y, w, h = adapter.box(panel)
  if x ~= nil then
    local parent = read(panel, "parent")
    return x, y, w, h, parent ~= nil and read(parent, "interfaceID") == interfaces.TARGETING
  end
end

-- Whether a player or NPC entity is still in the world.
function adapter.entityValid(entity)
  return read(entity, "isValid") == true
end

-- The setting that holds each chat's colour as a place in that chat's list of colours, and the game's list.
local CHAT_COLOURS = {
  friend = { "OPTION_PM", "PM_COLOURS" },
  clan = { "OPTION_CLANCHATCOLOUR", "CLAN_COLOURS" },
  friendsChat = { "OPTION_FRIENDCHATCOLOUR", "FRIEND_COLOURS" },
  guest = { "OPTION_GUESTCHATCOLOUR", "GUEST_COLOURS" },
}

-- The colour the player gave private chat, their clan chat, friends chat and guest clan chat in the game's
-- settings, as { friend, clan, friendsChat, guest }, each an rgb number or nil when it does not read.
function adapter.chatColours()
  local out = {}
  for kind, setting in pairs(CHAT_COLOURS) do
    local ok, rgb = pcall(enumValue, setting[2], adapter.playerVar(setting[1]))
    if ok and math.type(rgb) == "integer" and rgb >= 0 and rgb <= 0xffffff then
      out[kind] = rgb
    end
  end
  return out
end

-- Adds the text of each of c's dynamic children to names, without its colour and icon tags.
local function addNames(c, names)
  c:IterateDynamicComponents(function(child)
    local text = read(child, "content")
    if type(text) == "string" then
      text = util.plain(text)
      if text ~= "" then
        names[#names + 1] = text
      end
    end
    return false
  end)
end

-- Whether the list of each relation showed with names on it when adapter.relationNames last looked.
local listOpen = {}

-- The names on each of the game's lists that has opened since the last call, with again on every open one, or with all
-- on every one, as { friend, friendsChat, clan, guest }, each a list of names. The client fills a list only while its
-- window shows, so one that is empty in a closed window is left out.
function adapter.relationNames(again, all)
  local out = {}
  for _, list in ipairs(interfaces.RELATION_LISTS) do
    local kind = list.kind
    local c = component(list.id, list.static)
    local shows = c ~= nil and read(c, "visibleGlobal") == true and interfaces.isOpen(c)
    if c ~= nil and (all or shows and (again or not listOpen[kind])) then
      local names = {}
      pcall(addNames, c, names)
      out[kind] = (shows or #names > 0) and names or nil
      listOpen[kind] = shows and #names > 0
    else
      listOpen[kind] = listOpen[kind] and shows
    end
  end
  return out
end

-- The names on the game's ignore list, or nil while its window is not loaded or its rows hold fewer names than it
-- counts, as those of a closed window can. A name taken off the list stays in its row, so only as many as it counts are
-- kept, or all of them when the count does not read.
function adapter.ignoredNames()
  local list = interfaces.IGNORE_LIST
  local rows = component(list.id, list.rows)
  if rows == nil then
    return nil
  end
  local names = {}
  pcall(addNames, rows, names)
  for _, static in ipairs(list.counters) do
    local counter = component(list.id, static)
    local text = counter and read(counter, "content")
    local count = type(text) == "string" and tonumber(text:match("(%d+)%s*/%s*%d+"))
    if count then
      return count <= #names and table.move(names, 1, count, 1, {}) or nil
    end
  end
  return #names > 0 and names or nil
end

-- Whether struct has param, a config.Param entry or nil where the client lacks it, and it is on.
local function isOn(struct, param)
  return param ~= nil and struct:HasParam(param) and struct:GetParamValue(param) == true
end

-- Buff bars -------------------------------------------------------------------------------------------------

-- { sprite, label, slot } for each shown icon on bar, a BUFF_BARS entry, each sprite as adapter.iconOf gives it, since
-- a slot such as an overload's shows an item, and slot the static it is in. Reads every slot, since the game can leave
-- any number of empty ones between two buffs. Sets the bar's watchLast.
function adapter.barReads(bar)
  local list = {}
  local filled = bar.first - 1
  for staticID = bar.first, bar.last do
    local icon = component(bar.id, staticID, 0, 0)
    local sprite = icon and adapter.iconOf(icon)
    if sprite ~= nil and sprite ~= -1 then
      filled = staticID
      local slotLabel = component(bar.id, staticID, 0, 1)
      if read(slotLabel, "visibleGlobal") ~= false then
        local text = read(slotLabel, "content")
        list[#list + 1] = { sprite = sprite, label = text ~= "" and text or nil, slot = staticID }
      end
    end
  end
  bar.watchLast = math.min(bar.last, filled + FILL_AHEAD)
  return list
end

-- The game's buff and debuff bars as src/track/bufftimes reads them: { buffs, debuffs }, each an adapter.barReads list.
function adapter.buffReads()
  return { buffs = adapter.barReads(BUFF_BARS.buffs), debuffs = adapter.barReads(BUFF_BARS.debuffs) }
end

-- The config name of the struct for the effect that slot of bar, "buffs" or "debuffs", shows, or nil, and whether its
-- label holds a count and no time. The client keeps the struct's id in a param of the slot's component.
adapter.slotEffect = guarded(function(bar, slot)
  local structID = component(BUFF_BARS[bar].id, slot).paramsConfig:Get(config.Param.COMBATV2_BUFF_STRUCT.id)
  local struct = type(structID) == "number" and config.Struct.FromID(structID)
  if not struct then
    return nil
  end
  local params = config.Param
  local timed = isOn(struct, params.COMBATV2_BUFF_USES_ABILITY_END)
  return struct.configName, not timed and isOn(struct, params.COMBATV2_BUFF_USES_STACKS)
end)

-- Action bars -----------------------------------------------------------------------------------------------

-- Each bar's slots as last read, { [bar id] = { [slot] = { sprite, icon, keybind, item, shown } } }, icon being sprite
-- or minus the id of the item a slot holds, item what slotItem gives of that and shown what barSlots gives for the
-- slot, refilled on each read, and ticks since every keybind label was read.
local slotCache = {}
local keybindTicks = KEYBIND_TICKS

-- The icon of a slot whose icon component c shows sprite: minus the item id for a slot holding an item.
local function slotIcon(c, sprite)
  local objID = sprite == interfaces.SLOT_ITEM and read(c, "associatedObjectID")
  return objID and objID >= 0 and -objID or sprite
end

-- What slotItem gave for each item id, false for one with no name.
local slotItems = {}

-- The item a slot with icon holds as { key, name }, its cooldown tile's key and its name, both without the doses or
-- charges left, so that a potion stays the same item as it is drunk. nil for a slot with none.
local function slotItem(icon)
  if icon >= 0 then
    return nil
  end
  if slotItems[icon] == nil then
    local name = adapter.itemName(-icon)
    name = name and name:gsub(" ?%(%d+%)$", "")
    slotItems[icon] = name and { key = ids.named(ids.ITEM_KEY, name), name = name } or false
  end
  return slotItems[icon] or nil
end

-- { [icon] = { keybind, usable, main } } for every filled action bar slot, by its icon's sprite id, or minus the item
-- id for a slot holding an item. keybind is nil on a slot with none, usable is false while the client dims the slot's
-- icon, and main is the first slot of the main bar with that icon, counted from 1, or nil. An ability on several bars
-- reads from the first bar, main bar first, whose slot has a keybind. An item has an entry more, its icon by its
-- cooldown tile's key. Reads each slot's icon every tick, and its keybind label and item only when the icon changed or
-- every KEYBIND_TICKS ticks.
function adapter.barSlots()
  keybindTicks = keybindTicks + 1
  local rereadKeybinds = keybindTicks >= KEYBIND_TICKS
  if rereadKeybinds then
    keybindTicks = 0
  end
  local slots = {}
  for _, bar in ipairs(ACTION_BARS) do
    local cache = slotCache[bar.id]
    if cache == nil then
      cache = {}
      slotCache[bar.id] = cache
    end
    for slot = 0, interfaces.SLOTS_PER_BAR - 1 do
      local base = bar.first + slot * interfaces.SLOT_STRIDE
      local icon = component(bar.id, base + interfaces.SLOT_ICON)
      local sprite = icon and read(icon, "spriteID")
      if sprite == nil or sprite == -1 then
        cache[slot] = nil
      else
        local entry = cache[slot]
        if entry == nil or entry.sprite ~= sprite or rereadKeybinds then
          entry = {
            sprite = sprite,
            icon = slotIcon(icon, sprite),
            keybind = label(bar.id, base + interfaces.SLOT_KEYBIND),
            shown = {},
          }
          entry.item = slotItem(entry.icon)
          cache[slot] = entry
        end
        local key = entry.item and entry.item.key
        if key ~= nil and (slots[key] == nil or slots[slots[key]].keybind == nil) then
          slots[key] = entry.icon
        end
        local first = slots[entry.icon]
        if first == nil or first.keybind == nil then
          local shown = entry.shown
          shown.keybind, shown.usable = entry.keybind, read(icon, "rgb") ~= interfaces.SLOT_DIM
          shown.main = first and first.main or bar.id == MAIN_BAR and slot + 1 or nil
          slots[entry.icon] = shown
        end
      end
    end
  end
  return slots
end

-- What each action bar holds now, the main bar first, as a list of its filled slots in order, each { icon, keybind,
-- item } as barSlots keeps it. A bar that is not on the screen reads as empty. Reads every slot of each.
function adapter.actionBars()
  keybindTicks = KEYBIND_TICKS
  adapter.barSlots()
  local bars = {}
  for i, bar in ipairs(ACTION_BARS) do
    bars[i] = {}
    for slot = 0, interfaces.SLOTS_PER_BAR - 1 do
      local entry = slotCache[bar.id][slot]
      if entry ~= nil and entry.icon ~= interfaces.SLOT_ITEM then
        table.insert(bars[i], entry)
      end
    end
  end
  return bars
end

-- The icon of the action bar slot that COMBATV2_QUEUED_BAR and _SLOT name, bar and slot, as barSlots last read
-- it, or nil when nothing is queued or the slot is unknown or empty. Makes no client reads.
function adapter.slotSprite(bar, slot)
  local cache = slotCache[interfaces.QUEUED_BARS[bar]]
  local entry = cache and slot and cache[slot + interfaces.QUEUED_SLOT_OFFSET]
  return entry and entry.icon
end

-- Structs ---------------------------------------------------------------------------------------------------

-- struct's name, without markup, and icon, each nil when it has none. Reads only these two params: reading some other
-- params logs a conversion error to the console.
local function nameAndIcon(struct)
  local nameParam, iconParam = config.Param.COMBATV2_ABILITY_NAME, config.Param.COMBATV2_ABILITY_ICON
  local name = nil
  local icon = nil
  if struct:HasParam(nameParam) then
    name = util.plain(struct:GetParamValue(nameParam))
  end
  if struct:HasParam(iconParam) then
    icon = struct:GetParamValue(iconParam)
  end
  return name, icon
end

-- The ability in COMBATV2_JUST_USED_ABILITY as { key, name, icon }, or nil when it has neither a name nor an
-- icon. key is the struct name without COMBATV2_ABILITY_, matching the cooldown keys in src/track/cooldowns.
adapter.justUsed = guarded(function()
  local struct = varValue("VarClient", "COMBATV2_JUST_USED_ABILITY")
  if struct == nil then
    return nil
  end
  local name, icon = nameAndIcon(struct)
  if name == nil and icon == nil then
    return nil
  end
  return { key = (tostring(read(struct, "configName")):gsub("^COMBATV2_ABILITY_", "")), name = name, icon = icon }
end)

-- The combat or spell struct at structID, named COMBATV2_ or MAGIC_ such as MAGIC_VULNERABILITY, as
-- { configName, icon, name, isCast }, or nil when it is another kind of struct or lacks either param. Names the
-- channelled ability for src/track/channel and the just-used ability for src/track/targeteffects.
adapter.iconStruct = guarded(function(structID)
  local struct = config.Struct.FromID(structID)
  if struct == nil then
    return nil
  end
  local configName = struct.configName
  if type(configName) ~= "string" or not (configName:sub(1, 9) == "COMBATV2_" or configName:sub(1, 6) == "MAGIC_") then
    return nil
  end
  local name, icon = nameAndIcon(struct)
  if name == nil or icon == nil then
    return nil
  end
  return {
    configName = configName,
    icon = icon,
    name = name,
    isCast = isOn(struct, config.Param.COMBATV2_ABILITY_CHANNEL_IS_CAST),
  }
end)

-- The value of struct's whole number param called name, or nil.
local function wholeParam(struct, name)
  local param = config.Param[name]
  local value = param ~= nil and struct:HasParam(param) and struct:GetParamValue(param) or nil
  return type(value) == "number" and math.tointeger(value) or nil
end

local function readEntry(struct)
  local name, icon = nameAndIcon(struct)
  local configName = struct.configName
  if type(name) ~= "string" or name == "" or type(icon) ~= "number" or type(configName) ~= "string" then
    return nil
  end
  local level = wholeParam(struct, "COMBATV2_ABILITY_LEVEL_REQ")
  return { struct = configName, name = name, icon = math.tointeger(icon), level = level and level > 1 and level or nil }
end

-- The abilities of one of the game's ability books, an enum of structs, as { struct, name, icon, level }, struct
-- being the config name and level the one its COMBATV2_ABILITY_LEVEL_REQ param asks, or nil when it does not read.
-- Reads the client once for each entry, so src/track/abilitybook asks for one book a tick and keeps what it gets.
adapter.abilityBook = guarded(function(enum)
  local entries = {}
  for _, pair in ipairs(config.Enum[enum].values) do
    entries[#entries + 1] = readEntry(pair[2])
  end
  return entries
end)

-- What the params of a prayer with tiers call each tier's struct, the lowest first.
local TIERS = { "COMBATV2_TIER1_STRUCT", "COMBATV2_TIER2_STRUCT", "COMBATV2_TIER3_STRUCT" }

-- A prayer with tiers, such as Thick Skin, Rock Skin and Steel Skin, as an entry of its own, or nil. The game shows the
-- highest the player has in one place, so it goes by the top one's name and icon and the lowest one's level, with the
-- other names in tiers.
local function readTiers(struct)
  local configName = struct.configName
  if type(configName) ~= "string" then
    return nil
  end
  local entry, tiers, level = nil, {}, nil
  for i, name in ipairs(TIERS) do
    local param = config.Param[name]
    local tier = param ~= nil and struct:HasParam(param) and struct:GetParamValue(param) or nil
    tier = type(tier) == "number" and config.Struct.FromID(math.tointeger(tier)) or tier
    entry = tier and readEntry(tier)
    if entry == nil then
      return nil
    end
    tiers[i] = entry.name
    level = i == 1 and entry.level or level
  end
  table.remove(tiers)
  entry.struct, entry.level, entry.tiers = configName, level, table.concat(tiers, ", ")
  return entry
end

local function byLevel(a, b)
  local first, second = a.level or 1, b.level or 1
  if first ~= second then
    return first < second
  end
  return a.name < b.name
end

local readBook = guarded(function(enum)
  local entries = {}
  for _, pair in ipairs(config.Enum[enum].values) do
    local struct = pair[2]
    local entry = readEntry(struct) or readTiers(struct)
    if entry ~= nil then
      entry.id, entry.hash = math.tointeger(pair[1]), util.hash(entry.struct)
      entry.spellbook = wholeParam(struct, "COMBATV2_WHICH_SPELLBOOK")
      entry.kind = wholeParam(struct, "COMBATV2_TYPE_OF_SPELL")
      entry.classification = wholeParam(struct, "COMBATV2_SPELL_CLASSIFICATION")
      entries[#entries + 1] = entry
    end
  end
  table.sort(entries, byLevel)
  return entries
end)

-- Each list bookEntries has read, by enum.
local bookLists = {}

-- All that enum, a list of the game's named by src/data/abilitybooks, holds by level and then name, or nil when it
-- does not read. Each is an abilityBook entry, whose level is nil when it is 1, with id, its number there, hash,
-- what src/settings/savedbooks saves it as, tiers, the lower tiers' names for a prayer that has them, spellbook, the
-- number of the one a spell is in, and kind and classification, the numbers the game sorts magic and necromancy by.
-- Read from the client once. Read only.
function adapter.bookEntries(enum)
  local entries = bookLists[enum] or readBook(enum)
  if entries ~= nil and #entries > 0 then
    bookLists[enum] = entries
  end
  return bookLists[enum]
end

-- The ability struct with config name name as { struct, name, icon, level }, or nil.
adapter.abilityStruct = guarded(function(name)
  return readEntry(config.Struct[name])
end)

-- The larger picture of the icon of the ability struct with config name name, which the game's mobile client shows, or
-- nil when it has none.
adapter.largeIcon = guarded(function(name)
  local struct, param = config.Struct[name], config.Param.COMBATV2_ABILITY_ICON_MOBILE
  local icon = struct:HasParam(param) and struct:GetParamValue(param)
  return type(icon) == "number" and icon > 0 and math.tointeger(icon) or nil
end)

-- The player's level in skill, a SkillType name such as MAGIC, from their experience and not boosted or drained, or
-- nil when it does not read.
adapter.skillLevel = guarded(function(skill)
  return Player.GetLevelCapped(SkillType[skill])
end)

-- Whether the client has a cooldown var for a src/track/cooldowns key.
function adapter.hasCooldown(key)
  return read(var.VarPlayer, "COMBATV2_COOLDOWN_" .. key .. "_START") ~= nil
end

local function readCooldown(name)
  local struct, param = config.Struct[name], config.Param.COMBATV2_ABILITY_COOLDOWN
  return struct:HasParam(param) and struct:GetParamValue(param) or nil
end

-- The cooldown of the ability struct with config name name in seconds, or nil when it has none.
function adapter.abilityCooldown(name)
  local ok, ticks = pcall(readCooldown, name)
  return ok and type(ticks) == "number" and ticks > 0 and ticks * 6 / 10 or nil
end

-- A struct's COMBATV2_ABILITY_INFO text, or the text after " - " in its name when it has none, or nil.
local function describe(struct)
  if struct == nil then
    return nil
  end
  local info = config.Param.COMBATV2_ABILITY_INFO
  if struct:HasParam(info) then
    return struct:GetParamValue(info)
  end
  local name = config.Param.COMBATV2_ABILITY_NAME
  if name ~= nil and struct:HasParam(name) then
    return select(2, icons.split(tostring(struct:GetParamValue(name))))
  end
end

-- fn(arg) when it returns a string, or nil, also when it raises.
local function text(fn, arg)
  local ok, value = pcall(fn, arg)
  return ok and type(value) == "string" and value or nil
end

local function readStructInfo(name)
  return describe(config.Struct[name])
end

-- The description of the struct with config name name, for src/data/icons, or nil.
function adapter.structInfo(name)
  return text(readStructInfo, name)
end

local function readStructName(name)
  local struct, param = config.Struct[name], config.Param.COMBATV2_ABILITY_NAME
  return struct:HasParam(param) and struct:GetParamValue(param)
end

-- The COMBATV2_ABILITY_NAME text of the struct with config name name, for src/data/icons, or nil.
function adapter.structName(name)
  return text(readStructName, name)
end

local function readAbilityInfo(key)
  return describe(config.Struct["COMBATV2_ABILITY_" .. key])
end

-- Ability descriptions by key, read once; false when the struct is missing or has none.
local abilityInfo = {}

-- The description of the ability or spell with struct key, a src/track/cooldowns structOf such as
-- MAGIC_FINGER_OF_DEATH, for cooldown tooltips, or nil. Each key reads the client once, on its first hover.
function adapter.abilityInfo(key)
  if abilityInfo[key] == nil then
    abilityInfo[key] = text(readAbilityInfo, key) or text(readStructInfo, key) or false
  end
  return abilityInfo[key] or nil
end

local function readAbilityKind(name)
  local struct, params = config.Struct[name], config.Param
  local kind, skipped = params.COMBATV2_ABILITY_ADRENALINE_TYPE, params.COMBATV2_SHOULD_REVOLUTION_IGNORE
  -- A struct without its kind would read as the param's default.
  if not struct:HasParam(kind) or skipped == nil or isOn(struct, skipped) then
    return nil
  end
  return struct:GetParamValue(kind)
end

-- What readStruct gives for the struct of the ability with struct key, as abilityInfo takes it, or false for nothing.
local function ofAbility(readStruct, key)
  local ok, value = pcall(readStruct, "COMBATV2_ABILITY_" .. key)
  if not ok then
    ok, value = pcall(readStruct, key)
  end
  return ok and value or false
end

-- What abilityKind gave for each struct key, false for nil, and what offGlobal did.
local abilityKinds, offGlobals = {}, {}

-- The COMBATV2_ABILITY_ADRENALINE_TYPE of the ability with struct key, as abilityInfo takes it, for
-- src/track/combatmode, or nil for one the game has revolution skip and for a spell or an item. Each key reads the
-- client once.
function adapter.abilityKind(key)
  if abilityKinds[key] == nil then
    abilityKinds[key] = ofAbility(readAbilityKind, key)
  end
  return abilityKinds[key] or nil
end

local function readOffGlobal(name)
  local struct, params = config.Struct[name], config.Param
  return isOn(struct, params.COMBATV2_IGNORE_GCD_NO_ADRENALINE) or isOn(struct, params.COMBATV2_ABILITY_COOLDOWN_ZERO)
end

-- Whether the ability or spell with struct key, as abilityInfo takes it, neither starts the global cooldown nor waits
-- for it, by the two params the game's action bars go by. Each key reads the client once.
function adapter.offGlobal(key)
  if offGlobals[key] == nil then
    offGlobals[key] = ofAbility(readOffGlobal, key)
  end
  return offGlobals[key]
end

-- The name of obj, an item's config, or nil for an item with none, which the game can call "null".
local function nameOf(obj)
  local name = obj.name
  return name ~= "" and name ~= "null" and name or nil
end

local function readItemName(objID)
  return nameOf(config.Obj.FromID(objID))
end

-- An item's options that mean it can be worn or wielded.
local WEAR_OPS = { Wear = true, Wield = true }

-- An item id's name and whether it can be worn or wielded, for src/options/itemindex, or nil for no item and for one
-- that is neither worn nor sold on the Grand Exchange, which leaves out items the game holds and players cannot get.
adapter.readItem = guarded(function(objID)
  local obj = config.Obj.FromID(objID)
  local name = nameOf(obj)
  if name == nil then
    return nil
  end
  for _, op in pairs(obj.interfaceOpNames) do
    if WEAR_OPS[op] then
      return name, true
    end
  end
  if obj.isStockmarket then
    return name, false
  end
end)

-- The name of an item id, for src/data/icons, or nil.
function adapter.itemName(objID)
  return text(readItemName, objID)
end

-- A weapon special's struct with config name name, such as COMBATV2_ABILITY_WEAPON_INSTABILITY_COOLDOWN, as
-- { struct, name, icon, weapon }: the special's name, its weapon's item as a negative icon and that item's name, or
-- nil.
adapter.weaponSpecial = guarded(function(name)
  local struct = config.Struct[name]
  local special = nameAndIcon(struct)
  local param = config.Param.COMBATV2_ABILITY_OBJECT
  local obj = struct:HasParam(param) and struct:GetParamValue(param) or nil
  local objID = type(obj) == "number" and obj or read(obj, "id")
  if type(special) ~= "string" or type(objID) ~= "number" or objID < 0 then
    return nil
  end
  return { struct = name, name = special, icon = -objID, weapon = readItemName(objID) }
end)

-- The config name of a sprite id, for src/data/icons, or nil.
function adapter.spriteName(sprite)
  return text(sprites.FromID, sprite)
end

-- Saved data ------------------------------------------------------------------------------------------------

-- PersistentDB keeps a number in 32 bits, so a whole one past EXACT loses its last digits, which turns a see-through
-- white black. Such a number is saved as text instead, MARK and its digits. No name a player types holds MARK, since
-- util.title takes it out.
local EXACT, MARK = 2 ^ 24, "<"

local function toSave(value)
  local whole = type(value) == "number" and math.tointeger(value)
  return whole and math.abs(whole) > EXACT and MARK .. whole or value
end

local function fromSave(value)
  local digits = type(value) == "string" and value:match("^" .. MARK .. "(%-?%d+)$")
  return digits and math.tointeger(tonumber(digits)) or value
end

-- A copy of value, saved or about to be, with all it holds that is not a table passed through convert.
local function converted(value, convert)
  if type(value) ~= "table" then
    return convert(value)
  end
  local out = {}
  for key, inner in pairs(value) do
    out[key] = converted(inner, convert)
  end
  return out
end

-- PersistentDB as the store src/settings/settings loads from, saves to and deletes from: one structured table per
-- key.
function adapter.store()
  return {
    get = function(key)
      return converted(PersistentDB:GetStructuredData(key), fromSave)
    end,
    set = function(key, value)
      if PersistentDB:SetStructuredData(key, converted(value, toSave)) == false then
        log("could not save", key)
      end
    end,
    delete = function(key)
      PersistentDB:Delete(key)
    end,
  }
end

return adapter
