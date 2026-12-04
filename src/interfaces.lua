-- Where RuneUI finds what it reads and restyles in the game's own interfaces, and guarded reads, writes and
-- dynamic child walks of a game component. src/adapter reads through this map, and src/gameui and src/actionbars
-- restyle through it.
local interfaces = {}

-- The main action bar, whose stat labels hold the player's maximum lifepoints and prayer.
interfaces.MAIN_BAR = id.Interface.TOPLEVEL_V2_COMBAT_BAR
interfaces.LIFEPOINTS_LABEL = { 9, 0, 8 }
interfaces.PRAYER_LABEL = { 16, 0, 8 }
-- The main bar's stat bars, which a window resize rebuilds opaque.
interfaces.STAT_BARS = { 9, 16, 22, 57 }
-- The main bar's lock button, which takes hover without the bar's root seeing it.
interfaces.MAIN_LOCK = { 269, 270 }

-- Native action bars 1 to 5, the main bar first, each with its first slot background ID and highest static ID.
-- Slots are SLOT_STRIDE IDs apart, with the button at +1, the icon sprite at +2 and the keybind label at +9.
-- The client tints the icon SLOT_DIM while its ability can't be cast.
interfaces.ACTION_BARS = {
  { id = id.Interface.TOPLEVEL_V2_COMBAT_BAR, first = 64, last = 270 },
  { id = id.Interface.TOPLEVEL_V2_COMBAT_BAR2, first = 19, last = 198 },
  { id = id.Interface.TOPLEVEL_V2_COMBAT_BAR3, first = 17, last = 198 },
  { id = id.Interface.TOPLEVEL_V2_COMBAT_BAR4, first = 14, last = 193 },
  { id = id.Interface.TOPLEVEL_V2_COMBAT_BAR5, first = 14, last = 193 },
}
interfaces.SLOTS_PER_BAR = 14
interfaces.SLOT_STRIDE = 13
interfaces.SLOT_BUTTON = 1
interfaces.SLOT_ICON = 2
interfaces.SLOT_KEYBIND = 9
interfaces.SLOT_DIM = 0x333333
-- The native bar each COMBATV2_QUEUED_BAR value names, and the offset from COMBATV2_QUEUED_SLOT, counted from 1,
-- to the bar's slot counted from 0. A queue from a bar not listed draws no border.
interfaces.QUEUED_BARS = { [1003] = interfaces.MAIN_BAR }
interfaces.QUEUED_SLOT_OFFSET = -1

-- The window frames every action bar sits in: a bar root's parentStatic is its window's content static, with
-- the background two statics before it, the border one before and the settings button one after.
interfaces.WINDOWS = id.Interface.TOPLEVEL_V2
-- A window tab's background sprites, selected and not.
interfaces.TAB_SELECTED = id.Sprite.RS3_CHILD_TAB_SELECTED
interfaces.TAB_UNSELECTED = id.Sprite.RS3_CHILD_TAB_UNSELECTED

-- The target panel: its highest static ID, its name and lifepoints labels, its background sprite, dynamic
-- child :25:0:0, which the client rebuilds opaque on its own, and its debuff icon sprites every 3 static IDs
-- from :38 to :71. A slot is empty when its sprite is -1 or it reads not visibleGlobal: an expired or
-- switched-away debuff keeps its sprite while invisible.
interfaces.TARGET_PANEL = id.Interface.TOPLEVEL_V2_TARGET_INFO
interfaces.TARGET_LAST_STATIC = 80
interfaces.TARGET_NAME = 21
interfaces.TARGET_LIFEPOINTS = 34
interfaces.TARGET_BACKGROUND = 25
interfaces.DEBUFF_FIRST = 38
interfaces.DEBUFF_LAST = 71
interfaces.DEBUFF_STEP = 3

-- The game's cast bar: its highest static ID, its time left label and the glow on its spark, whose alpha the
-- client animates.
interfaces.CAST_BAR = id.Interface.COMBATV2_CHANNEL_BAR
interfaces.CAST_BAR_LAST_STATIC = 37
interfaces.CAST_BAR_DURATION = 5
interfaces.CAST_BAR_GLOW = 19

-- The buff bar and debuff bar share a layout: slot :<n>:0:0 holds the icon sprite, :<n>:0:1 the label,
-- :<n>:0:2 and :<n>:0:3 its frame. An icon showing an item reads sprite -1, and a slot the player's buff
-- settings hide reads its label not visibleGlobal. lastStatic is each bar's highest static ID. watchLast is
-- the last slot a buff can fill next: src/adapter sets it from the last filled slot each tick, and src/gameui
-- watches up to it after each tick while the bars are hidden.
interfaces.BUFF_BARS = {
  buffs = { id = id.Interface.BUFF_BAR, first = 19, last = 68, lastStatic = 80 },
  debuffs = { id = id.Interface.DEBUFF_BAR, first = 2, last = 51, lastStatic = 60 },
}

-- The group window. Its member list holds the title label, dynamic child 0, reading "<leader>'s group", then
-- one row of GROUP_ROW_STRIDE dynamic children per member. A row's name label, rank sprite and lifepoints
-- label, reading "current/max" without commas, sit at these dynamic ids in the first row. The window stays
-- loaded while closed, with every component not visibleGlobal and its rows frozen.
interfaces.GROUP_WINDOW = id.Interface.GROUP_CHILD
interfaces.GROUP_LIST = 3
interfaces.GROUP_TITLE = 0
interfaces.GROUP_ROW_STRIDE = 23
interfaces.GROUP_ROW_NAME = 1
interfaces.GROUP_ROW_RANK = 15
interfaces.GROUP_ROW_LIFEPOINTS = 23
-- The group window's highest static ID, its base layer and the area its member list scrolls in.
interfaces.GROUP_LAST_STATIC = 93
interfaces.GROUP_BASE = 11
interfaces.GROUP_LIST_AREA = 5
-- The layer whose dynamic children are the member rows' click areas, the first row's being child 0.
interfaces.GROUP_CLICK_AREA = 1
-- The op of a member row's Set team entry, which every row's right click menu holds.
interfaces.GROUP_ROW_TEAM_OP = 7
-- The group window's buttons. Icon buttons are a 24px layer static holding an icon sprite static: set status,
-- invite by name, loot share, leave group, invitation setting, start game, create group, want members and find
-- content. The group size label and the Ready button's layer and text complete the set. The game shows only
-- those that apply. The group and banned list tabs, statics 30 to 33, sit at the right end of strip 10.
interfaces.GROUP_ICON_BUTTONS = {
  { 20, 57 },
  { 19, 51 },
  { 27, 93 },
  { 23, 35 },
  { 21, 28 },
  { 22, 34 },
  { 24, 36 },
  { 25, 37 },
  { 26, 45 },
}
-- The three strips that hold those buttons, above and below the member list.
interfaces.GROUP_BUTTON_STRIPS = { 0, 10, 18 }
-- The two of them that stop a click, each around its own buttons. Strip 10 only holds strip 18.
interfaces.GROUP_CLICK_STRIPS = { 0, 18 }
-- The icon buttons' strip, and the strip that holds it and takes clicks only inside its own box. The client
-- stops showing the icon strip when it is narrower than its row of buttons: at width it stays shown.
interfaces.GROUP_ICON_STRIP = { strip = 18, holder = 10, width = 254 }
-- The list's scrollbar on its right edge, and the tabs that swap the member list for the banned list, which the
-- client places inside strip 10.
interfaces.GROUP_HIDDEN = { 7, 30, 31, 32, 33 }
interfaces.GROUP_SIZE = 29
interfaces.GROUP_READY = { layer = 6, text = 44 }
-- The window frame in WINDOWS that holds the group window while it has a window to itself: the frame's own
-- static, the content static the group window's base sits in, its background, border and close button, and
-- its last static.
interfaces.GROUP_FRAME = { window = 523, background = 524, content = 525, border = 528, last = 532 }
-- The frame's parts beside its content: its background, edit block, scrollbar, border, close button and tabs.
interfaces.GROUP_FRAME_CHROME = { 524, 526, 527, 528, 529, 530, 531, 532 }
-- How far past the party cells and the sidebar the window frame is sized.
interfaces.GROUP_SPREAD_MARGIN = 24
-- The layers above the member rows' click areas and the button strips, from the window frame down. A click
-- area or a button takes clicks only inside every layer above it.
interfaces.GROUP_SPREAD = {
  { interfaces.WINDOWS, interfaces.GROUP_FRAME.window },
  { interfaces.WINDOWS, interfaces.GROUP_FRAME.content },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_BASE },
  { interfaces.GROUP_WINDOW, 9 },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_LIST_AREA },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA },
}

-- The game lists whose dynamic children hold player names, by the relation each gives a nameplate: the friends
-- list, the friends chat's members, and the clan chat's members and its guests.
interfaces.RELATION_LISTS = {
  { kind = "friend", id = 550, static = 7 },
  { kind = "friendsChat", id = 1427, static = 29 },
  { kind = "clan", id = 1110, static = 83 },
  { kind = "guest", id = 1110, static = 38 },
}

-- config.Inv.WORN, the worn-equipment inventory.
interfaces.WORN_INV = 94

local function index(obj, field)
  return obj[field]
end

-- Reads a field from a game proxy, returning nil when the proxy does not expose it. Always one value, so it is
-- safe as a tostring argument. Runs many times a tick, so it passes index to pcall rather than building a
-- closure per read.
function interfaces.read(obj, field)
  local ok, value = pcall(index, obj, field)
  if ok then
    return value
  end
  return nil
end

local function assign(obj, field, value)
  obj[field] = value
end

-- Writes value to a field of a game proxy, ignoring a proxy that refuses it. Passes assign to pcall rather than
-- building a closure per write.
function interfaces.write(obj, field, value)
  pcall(assign, obj, field, value)
end

-- Calls fn(key, child, categoryID, dynamicID, arg) for each dynamic child of c, with key
-- prefix .. ":category:dynamic". An id that cannot be read reads nil. arg passes through, so a caller needs no
-- closure of its own.
function interfaces.eachChild(c, prefix, fn, arg)
  pcall(function()
    c:IterateDynamicComponents(function(child)
      local category = interfaces.read(child, "categoryID")
      local dynamic = interfaces.read(child, "dynamicID")
      fn(prefix .. ":" .. tostring(category) .. ":" .. tostring(dynamic), child, category, dynamic, arg)
      return false
    end)
  end)
end

-- A top-level layer by its id alone, a static component, or a dynamic child when categoryID is given, or nil
-- while the interface is unloaded. The client refuses a nil argument, so each form passes only what it has.
function interfaces.component(interfaceID, staticID, categoryID, dynamicID)
  if staticID == nil then
    return ui.Interfaces:GetComponent(interfaceID)
  end
  if categoryID == nil then
    return ui.Interfaces:GetComponent(interfaceID, staticID)
  end
  return ui.Interfaces:GetComponent(interfaceID, staticID, categoryID, dynamicID)
end

-- Text of a label component, or nil when it is missing or empty.
function interfaces.label(interfaceID, staticID, categoryID, dynamicID)
  local c = interfaces.component(interfaceID, staticID, categoryID, dynamicID)
  local text = c and interfaces.read(c, "content")
  if type(text) == "string" and text ~= "" then
    return text
  end
end

return interfaces
