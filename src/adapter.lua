-- Reads the game client for the rest of RuneUI: vars, the labels and slots of the game's interfaces, ability
-- and effect structs, worn gear and PersistentDB. Every read goes through pcall and comes back as a plain
-- table or value that the pure modules take, and any read can be nil: interfaces unload, and vars are nil
-- before login. src/gameui restyles the game's interfaces; this module only reads them, and adds RuneUI's own
-- Set role entry to a group member's right click menu.
local icons = require("src/icons")
local interfaces = require("src/interfaces")

local adapter = {}

local read = interfaces.read
local component = interfaces.component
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
-- Empty slots in a row after which a buff bar holds no more icons. The game leaves gaps of up to four empty slots
-- between groups of buffs.
local EMPTY_RUN = 8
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

-- The text the player is typing in each chat window, and in a dialog such as an amount to withdraw.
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
  "MESLAYERINPUT",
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

local function readVarbit(name)
  local varbit = var.VarPlayer[name]
  return { base = varbit.baseVar.configName, mask = varbit.varBitMask }
end

-- The VarPlayer varbit name as { base, mask }: its base var's name and the bits it covers, or nil when the
-- client lacks it.
function adapter.varbit(name)
  local ok, found = pcall(readVarbit, name)
  return ok and found or nil
end

-- Name, old value and new value of an Event.VarTransmit payload.
function adapter.varChange(e)
  return read(e.var, "configName") or "", e.oldValue, e.newValue
end

-- Player ----------------------------------------------------------------------------------------------------

-- What src/frames builds the player frame from. The maximum lifepoints and prayer come from the main action
-- bar's stat labels, since no var holds them.
function adapter.playerReads()
  local available = Player.IsAvailable()
  local entity = available and Player.GetEntity() or nil
  return {
    available = available,
    name = entity and read(entity, "displayName"),
    lifepoints = varValue("VarPlayer", "LIFEPOINTS"),
    lifepointsLabel = label(MAIN_BAR, table.unpack(interfaces.LIFEPOINTS_LABEL)),
    prayerValue = varValue("VarPlayer", "PRAYER_POINTS_VAR"),
    prayerLabel = label(MAIN_BAR, table.unpack(interfaces.PRAYER_LABEL)),
  }
end

-- The player's own display name, or nil while no character is in the game.
function adapter.playerName()
  local entity = Player.IsAvailable() and Player.GetEntity() or nil
  return entity and read(entity, "displayName") or nil
end

local equipmentWarned = false

-- Whether a Soulbound lantern, augmented or not, is worn. The inventory proxy's valid reads nil, so a nil
-- result from Find is the only failure check.
local function lanternEquipped()
  local ok, result = pcall(function()
    local inv = Inventory.Find(interfaces.WORN_INV)
    if inv == nil then
      return false
    end
    for _, slot in ipairs(inv:GetSlots() or {}) do
      local name = read(slot.obj, "name")
      if type(name) == "string" and name:lower():find("soulbound lantern", 1, true) then
        return true
      end
    end
    return false
  end)
  if not ok and not equipmentWarned then
    equipmentWarned = true
    log("cannot read equipment:", result)
  end
  return ok and result
end

-- Cached lanternEquipped() result; nil until the next read rescans.
local lantern = nil
-- The worn weapons as { id, name }, main hand first, cached until the worn gear changes.
local weapons = nil
-- Whether the worn gear has been read for adapter.hands since it changed, and the hands it gave.
local handsRead = false
local hands = nil

-- The slot ids updates of the worn gear and the backpack named since adapter.amuletChange last ran, nil for one with no
-- update, and each one's { ids, marks } as it last read them, by GetSlot's index: see readItems.
local named = { worn = {}, pack = {} }
local held = { worn = { ids = {}, marks = {} }, pack = { ids = {}, marks = {} } }
-- What turns a slot id an update names into GetSlot's index, which counts from 1: 1 when the ids count from 0, else 0,
-- and whether an update has shown which.
local slotOffset = 1
local offsetKnown = false

-- Notes the slot ids payload e names for "worn" or "pack".
local function nameSlots(kind, e)
  local ids = named[kind] or {}
  named[kind] = ids
  pcall(function()
    for _, slot in pairs(e.slotsUpdated) do
      ids[slot] = true
    end
  end)
end

-- Takes InventoryAdded and InventoryUpdated payloads; a worn gear change makes the next read rescan. An
-- inventory without a readable id also rescans, so a misread never leaves the cache stale.
function adapter.inventoryChanged(e)
  local id = read(e.inv, "id")
  if id == nil or id == interfaces.WORN_INV then
    nameSlots("worn", e)
    adapter.gearChanged()
  elseif id == interfaces.BACKPACK_INV then
    nameSlots("pack", e)
  end
end

-- Makes the next read of the worn gear read the client again.
function adapter.gearChanged()
  lantern = nil
  handsRead = false
  weapons = nil
  adapter.ammoChanged()
end

-- The worn ammo slot by the client's 1-based index. It holds the quiver while one is worn.
local AMMO_SLOT = 14
-- The ammo and the spell in use as last read, false for none, or nil until read again.
local ammoRead = nil
local spellRead = nil

-- Makes the next read of the ammo or spell in use read the client again, as after QUIVER_ACTIVE_AMMO or
-- COMBATV2_LAST_MAGIC_SPELL changes.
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
  if type(name) ~= "string" or name == "" or name:lower():find("quiver", 1, true) then
    return false
  end
  return { item = item, name = name }
end

-- The ammo in use as src/ammo takes it, { item, name }, or nil with none: the quiver's active ammo, else what the ammo
-- slot holds unless that is an empty quiver. Read again only after a gear or ammo change.
function adapter.ammo()
  if ammoRead == nil then
    local ok, found = pcall(readAmmo)
    ammoRead = ok and found or false
  end
  return ammoRead or nil
end

local function readSpell()
  local struct = adapter.iconStruct(adapter.playerVar("COMBATV2_LAST_MAGIC_SPELL"))
  return struct and { icon = struct.icon, name = struct.name } or false
end

-- The magic spell last cast, as src/ammo takes it, { icon, name }, or nil when none reads. Read again only after it
-- changes or the gear does.
function adapter.spell()
  if spellRead == nil then
    local ok, found = pcall(readSpell)
    spellRead = ok and found or false
  end
  return spellRead or nil
end

-- The worn off-hand slot by the client's 1-based index, and COMBATV2_MAINHAND_STYLE with no main-hand weapon.
local OFFHAND_SLOT = 6
local BARE_HANDED = 7

local function offhandWorn()
  local slot = Inventory.Find(interfaces.WORN_INV):GetSlot(OFFHAND_SLOT)
  local obj = slot and slot.obj
  return obj ~= nil and obj.id ~= -1
end

-- The worn main-hand and neck slots by the client's 1-based index, and what every Essence of Finality's name holds, in
-- lower case. Each dye colour of the amulet is an item of its own, and two of one colour are the same item.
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
  local ids, marks = {}, {}
  for i, slot in ipairs(Inventory.Find(invID):GetSlots()) do
    local objID = read(slot.obj, "id") or -1
    if isEssence[objID] == nil then
      isEssence[objID] = (read(slot.obj, "name") or ""):lower():find(ESSENCE_NAME, 1, true) ~= nil
    end
    ids[i] = isEssence[objID] and objID
    marks[i] = objID * 0x100000000 + (read(slot, "count") or 0)
  end
  return { ids = ids, marks = marks }
end

-- Learns slotOffset from slots, the ids an update named, when only one of the two counts explains which slots changed
-- between was and now, lists of marks.
local function learnOffset(slots, was, now)
  if offsetKnown or #was ~= #now then
    return
  end
  local fromZero, fromOne = not slots[#now], not slots[0]
  for i, mark in ipairs(now) do
    if was[i] ~= mark then
      fromZero = fromZero and slots[i - 1] == true
      fromOne = fromOne and slots[i] == true
    end
  end
  if fromZero ~= fromOne then
    slotOffset, offsetKnown = fromZero and 1 or 0, true
  end
end

local function readAmulets()
  for kind, invID in pairs({ worn = interfaces.WORN_INV, pack = interfaces.BACKPACK_INV }) do
    if named[kind] ~= nil then
      local now = readItems(invID)
      learnOffset(named[kind], held[kind].marks, now.marks)
      held[kind] = now
    end
  end
  local worn = named.worn or {}
  local change = {
    worn = held.worn.ids[NECK_SLOT] or nil,
    neck = worn[NECK_SLOT - slotOffset] or not offsetKnown and worn[NECK_SLOT - 1 + slotOffset] or false,
    pack = held.pack.ids,
    named = {},
    maybe = {},
  }
  for slot in pairs(named.pack or {}) do
    change.named[slot + slotOffset] = true
    if not offsetKnown then
      change.maybe[slot + 1 - slotOffset] = true
    end
  end
  return change
end

-- Where each Essence of Finality is after the worn gear or the backpack changed, as src/amulets takes it: { worn, neck,
-- pack, named, maybe }, by GetSlot's index. maybe holds the slots the update names under the other count until it is
-- known which one the ids use. nil when nothing changed since the last call or the client does not read.
function adapter.amuletChange()
  if named.worn == nil and named.pack == nil then
    return nil
  end
  local ok, change = pcall(readAmulets)
  if not ok then
    return nil
  end
  named.worn, named.pack = nil, nil
  return change
end

-- The worn weapons as src/cooldowns wear takes them: a list of { id, name, lower }, main hand first, with lower the
-- name in lower case, or nil when the gear does not read. The same table comes back until the worn gear changes.
function adapter.weapons()
  if weapons == nil then
    local ok, found = pcall(readWeapons)
    weapons = ok and found or nil
  end
  return weapons
end

-- Whether a worn weapon's name holds name, in lower case, such as "bow of the last guardian" for any of its kinds.
function adapter.wears(name)
  for _, weapon in ipairs(adapter.weapons() or {}) do
    if weapon.lower:find(name, 1, true) then
      return true
    end
  end
  return false
end

-- The hands the worn weapons take, as src/showrules names them: "dual" with a weapon or defender in the off-hand,
-- "two" with a main-hand weapon and an empty off-hand, so a one-hander held alone too, "one" with a shield or no
-- weapon, or nil when the gear does not read. Reads the client once after each gear change.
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
      hands = (main ~= BARE_HANDED and not filled) and "two" or "one"
    end
  end
  return hands
end

-- What src/frames builds the resource bar from. spenders is frames.SPENDERS; each is read by its var name, and one
-- that needs a weapon only while it is worn, which wearing marks by the spender's key, with balance whether its
-- balanceVar reads on. familiar is the familiar's { life, lifeMax, points }, nil with no familiar out, which reads as
-- no lifepoints. berserk says whether Berserk is running.
function adapter.resourceReads(spenders)
  local counts = {}
  local wearing = {}
  local balance = false
  for _, spender in ipairs(spenders) do
    if spender.weapon == nil then
      counts[spender.var] = varValue("VarPlayer", spender.var)
    elseif adapter.wears(spender.weapon) then
      wearing[spender.key] = true
      counts[spender.var] = varValue("VarPlayer", spender.var)
      balance = balance or spender.balanceVar ~= nil and (varValue("VarPlayer", spender.balanceVar) or 0) > 0
    end
  end
  if lantern == nil then
    lantern = lanternEquipped()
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
    lantern = lantern,
    berserk = (varValue("VarPlayer", "COMBATV2_BUFF_MELEE_BERSERK_ACTIVE") or 0) > 0,
    familiar = familiar,
    wearing = wearing,
    balance = balance,
  }
end

-- Target ----------------------------------------------------------------------------------------------------

-- The NPCTARGET last named from its entity, and that name.
local namedTarget = nil
local targetName = nil

-- The display name of the NPC NPCList.ByUID finds for target, or nil. A found name is kept until the target
-- changes, and a failed lookup is tried again on the next read.
local function npcName(target)
  if namedTarget ~= target then
    local ok, found = pcall(NPCList.ByUID, target)
    local npc = ok and type(found) == "table" and found[1] or nil
    local name = npc and read(npc, "displayName")
    if type(name) ~= "string" or name == "" then
      return nil
    end
    namedTarget = target
    targetName = name
  end
  return targetName
end

-- What src/frames builds the target frame from. With no target, returns { target } alone and skips the panel's
-- components, and with bare true for whether there is one alone, { target, lifepointsLabel }, the label telling a
-- target that has none. effects is the src/targeteffects debuffs() result: while it is complete the debuffs come
-- from it, else from the panel's debuff slots.
function adapter.targetReads(effects, bare)
  local target = varValue("VarPlayer", "NPCTARGET")
  if target == nil or target == -1 then
    namedTarget = nil
    return { target = target }
  end
  if bare then
    return { target = target, lifepointsLabel = label(TARGET_PANEL, interfaces.TARGET_LIFEPOINTS) }
  end
  local debuffs = effects.sprites
  if not effects.complete then
    debuffs = {}
    for staticID = interfaces.DEBUFF_FIRST, interfaces.DEBUFF_LAST, interfaces.DEBUFF_STEP do
      local c = component(TARGET_PANEL, staticID)
      local sprite = c and read(c, "spriteID")
      if sprite ~= nil and sprite ~= -1 and read(c, "visibleGlobal") ~= false then
        debuffs[#debuffs + 1] = sprite
      end
    end
  end
  return {
    target = target,
    name = npcName(target) or label(TARGET_PANEL, interfaces.TARGET_NAME),
    lifepointsLabel = label(TARGET_PANEL, interfaces.TARGET_LIFEPOINTS),
    healthPercent = varValue("VarClient", "COMBATV2_TARGET_SIDE_PANEL_HEALTH"),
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

-- The game's group window as src/party reads it: { open, title, rows }, with rows a list of
-- { name, rank, lifepoints } in the window's order, up to MAX_GROUP_ROWS: rank is the row's rank sprite and
-- lifepoints its "current/max" text. While the window is closed or unloaded its rows hold stale values, so
-- this returns { open = false } and reads none of them.
function adapter.groupReads()
  local list = component(GROUP_WINDOW, GROUP_LIST)
  if list == nil or read(list, "visibleGlobal") ~= true then
    return GROUP_CLOSED
  end
  local rows = {}
  for i = 1, MAX_GROUP_ROWS do
    local first = (i - 1) * interfaces.GROUP_ROW_STRIDE
    local name = label(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_NAME)
    if name == nil then
      break
    end
    rows[i] = {
      name = name,
      rank = spriteOf(component(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_RANK)),
      lifepoints = label(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_LIFEPOINTS),
    }
  end
  return { open = true, title = label(GROUP_WINDOW, GROUP_LIST, 0, interfaces.GROUP_TITLE), rows = rows }
end

-- A component's screen box as x, y, w, h, or nil while it is not shown or has no size.
local function box(c)
  if c == nil or read(c, "visibleGlobal") ~= true then
    return nil
  end
  local at = read(c, "xyGlobal")
  local x, y, w, h = at and read(at, "x"), at and read(at, "y"), read(c, "width"), read(c, "height")
  if x ~= nil and y ~= nil and w ~= nil and h ~= nil and w > 0 and h > 0 then
    return x, y, w, h
  end
end

-- Each member row's cell box on the screen, reused between calls, for groupRowBoxes.
local rowBoxes, rowBoxPool = {}, {}

-- The screen box a cell covering each of the group window's first count member rows takes, as { x, y, w, h }:
-- from the row's portrait's right edge to its click area's, 2 px inside the click area's height, so the status
-- icon and portrait stay in view. A row that does not read, or does not sit wholly in the list's visible area,
-- gets false. The list and its boxes are reused between calls.
function adapter.groupRowBoxes(count)
  local _, top, _, height = box(component(GROUP_WINDOW, interfaces.GROUP_LIST_AREA))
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
    local first = (row - 1) * interfaces.GROUP_ROW_STRIDE
    local px, _, pw = box(component(GROUP_WINDOW, GROUP_LIST, 0, first + interfaces.GROUP_ROW_PORTRAIT))
    local ax, ay, aw, ah = box(component(GROUP_WINDOW, interfaces.GROUP_CLICK_AREA, 0, row - 1))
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

-- Counts a window tab among a frame's tab strip children, for groupFrame.
local tabCount = 0
local function countTab(child)
  local sprite = read(child, "spriteID")
  if sprite ~= nil and (sprite == interfaces.TAB_SELECTED or sprite == interfaces.TAB_UNSELECTED) then
    tabCount = tabCount + 1
  end
  return false
end

-- The number of windows tabbed into the group window's frame, or nil when its tab strip cannot be read.
local function groupTabs()
  local strip = component(interfaces.WINDOWS, interfaces.GROUP_FRAME.tabs)
  if strip == nil then
    return nil
  end
  local iterate = read(strip, "IterateDynamicComponents")
  if iterate == nil then
    return nil
  end
  tabCount = 0
  local ok = pcall(iterate, strip, countTab)
  return ok and tabCount or nil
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
      local tabs = groupTabs()
      if tabs == nil then
        return nil
      end
      return tabs <= 1 and "alone" or "shared"
    end
  end
  return nil
end

-- The strip that holds each group window button, by the button's static id, false for one in neither strip. A
-- button never changes strips, so each is found once.
local buttonStrips = {}

-- The click-stopping strip above the group window's static staticID, c, or nil for none.
local function stripOf(staticID, c)
  local strip = buttonStrips[staticID]
  if strip == nil then
    local parent = read(c, "parent")
    if parent == nil then
      return nil
    end
    strip = false
    for _ = 1, 3 do
      local above = parent and read(parent, "interfaceID") == GROUP_WINDOW and read(parent, "staticID")
      for _, candidate in ipairs(interfaces.GROUP_CLICK_STRIPS) do
        if above == candidate then
          strip = candidate
        end
      end
      parent = parent and read(parent, "parent")
    end
    buttonStrips[staticID] = strip
  end
  return strip or nil
end

-- Adds the group window's static staticID to buttons when the game shows it.
local function addButton(buttons, staticID, sprite, text)
  local c = component(GROUP_WINDOW, staticID)
  if box(c) ~= nil then
    local leave = staticID == interfaces.GROUP_LEAVE or nil
    buttons[#buttons + 1] =
      { static = staticID, sprite = sprite, text = text, strip = stripOf(staticID, c), leave = leave }
  end
end

-- The buttons and labels the group window shows, for src/sidebar's column, in the game's order. A button is
-- { static, sprite, text, strip, leave }: its static id, its icon or its text, the click-stopping strip that
-- holds it, nil for none, and leave true for Leave Group. The group size is { text, plain = true }, a label with
-- no button under it. The tabs that swap the member list for the banned list are left out, as the party grid
-- shows members only.
function adapter.groupButtons()
  local buttons = {}
  for _, button in ipairs(interfaces.GROUP_ICON_BUTTONS) do
    addButton(buttons, button[1], spriteOf(component(GROUP_WINDOW, button[2])))
  end
  if box(component(GROUP_WINDOW, interfaces.GROUP_SIZE)) ~= nil then
    buttons[#buttons + 1] = { text = label(GROUP_WINDOW, interfaces.GROUP_SIZE), plain = true }
  end
  local ready = interfaces.GROUP_READY
  addButton(buttons, ready.layer, nil, label(GROUP_WINDOW, ready.text))
  return buttons
end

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

local function allPlayers()
  return PlayerList.All()
end

-- { entity, name, uid } for a PlayerEntity. name or uid is nil when it does not read.
local function playerOf(entity)
  return { entity = entity, name = read(entity, "displayName"), uid = read(entity, "uid") }
end

-- Each entity all lists as describe gives it, but for those whose uid known(uid) holds, which cost one read.
local function nearby(all, describe, known)
  local out = {}
  local ok, entities = pcall(all)
  if ok and type(entities) == "table" then
    for _, entity in ipairs(entities) do
      if known == nil or not known(read(entity, "uid")) then
        out[#out + 1] = describe(entity)
      end
    end
  end
  return out
end

-- Every player in view as { entity, name, uid }, but for those known(uid) holds when given. Read at load, then
-- every few ticks for what Event.PlayerEntityAdded and PlayerEntityRemoved missed, as a teleport can.
function adapter.nearbyPlayers(known)
  return nearby(allPlayers, playerOf, known)
end

-- The player in an Event.PlayerEntityAdded or PlayerEntityRemoved payload, as { entity, name, uid }.
function adapter.entityPlayer(e)
  return playerOf(e.playerEntity)
end

local function allNpcs()
  return NPCList.All()
end

-- { entity, name, uid, attackable, overlay } for an NPCEntity, attackable when its NPCType has an attack option,
-- and overlay its type's overlayHeight, the height over its feet the game draws its health bar at, or -1 for the
-- top of its model. name, uid or overlay is nil when it does not read.
local function npcOf(entity)
  local npcType = read(entity, "config")
  local attackOp = npcType and read(npcType, "attackOpIndex")
  return {
    entity = entity,
    name = read(entity, "displayName"),
    uid = read(entity, "uid"),
    attackable = attackOp ~= nil and attackOp ~= -1,
    overlay = npcType and read(npcType, "overlayHeight"),
  }
end

-- Every NPC in view as npcOf gives it, but for those known(uid) holds when given, read as nearbyPlayers is.
function adapter.nearbyNpcs(known)
  return nearby(allNpcs, npcOf, known)
end

-- The NPC in an Event.NPCEntityAdded or NPCEntityRemoved payload, as { entity, name, uid, attackable }.
function adapter.entityNpc(e)
  return npcOf(e.npcEntity)
end

-- Nameplates ------------------------------------------------------------------------------------------------

local function placeOf(entity)
  local tile = entity.coordGrid
  local at = entity.position
  return tile.x, tile.z, at.x, at.z, entity.facing
end

-- Where a player or NPC entity stands: its tile's x and z, its world x and z in fine units and the degrees it
-- faces, or nil once it is gone. Runs for every tracked NPC each server tick while NPC names are shown.
function adapter.place(entity)
  local ok, tileX, tileZ, x, z, facing = pcall(placeOf, entity)
  if ok then
    return tileX, tileZ, x, z, facing
  end
end

local function selfEntity()
  return PlayerList.Self()
end

-- adapter.place for the player, or nil before login.
function adapter.selfPlace()
  local ok, entity = pcall(selfEntity)
  if ok and entity ~= nil then
    return adapter.place(entity)
  end
end

-- Tiles either side of the camera's focus that tileWidth measures across, so a whole screen unit of rounding is
-- a small part of a tile.
local ZOOM_TILES = 2

local function widthAtFocus()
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
  local reach = ZOOM_TILES * 512 / length
  local x, z = dz * reach, -dx * reach
  local from = ScreenConvert.Vector3ToScreen(Vector3.new(focus.x - x, focus.y, focus.z - z))
  local to = ScreenConvert.Vector3ToScreen(Vector3.new(focus.x + x, focus.y, focus.z + z))
  return math.sqrt((to.x - from.x) ^ 2 + (to.y - from.y) ^ 2) / (2 * ZOOM_TILES)
end

-- How many UI units wide a tile draws at the camera's focus, which grows as the player zooms in, or nil while the
-- camera does not read. Runs each server tick while plates are shown.
function adapter.tileWidth()
  local ok, width = pcall(widthAtFocus)
  if ok then
    return width
  end
end

-- The name the boss bar shows, or nil while none shows.
function adapter.bossName()
  local name = varValue("VarClient", "ACTIVITY_PROGRESS_BAR_ACTIVE_NAME")
  if type(name) == "string" and name ~= "" then
    return name
  end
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

local function enumValue(name, key)
  return config.Enum[name]:GetOutputValue(key)
end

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

-- The damage total of the game's Metrics window as its label reads, such as "401K" or "101,813", and whether the
-- label shows. The game refreshes the label only while the window is open, so a total that does not show is
-- stale. nil and false while the window is unloaded or its combat row has no damage column. The third result is
-- whether the window is open. The column is found by its header once, and again when that header moves, as it does
-- when the player changes the row's columns, or when the window opens.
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

-- Today's RuneDay, the game's count of days in UTC since 27 February 2002, or nil when it does not read. The
-- client has no clock of its own, and this var holds the day for one of the game's own features.
function adapter.runeday()
  local day = varValue("VarClient", "WOF_TRH_SERVER_RUNEDAY")
  if type(day) == "number" and day > 0 then
    return math.tointeger(day)
  end
end

local function boxOf(interfaceID, staticID)
  local c = ui.Interfaces:GetComponent(interfaceID, staticID)
  if c == nil or c.visibleGlobal ~= true then
    return nil
  end
  local at = c.xyGlobal
  return at.x, at.y, c.width, c.height
end

-- Where the game's minimap sits on the screen as x, y, width and height, or nil while it does not show.
function adapter.minimapBox()
  local ok, x, y, w, h = pcall(boxOf, interfaces.MINIMAP, interfaces.MINIMAP_ROOT)
  w, h = tonumber(w), tonumber(h)
  if ok and type(x) == "number" and type(y) == "number" and w ~= nil and h ~= nil and w > 0 and h > 0 then
    return x, y, w, h
  end
end

local function resource(name)
  local image = Plugin.resources[name]
  if image ~= nil and not image.loaded then
    image:Load()
  end
  return image ~= nil and image.loaded and image or nil
end

-- The image resources/<name>.png, loaded, as a ui.Sprite takes it, or nil when the plugin holds none or it does
-- not load.
function adapter.image(name)
  local ok, image = pcall(resource, name)
  return ok and image or nil
end

-- Whether the game's right click menu is open.
function adapter.menuOpen()
  local ok, open = pcall(MiniMenu.IsOpen)
  return ok and open == true
end

-- The time on the game's clock, such as "22:43", or nil while its label holds none.
function adapter.clockText()
  local ok, text = pcall(label, interfaces.MINIMAP, interfaces.CLOCK_TEXT)
  if ok and type(text) == "string" and text:match("^%d%d?:%d%d$") then
    return text
  end
end

local function headOnScreen(entity, overlay)
  local feet = entity.position
  local y = (overlay ~= nil and overlay >= 0) and feet.y + overlay or entity.aabb.maxY
  local at = ScreenConvert.Vector3ToScreen(Vector3.new(feet.x, y, feet.z))
  return at.x, at.y
end

-- Where the game anchors a player or NPC entity's health bar on screen: over its position, overlay fine units over
-- its feet, else at the top of its bounding box, whose centre a model reaching past its tile pulls off the
-- position. nil once the entity is gone or the point cannot be placed. Runs for every plate in view on every
-- rendered frame while plates are shown.
function adapter.headPosition(entity, overlay)
  local ok, x, y = pcall(headOnScreen, entity, overlay)
  if ok then
    return x, y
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
      text = text:gsub("<[^>]*>", "")
      if text ~= "" then
        names[#names + 1] = text
      end
    end
    return false
  end)
end

-- The names the game's own lists hold, as { friend, friendsChat, clan, guest }, each a list. A list the client
-- has not loaded reads empty.
function adapter.relationNames()
  local out = {}
  for _, list in ipairs(interfaces.RELATION_LISTS) do
    local names = {}
    local c = component(list.id, list.static)
    if c ~= nil then
      pcall(addNames, c, names)
    end
    out[list.kind] = names
  end
  return out
end

-- The names on the game's ignore list, or nil while its window is not loaded. A name taken off the list stays in
-- its row, so only as many rows as the list counts are kept, or all of them when the count does not read.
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
      return table.move(names, 1, math.min(count, #names), 1, {})
    end
  end
  return names
end

-- Buff bars -------------------------------------------------------------------------------------------------

-- { sprite, label } for each shown icon on bar, a BUFF_BARS entry, stopping after EMPTY_RUN empty slots. A slot
-- that shows an item, as an overload's does, reads as minus the item id. Sets the bar's watchLast.
local function barReads(bar)
  local list = {}
  local empty = 0
  local filled = bar.first - 1
  for staticID = bar.first, bar.last do
    local icon = component(bar.id, staticID, 0, 0)
    local sprite = icon and read(icon, "spriteID")
    if sprite == -1 then
      local objID = read(icon, "associatedObjectID")
      if objID ~= nil and objID >= 0 then
        sprite = -objID
      end
    end
    local slotLabel = component(bar.id, staticID, 0, 1)
    local text = slotLabel and read(slotLabel, "content")
    if type(text) ~= "string" or text == "" then
      text = nil
    end
    if (sprite == nil or sprite == -1) and text == nil then
      empty = empty + 1
      if empty >= EMPTY_RUN then
        break
      end
    else
      empty = 0
      filled = staticID
      if sprite ~= nil and sprite ~= -1 and read(slotLabel, "visibleGlobal") ~= false then
        list[#list + 1] = { sprite = sprite, label = text }
      end
    end
  end
  bar.watchLast = math.min(bar.last, filled + FILL_AHEAD)
  return list
end

-- The game's buff and debuff bars as src/auras reads them: { buffs, debuffs }, each a list of { sprite, label }.
function adapter.auraReads()
  return { buffs = barReads(BUFF_BARS.buffs), debuffs = barReads(BUFF_BARS.debuffs) }
end

-- Action bars -----------------------------------------------------------------------------------------------

-- Each bar's slots as last read, { [bar id] = { [slot] = { sprite, icon, keybind } } }, icon being sprite or minus the
-- id of the item a slot holds, and ticks since every keybind label was read.
local slotCache = {}
local keybindTicks = KEYBIND_TICKS

-- The icon of a slot whose icon component c shows sprite: minus the item id for a slot holding an item.
local function slotIcon(c, sprite)
  local objID = sprite == interfaces.SLOT_ITEM and read(c, "associatedObjectID")
  return objID and objID >= 0 and -objID or sprite
end

-- { [icon] = { keybind, usable } } for every filled action bar slot, by its icon's sprite id, or minus the item id
-- for a slot holding an item. keybind is nil on a slot with none, and usable is false while the client dims the slot's
-- icon. An ability on several bars reads from the first bar, main bar first, whose slot has a keybind. Reads each
-- slot's icon every tick, and its keybind label and item only when the icon changed or every KEYBIND_TICKS ticks.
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
          }
          cache[slot] = entry
        end
        if slots[entry.icon] == nil or slots[entry.icon].keybind == nil then
          slots[entry.icon] = {
            keybind = entry.keybind,
            usable = read(icon, "rgb") ~= interfaces.SLOT_DIM,
          }
        end
      end
    end
  end
  return slots
end

-- The icon of the action bar slot that COMBATV2_QUEUED_BAR and _SLOT name, bar and slot, as barSlots last read
-- it, or nil when nothing is queued or the slot is unknown or empty. Makes no client reads.
function adapter.slotSprite(bar, slot)
  local cache = slotCache[interfaces.QUEUED_BARS[bar]]
  local entry = cache and slot and cache[slot + interfaces.QUEUED_SLOT_OFFSET]
  return entry and entry.icon
end

-- Structs ---------------------------------------------------------------------------------------------------

-- struct's name and icon, each nil when it has none. Reads only these two params: reading some other params logs
-- a conversion error to the console.
local function nameAndIcon(struct)
  local nameParam, iconParam = config.Param.COMBATV2_ABILITY_NAME, config.Param.COMBATV2_ABILITY_ICON
  local name = nil
  local icon = nil
  if struct:HasParam(nameParam) then
    name = struct:GetParamValue(nameParam)
  end
  if struct:HasParam(iconParam) then
    icon = struct:GetParamValue(iconParam)
  end
  return name, icon
end

local function readJustUsed()
  local struct = varValue("VarClient", "COMBATV2_JUST_USED_ABILITY")
  if struct == nil then
    return nil
  end
  local name, icon = nameAndIcon(struct)
  if name == nil and icon == nil then
    return nil
  end
  return { key = (tostring(read(struct, "configName")):gsub("^COMBATV2_ABILITY_", "")), name = name, icon = icon }
end

-- The ability in COMBATV2_JUST_USED_ABILITY as { key, name, icon }, or nil when it has neither a name nor an
-- icon. key is the struct name without COMBATV2_ABILITY_, matching the cooldown keys in src/cooldowns.
function adapter.justUsed()
  local ok, info = pcall(readJustUsed)
  return ok and info or nil
end

local function readIconStruct(structID)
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
  local isCast = config.Param.COMBATV2_ABILITY_CHANNEL_IS_CAST
  return {
    configName = configName,
    icon = icon,
    name = name,
    isCast = isCast ~= nil and struct:HasParam(isCast) and struct:GetParamValue(isCast) == true,
  }
end

-- The combat or spell struct at structID, named COMBATV2_ or MAGIC_ such as MAGIC_VULNERABILITY, as
-- { configName, icon, name, isCast }, or nil when it is another kind of struct or lacks either param. Names the
-- channelled ability for src/channel and the just-used ability for src/targeteffects.
function adapter.iconStruct(structID)
  local ok, struct = pcall(readIconStruct, structID)
  return ok and struct or nil
end

local function readEntry(struct)
  local name, icon = nameAndIcon(struct)
  local configName = struct.configName
  if type(name) ~= "string" or name == "" or type(icon) ~= "number" or type(configName) ~= "string" then
    return nil
  end
  local levelParam = config.Param.COMBATV2_ABILITY_LEVEL_REQ
  local level = struct:HasParam(levelParam) and struct:GetParamValue(levelParam) or nil
  level = type(level) == "number" and math.tointeger(level) or nil
  return { struct = configName, name = name, icon = math.tointeger(icon), level = level and level > 1 and level or nil }
end

local function readBook(enum)
  local entries = {}
  for _, pair in ipairs(config.Enum[enum].values) do
    entries[#entries + 1] = readEntry(pair[2])
  end
  return entries
end

-- The abilities of one of the game's ability books, an enum of structs, as { struct, name, icon, level }, struct
-- being the config name and level the one its COMBATV2_ABILITY_LEVEL_REQ param asks, or nil when it does not read.
-- Reads the client once for each entry, so src/abilitybook asks for one book a tick and keeps what it gets.
function adapter.abilityBook(enum)
  local ok, entries = pcall(readBook, enum)
  return ok and entries or nil
end

local function readNamed(name)
  return readEntry(config.Struct[name])
end

-- The ability struct with config name name as { struct, name, icon, level }, or nil.
function adapter.abilityStruct(name)
  local ok, entry = pcall(readNamed, name)
  return ok and entry or nil
end

local function readLevel(skill)
  return Player.GetLevelCapped(SkillType[skill])
end

-- The player's level in skill, a SkillType name such as MAGIC, from their experience and not boosted or drained, or
-- nil when it does not read.
function adapter.skillLevel(skill)
  local ok, level = pcall(readLevel, skill)
  return ok and type(level) == "number" and level or nil
end

-- Whether the client has a cooldown var for a src/cooldowns key.
function adapter.hasCooldown(key)
  local ok, found = pcall(read, var.VarPlayer, "COMBATV2_COOLDOWN_" .. key .. "_START")
  return ok and found ~= nil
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

-- The description of the struct with config name name, for src/icons, or nil.
function adapter.structInfo(name)
  return text(readStructInfo, name)
end

local function readAbilityInfo(key)
  return describe(config.Struct["COMBATV2_ABILITY_" .. key])
end

-- Ability descriptions by cooldown key, read once; false when the struct is missing or has none.
local abilityInfo = {}

-- The description of the ability or spell struct for a cooldown key such as MAGIC_FINGER_OF_DEATH, for cooldown
-- tooltips, or nil. Each key reads the client once, on its first hover.
function adapter.abilityInfo(key)
  if abilityInfo[key] == nil then
    abilityInfo[key] = text(readAbilityInfo, key) or text(readStructInfo, key) or false
  end
  return abilityInfo[key] or nil
end

local function readItemName(objID)
  return config.Obj.FromID(objID).name
end

-- An item's options that mean it can be worn or wielded.
local WEAR_OPS = { Wear = true, Wield = true }

local function readWearable(objID)
  local obj = config.Obj.FromID(objID)
  local name = obj.name
  if type(name) ~= "string" or name == "" or name == "null" then
    return nil
  end
  for _, op in pairs(obj.interfaceOpNames) do
    if WEAR_OPS[op] then
      return name, true
    end
  end
  return name, false
end

-- An item id's name and whether it can be worn or wielded, for src/itemindex, or nil for no item.
function adapter.readItem(objID)
  local ok, name, wearable = pcall(readWearable, objID)
  if ok then
    return name, wearable
  end
end

-- The name of an item id, for src/icons, or nil.
function adapter.itemName(objID)
  return text(readItemName, objID)
end

local function readWeapon(name)
  local struct = config.Struct[name]
  local special = nameAndIcon(struct)
  local param = config.Param.COMBATV2_ABILITY_OBJECT
  local obj = struct:HasParam(param) and struct:GetParamValue(param) or nil
  local objID = type(obj) == "number" and obj or read(obj, "id")
  if type(special) ~= "string" or type(objID) ~= "number" or objID < 0 then
    return nil
  end
  return { struct = name, name = special, icon = -objID, weapon = readItemName(objID) }
end

-- A weapon special's struct with config name name, such as COMBATV2_ABILITY_WEAPON_INSTABILITY_COOLDOWN, as
-- { struct, name, icon, weapon }: the special's name, its weapon's item as a negative icon and that item's name, or
-- nil.
function adapter.weaponSpecial(name)
  local ok, entry = pcall(readWeapon, name)
  return ok and entry or nil
end

-- The config name of a sprite id, for src/icons, or nil.
function adapter.spriteName(sprite)
  return text(id.Sprite.FromID, sprite)
end

-- Saved data ------------------------------------------------------------------------------------------------

-- PersistentDB as the store src/settings loads from, saves to and deletes from: one structured table per key.
function adapter.store()
  return {
    get = function(key)
      return PersistentDB:GetStructuredData(key)
    end,
    set = function(key, value)
      if PersistentDB:SetStructuredData(key, value) == false then
        log("could not save", key)
      end
    end,
    delete = function(key)
      PersistentDB:Delete(key)
    end,
  }
end

return adapter
