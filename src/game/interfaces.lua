-- Where RuneUI finds what it reads and restyles in the game's own interfaces, and guarded reads, writes and
-- dynamic child walks of a game component. src/game/adapter reads through this map, and src/game/gameui and what it
-- holds restyle through it.
local gameids = require("src/data/gameids")
local ids = require("src/data/ids")
local util = require("src/lib/util")

local interfaces = {}

-- Each name below the client lacks, such as after a game update renames one. main.lua starts nothing while any is
-- missing, so no handler reads through a nil id.
interfaces.missing = {}

-- The client's id table for kind, recording each name it lacks in interfaces.missing.
local function recorded(kind)
  return setmetatable({}, {
    __index = function(_, name)
      local value = gameids[kind][name]
      if value == nil then
        interfaces.missing[#interfaces.missing + 1] = kind .. "." .. name
      end
      return value
    end,
  })
end

-- The sprites given, as { [sprite] = true }.
local function pieces(...)
  local set = {}
  for _, sprite in ipairs(ids.list(...)) do
    set[sprite] = true
  end
  return set
end

-- The sprites that say where a window frame's edges are, in each skin the game gives a frame: most windows', the
-- ribbon's and small windows', the action bars' and those of the legacy interface. A line runs over what the window
-- holds, under its title bar, or at the top of a frame without one, as any is while the interface is locked. They are
-- read through src/data/gameids, so one the client lacks is left out and stops nothing.
interfaces.FRAME_LINES = pieces(
  gameids.Sprite.RS3_CHILD_CONTENT_HEADER_TILE,
  gameids.Sprite.RS3_CHILD_TAB_BUFFER_TOP,
  gameids.Sprite.RS3_LEGACY_CHILD_CONTENT_HEADER_TILE,
  gameids.Sprite.RS3_LEGACY_CHILD_TAB_BUFFER_TOP
)
interfaces.FRAME_SIDES = pieces(
  gameids.Sprite.RS3_CHILD_FRAME_SIDE,
  gameids.Sprite.RS3_HUD_WINDOW_SIDE_TILE,
  gameids.Sprite.RS3_HUD_WINDOW_COMPACT_SIDE_TILE,
  gameids.Sprite.RS3_LEGACY_CHILD_FRAME_SIDE,
  gameids.Sprite.RS3_LEGACY_CHILD_FRAME_COMPACT_SIDE
)
interfaces.FRAME_TAB_BARS = pieces(gameids.Sprite.RS3_CHILD_TAB_BAR_TILE, gameids.Sprite.RS3_LEGACY_CHILD_TAB_BAR_TILE)
interfaces.FRAME_CONTENTS = pieces(
  gameids.Sprite.RS3_CHILD_CONTENT_TILE,
  gameids.Sprite.RS3_HUD_WINDOW_CONTENT_TILE,
  gameids.Sprite.RS3_LEGACY_CHILD_CONTENT_TILE
)

-- The layer the game shows its hover tooltips in, above every window, or nil when the client lacks it.
interfaces.TOOLTIPS = gameids.Component.TOPLEVEL_V2__TOOLTIPS_LAYER
-- The one drop-down menu every window's buttons share, the layer of its rows' text and that of the light behind the row
-- the mouse is on, each nil when the client lacks it.
interfaces.DROPDOWN = gameids.Component.TOPLEVEL_V2__DROPDOWN_PANEL
interfaces.DROPDOWN_ROWS = gameids.Component.TOPLEVEL_V2__DROPDOWN_LIST
interfaces.DROPDOWN_LIGHT = gameids.Component.TOPLEVEL_V2__DROPDOWN_HIGHLIGHT
-- The box of the extra action button, the one boss fights such as Kerapac's bring up, the picture in it, and the swipe
-- over that, hidden but while the button cools down. Each is nil when the client lacks it.
interfaces.EXTRA_ACTION_BOX = gameids.Component.TOPLEVEL_V2_EXTRA_ACTION_BUTTON__BUTTON_LAYER
interfaces.EXTRA_ACTION_PICTURE = gameids.Component.TOPLEVEL_V2_EXTRA_ACTION_BUTTON__BUTTON_GRAPHIC
interfaces.EXTRA_ACTION_SWIPE = gameids.Component.TOPLEVEL_V2_EXTRA_ACTION_BUTTON__BUTTON_GRAPHIC_COOLDOWN
-- The first and the last of the pictures the game draws any cooldown's swipe with, one after the other at an even pace.
interfaces.SWIPE_FIRST = gameids.Sprite.COMBATV2_COOLDOWN_ANIMATION_0
interfaces.SWIPE_LAST = gameids.Sprite.COMBATV2_COOLDOWN_ANIMATION_138

-- The client's ids, for the rest of this file, which note in interfaces.missing each name the client lacks.
local id = {
  Component = recorded("Component"),
  Interface = recorded("Interface"),
  Inv = recorded("Inv"),
  Sprite = recorded("Sprite"),
}

-- The game area, which the HUD draws in, and the plugin layers above and below game windows, as combined ids.
interfaces.GAME_AREA = id.Component.TOPLEVEL_V2__GAME_AREA
interfaces.PLUGIN_LAYER = id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_TOP
interfaces.BOTTOM_LAYER = id.Component.TOPLEVEL_V2__PLUGIN_BUILD_LAYER_BOTTOM

-- The static id of a component, from its combined id in id.Component, or nil when the client lacks the name.
local function static(combined)
  return combined and combined & 0xFFFF
end

-- The main action bar, whose stat labels hold the player's maximum lifepoints and prayer.
interfaces.MAIN_BAR = id.Interface.TOPLEVEL_V2_COMBAT_BAR
interfaces.LIFEPOINTS_LABEL = { static(id.Component.TOPLEVEL_V2_COMBAT_BAR__PLAYER_HEALTH_BAR), 0, 8 }
interfaces.PRAYER_LABEL = { static(id.Component.TOPLEVEL_V2_COMBAT_BAR__PLAYER_PRAYER_BAR), 0, 8 }
-- The main bar's stat bars, which a window resize rebuilds opaque.
interfaces.STAT_BARS = {
  interfaces.LIFEPOINTS_LABEL[1],
  interfaces.PRAYER_LABEL[1],
  static(id.Component.TOPLEVEL_V2_COMBAT_BAR__PLAYER_SUMMONING_BAR),
  static(id.Component.TOPLEVEL_V2_COMBAT_BAR__PLAYER_ADRENALINE_BAR),
}
-- The main bar's lock button, which takes hover without the bar's root seeing it.
interfaces.MAIN_LOCK = {
  static(id.Component.TOPLEVEL_V2_COMBAT_BAR__FULLSCREEN_PADLOCK_LAYER),
  static(id.Component.TOPLEVEL_V2_COMBAT_BAR__FULLSCREEN_PADLOCK),
}

-- Native action bars 1 to 5, the main bar first, each with its first slot background ID and highest static ID.
-- The background is the glow behind an active prayer's icon. Slots are SLOT_STRIDE IDs apart, with the button at
-- +1, the icon sprite at +2 and the keybind label at +9. The client tints the icon SLOT_DIM while its
-- ability can't be cast.
interfaces.ACTION_BARS = {
  {
    id = id.Interface.TOPLEVEL_V2_COMBAT_BAR,
    first = static(id.Component.TOPLEVEL_V2_COMBAT_BAR__PRAYER_BG_1),
    last = static(id.Component.TOPLEVEL_V2_COMBAT_BAR__AUTO_REVOLUTION_RESERVED_12),
  },
  {
    id = id.Interface.TOPLEVEL_V2_COMBAT_BAR2,
    first = static(id.Component.TOPLEVEL_V2_COMBAT_BAR2__PRAYER_BG_1),
    last = static(id.Component.TOPLEVEL_V2_COMBAT_BAR2__TEXT_14_COOLDOWN),
  },
  {
    id = id.Interface.TOPLEVEL_V2_COMBAT_BAR3,
    first = static(id.Component.TOPLEVEL_V2_COMBAT_BAR3__PRAYER_BG_1),
    last = static(id.Component.TOPLEVEL_V2_COMBAT_BAR3__FULLSCREEN_UP_ARROW),
  },
  {
    id = id.Interface.TOPLEVEL_V2_COMBAT_BAR4,
    first = static(id.Component.TOPLEVEL_V2_COMBAT_BAR4__PRAYER_BG_1),
    last = static(id.Component.TOPLEVEL_V2_COMBAT_BAR4__TEXT_14_COOLDOWN),
  },
  {
    id = id.Interface.TOPLEVEL_V2_COMBAT_BAR5,
    first = static(id.Component.TOPLEVEL_V2_COMBAT_BAR5__PRAYER_BG_1),
    last = static(id.Component.TOPLEVEL_V2_COMBAT_BAR5__TEXT_14_COOLDOWN),
  },
}
interfaces.SLOTS_PER_BAR = 14
interfaces.SLOT_STRIDE = 13
interfaces.SLOT_BUTTON = 1
interfaces.SLOT_ICON = 2
interfaces.SLOT_KEYBIND = 9
interfaces.SLOT_DIM = 0x333333
-- The sprite a slot holding an item shows, the item being its icon's associatedObjectID.
interfaces.SLOT_ITEM = id.Sprite.COMBATV2_BLANK_ABILITY
-- The native bar each COMBATV2_QUEUED_BAR value names, and the offset from COMBATV2_QUEUED_SLOT, counted from 1,
-- to the bar's slot counted from 0. A queue from a bar not listed draws no border.
interfaces.QUEUED_BARS = {
  [1003] = interfaces.MAIN_BAR,
  [1032] = id.Interface.TOPLEVEL_V2_COMBAT_BAR2,
  [1033] = id.Interface.TOPLEVEL_V2_COMBAT_BAR3,
  [1034] = id.Interface.TOPLEVEL_V2_COMBAT_BAR4,
  [1035] = id.Interface.TOPLEVEL_V2_COMBAT_BAR5,
}
interfaces.QUEUED_SLOT_OFFSET = -1

-- The window frames every action bar sits in: a bar root's parentStatic is its window's content static, with
-- the background two statics before it, the border one before and the settings button one after.
interfaces.WINDOWS = id.Interface.TOPLEVEL_V2
-- The game's ribbon: its interface, the part that holds the rest, the one that holds its buttons' icons, its highest
-- static ID, and the background, border and settings button of its window. nil while the client lacks one of those
-- names, which leaves the ribbon alone.
local ribbon = {
  id = gameids.Interface.TOPLEVEL_V2_RIBBON,
  root = static(gameids.Component.TOPLEVEL_V2_RIBBON__RIBBON_ROOT),
  icons = static(gameids.Component.TOPLEVEL_V2_RIBBON__WINDOW_CLICK),
  last = static(gameids.Component.TOPLEVEL_V2_RIBBON__INTERN_NOTE_LAYER),
  window = ids.list(
    static(gameids.Component.TOPLEVEL_V2__BUTTONS_WINDOW_BACKGROUND),
    static(gameids.Component.TOPLEVEL_V2__BUTTONS_WINDOW_BORDER),
    static(gameids.Component.TOPLEVEL_V2__BUTTONS_WINDOW_SETTINGS_BUTTON)
  ),
}
local named = ribbon.id and ribbon.root and ribbon.icons and ribbon.last and #ribbon.window == 3
interfaces.RIBBON = named and ribbon or nil

-- A window tab's background sprites, selected and not, and the selected ones alone, the legacy interface's last.
interfaces.TAB_SPRITES = pieces(
  gameids.Sprite.RS3_CHILD_TAB_SELECTED,
  gameids.Sprite.RS3_CHILD_TAB_UNSELECTED,
  gameids.Sprite.RS3_LEGACY_CHILD_TAB_SELECTED,
  gameids.Sprite.RS3_LEGACY_CHILD_TAB_UNSELECTED
)
interfaces.TAB_SELECTED = pieces(gameids.Sprite.RS3_CHILD_TAB_SELECTED, gameids.Sprite.RS3_LEGACY_CHILD_TAB_SELECTED)

-- The target panel: its highest static ID, which the client gives no name, its name and lifepoints labels, its
-- background sprite, dynamic child :25:0:0, which the client rebuilds opaque on its own, and its debuff icon
-- sprites every 3 static IDs from :38 to :71. A slot is empty when its sprite is -1 or it reads not
-- visibleGlobal: an expired or switched-away debuff keeps its sprite while invisible.
interfaces.TARGET_PANEL = id.Interface.TOPLEVEL_V2_TARGET_INFO
interfaces.TARGET_LAST_STATIC = 80
-- The padlock at the panel's top left, whose right click menu docks the panel to the target or puts it in a window of
-- its own.
interfaces.TARGET_LOCK = static(id.Component.TOPLEVEL_V2_TARGET_INFO__DOCKING_PADLOCK)
-- The part that holds the rest of the target panel, and the interface it sits under while the client keeps the panel
-- over the target. In a window of its own the panel sits under the game window.
interfaces.TARGET_WHOLE = static(id.Component.TOPLEVEL_V2_TARGET_INFO__UNIVERSE)
interfaces.TARGETING = id.Interface.TOPLEVEL_V2_TARGETING
interfaces.TARGET_NAME = static(id.Component.TOPLEVEL_V2_TARGET_INFO__NAME)
interfaces.TARGET_LIFEPOINTS = static(id.Component.TOPLEVEL_V2_TARGET_INFO__ENTITY_HEALTH_LEFT)
interfaces.TARGET_BACKGROUND = static(id.Component.TOPLEVEL_V2_TARGET_INFO__BACKGROUND)
interfaces.DEBUFF_FIRST = static(id.Component.TOPLEVEL_V2_TARGET_INFO__GRAPHIC_0)
interfaces.DEBUFF_LAST = static(id.Component.TOPLEVEL_V2_TARGET_INFO__GRAPHIC_11)
interfaces.DEBUFF_STEP = 3

-- The game's cast bar: its highest static ID, its time left label and the glow on its spark, whose alpha the
-- client animates.
interfaces.CAST_BAR = id.Interface.COMBATV2_CHANNEL_BAR
interfaces.CAST_BAR_LAST_STATIC = static(id.Component.COMBATV2_CHANNEL_BAR__BAR_FRAME_RIGHT_BOTTOM_GRAPHIC)
interfaces.CAST_BAR_DURATION = static(id.Component.COMBATV2_CHANNEL_BAR__DURATION_TEXT)
interfaces.CAST_BAR_GLOW = static(id.Component.COMBATV2_CHANNEL_BAR__BAR_RIGHT_END_INDICATOR_GLOW_GRAPHIC)

-- The buff bar and debuff bar share a layout: slot :<n>:0:0 holds the icon sprite, :<n>:0:1 the label, :<n>:0:2 and
-- :<n>:0:3 its frame. An icon showing an item reads sprite -1, and a slot the player's buff settings hide reads its
-- label not visibleGlobal. lastStatic is each bar's highest static ID, past the last one the client names. watchLast,
-- which src/game/adapter adds on each read, is the last slot a buff can fill next, and src/game/buffbars watches up to
-- it while the bar is hidden.
interfaces.BUFF_BARS = {
  buffs = {
    id = id.Interface.BUFF_BAR,
    first = static(id.Component.BUFF_BAR__BUFF_1),
    last = static(id.Component.BUFF_BAR__BUFF_50),
    lastStatic = 80,
  },
  debuffs = {
    id = id.Interface.DEBUFF_BAR,
    first = static(id.Component.DEBUFF_BAR__BUFF_1),
    last = static(id.Component.DEBUFF_BAR__BUFF_50),
    lastStatic = 60,
  },
}

-- The group window. Its member list holds the title label, dynamic child 0, reading "<leader>'s group", then a row of
-- dynamic children per member. A row's name label, portrait and rank sprite sit at these dynamic ids in the first row.
-- It ends with the lifepoints label, reading "current/max" without commas, or, for a member who is away, sooner with
-- the status label, reading "Offline. Last world: 205" or "On world: 204", in place of the lifepoints bar's first
-- sprite. The window stays loaded while closed, with every component not visibleGlobal and its rows frozen.
interfaces.GROUP_WINDOW = id.Interface.GROUP_CHILD
interfaces.GROUP_LIST = static(id.Component.GROUP_CHILD__BUILD_AREA)
interfaces.GROUP_TITLE = 0
interfaces.GROUP_ROW_NAME = 1
interfaces.GROUP_ROW_PORTRAIT = 13
interfaces.GROUP_ROW_RANK = 15
interfaces.GROUP_ROW_STATUS = 16
interfaces.GROUP_ROW_LIFEPOINTS = 23
-- The group window's highest static ID, its base layer and the area its member list scrolls in.
interfaces.GROUP_LAST_STATIC = static(id.Component.GROUP_CHILD__LOOTSHARE_BUTTON)
interfaces.GROUP_BASE = static(id.Component.GROUP_CHILD__BASE)
interfaces.GROUP_LIST_AREA = static(id.Component.GROUP_CHILD__SCROLLING_AREA)
-- The layer whose dynamic children draw the line over the group window's buttons, or nil when the client lacks it.
interfaces.GROUP_LINE = static(gameids.Component.GROUP_CHILD__BOTTOM_LINE)
-- The layer whose dynamic children are the member rows' click areas, the first row's being child 0.
interfaces.GROUP_CLICK_AREA = static(id.Component.GROUP_CHILD__CLICK_AREA)
-- The op of a member row's Set team entry, seen on the leader's own row.
interfaces.GROUP_ROW_TEAM_OP = 7
-- The group window's buttons. Icon buttons are a 24px layer static holding an icon sprite static: set status, invite
-- by name, loot share, leave group, invitation setting, start game, create group, want members and find content. The
-- game shows only those that apply. The group and banned list tabs, statics 30 to 33, sit at the right end of strip
-- 10.
interfaces.GROUP_ICON_BUTTONS = {
  { static(id.Component.GROUP_CHILD__SET_STATUS_BUTTON_LAYER), static(id.Component.GROUP_CHILD__SET_STATUS_BUTTON) },
  { static(id.Component.GROUP_CHILD__INVITE_BY_NAME_LAYER), static(id.Component.GROUP_CHILD__INVITE_BY_NAME_BUTTON) },
  { static(id.Component.GROUP_CHILD__LOOTSHARE_LAYER), static(id.Component.GROUP_CHILD__LOOTSHARE_BUTTON) },
  { static(id.Component.GROUP_CHILD__LEAVE_GROUP_LAYER), static(id.Component.GROUP_CHILD__LEAVE_GROUP_BUTTON) },
  {
    static(id.Component.GROUP_CHILD__INVITATION_SETTING_BUTTON_LAYER),
    static(id.Component.GROUP_CHILD__INVITATION_SETTING_BUTTON),
  },
  { static(id.Component.GROUP_CHILD__START_GAME_LAYER), static(id.Component.GROUP_CHILD__START_GAME_BUTTON) },
  { static(id.Component.GROUP_CHILD__CREATE_GROUP_LAYER), static(id.Component.GROUP_CHILD__CREATE_GROUP_BUTTON) },
  { static(id.Component.GROUP_CHILD__WANT_MEMBERS_LAYER), static(id.Component.GROUP_CHILD__WANT_MEMBERS_BUTTON) },
  { static(id.Component.GROUP_CHILD__FIND_CONTENT_LAYER), static(id.Component.GROUP_CHILD__FIND_CONTENT_BUTTON) },
}
-- Leave Group's layer, which the folded sidebar keeps on screen while the window is held.
interfaces.GROUP_LEAVE = static(id.Component.GROUP_CHILD__LEAVE_GROUP_LAYER)
-- The icon buttons' strip, and the strip that holds it and takes clicks only inside its own box. The client
-- stops showing the icon strip when it is narrower than its row of buttons: at width it stays shown.
interfaces.GROUP_ICON_STRIP = {
  strip = static(id.Component.GROUP_CHILD__GROUP_BUTTON_LAYER),
  holder = static(id.Component.GROUP_CHILD__FIXED_AREA),
  width = 254,
}
interfaces.GROUP_ICON_STRIPS = { interfaces.GROUP_ICON_STRIP.holder, interfaces.GROUP_ICON_STRIP.strip }
-- The list's scrollbar on its right edge, and the tabs that swap the member list for the banned list, which the
-- client places inside strip 10, and the strip of the wide Ready button, which does what set status does.
interfaces.GROUP_HIDDEN = {
  static(id.Component.GROUP_CHILD__BUTTON_AREA),
  static(id.Component.GROUP_CHILD__SCROLLBAR),
  static(id.Component.GROUP_CHILD__GROUP_BUTTON),
  static(id.Component.GROUP_CHILD__GROUP_BUTTON_SELECTED),
  static(id.Component.GROUP_CHILD__IGNORE_BUTTON),
  static(id.Component.GROUP_CHILD__IGNORE_BUTTON_SELECTED),
}
interfaces.GROUP_SIZE = static(id.Component.GROUP_CHILD__GROUP_SIZE)
-- The window frame in WINDOWS that holds the group window while it has a window to itself: the frame's own
-- static, the content static the group window's base sits in, its background, border, the tab strip that
-- lists every window tabbed into the frame, and its last static.
interfaces.GROUP_FRAME = {
  window = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW),
  background = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_BACKGROUND),
  content = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_CONTENT),
  border = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_BORDER),
  tabs = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_TABS),
  last = static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_TABS_SCROLL),
}
-- The frame's parts beside its content: its background, edit block, scrollbar, border, close button and tabs.
interfaces.GROUP_FRAME_CHROME = {
  interfaces.GROUP_FRAME.background,
  static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_EDIT_BLOCK),
  static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_SCROLL),
  interfaces.GROUP_FRAME.border,
  static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_CLOSE_BUTTON),
  static(id.Component.TOPLEVEL_V2__GROUP_LIST_WINDOW_TAB_BACKGROUND),
  interfaces.GROUP_FRAME.tabs,
  interfaces.GROUP_FRAME.last,
}
-- How far past the party cells and the sidebar the window frame is sized.
interfaces.GROUP_SPREAD_MARGIN = 24
-- The layers above the member rows' click areas and the button strips, from the window frame down. A click
-- area or a button takes clicks only inside every layer above it.
interfaces.GROUP_SPREAD = {
  { interfaces.WINDOWS, interfaces.GROUP_FRAME.window },
  { interfaces.WINDOWS, interfaces.GROUP_FRAME.content },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_BASE },
  { interfaces.GROUP_WINDOW, static(id.Component.GROUP_CHILD__CONTENT) },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_LIST_AREA },
  { interfaces.GROUP_WINDOW, interfaces.GROUP_CLICK_AREA },
}

-- The game lists whose dynamic children hold player names, by the relation each gives a nameplate: the friends
-- list, the friends chat's members, and the clan chat's members and its guests.
interfaces.RELATION_LISTS = {
  { kind = "friend", id = id.Interface.FRIENDS2, static = static(id.Component.FRIENDS2__FRIEND_NAME_LAYER) },
  {
    kind = "friendsChat",
    id = id.Interface.FRIENDSCHAT_CHILD,
    static = static(id.Component.FRIENDSCHAT_CHILD__CLANLIST),
  },
  { kind = "clan", id = id.Interface.CLAN_CHAT, static = static(id.Component.CLAN_CHAT__CLANLIST) },
  { kind = "guest", id = id.Interface.CLAN_CHAT, static = static(id.Component.CLAN_CHAT__GUESTCLANLIST) },
}

-- The game's ignore list: its names are dynamic children of rows, and one of counters reads how many it holds, such
-- as "3/400".
interfaces.IGNORE_LIST = {
  id = id.Interface.FRIENDS2,
  rows = static(id.Component.FRIENDS2__IGNOREBOX),
  counters = { static(id.Component.FRIENDS2__IGNORE_INFO), static(id.Component.FRIENDS2__IGNORE_TITLE) },
}

-- The game's Metrics window, the component that shows while it is open, and its combat row's layer, whose dynamic
-- labels are the row's column headers and then their values.
interfaces.METRICS = id.Interface.TELEMETRY
interfaces.METRICS_CONTENT = static(id.Component.TELEMETRY__TELEMETRY_WINDOW_CONTENT)
interfaces.METRICS_COMBAT = static(id.Component.TELEMETRY__COMBAT_DRAW_LAYER)

-- The game's minimap, whose root spans it, and the clock by it, whose label reads the time of day in hours and
-- minutes.
interfaces.MINIMAP = id.Interface.TOPLEVEL_V2_MINIMAP
interfaces.MINIMAP_ROOT = static(id.Component.TOPLEVEL_V2_MINIMAP__MINIMAP)
interfaces.CLOCK_TEXT = static(id.Component.TOPLEVEL_V2_MINIMAP__CLOCK_TEXT)

-- The worn-equipment inventory and the backpack.
interfaces.WORN_INV = id.Inv.WORN
interfaces.BACKPACK_INV = id.Inv.INV

local function index(obj, field)
  return obj[field]
end

-- Reads a field from a game proxy, returning nil for one that does not expose it and for no proxy. Always one value, so
-- it is safe as a tostring argument. Runs many times a tick, so it passes index to pcall rather than building a closure
-- per read, and tests for nil first, as raising builds a message.
function interfaces.read(obj, field)
  if obj == nil then
    return nil
  end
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

-- Whether two alphas are one to the client: it holds an alpha in a byte, so one reads back up to 1/255 from what was
-- written.
function interfaces.sameAlpha(alpha, other)
  return math.abs(alpha - other) <= 0.005
end

-- The fields of a game component's position and size: offsets, and shares of its parent's size and of its own.
local LAYOUT_FIELDS = {
  position = { "x", "y", "xParentPc", "yParentPc", "xSelfPc", "ySelfPc" },
  size = { "width", "height", "widthParentPc", "heightParentPc" },
}

-- Reads the fields of c's property, position or size, into layout by name. Returns whether they all read.
local function readLayout(c, property, layout)
  local value = interfaces.read(c, property)
  for _, field in ipairs(LAYOUT_FIELDS[property]) do
    local n = value ~= nil and interfaces.read(value, field)
    if type(n) ~= "number" then
      return false
    end
    layout[field] = n
  end
  return true
end

-- Where the client places c in its parent, as its position's fields by name, or nil when one does not read.
function interfaces.placeOf(c)
  local place = {}
  return readLayout(c, "position", place) and place or nil
end

-- Places c as interfaces.placeOf read it.
function interfaces.setPlace(c, place)
  c:SetPos(place.x, place.y, place.xParentPc, place.yParentPc, place.xSelfPc, place.ySelfPc)
end

-- How the client lays c out, as its position's and size's fields by name, or nil when one does not read. A
-- part laid out by a share of its parent follows the parent, which the box it resolves to does not say.
function interfaces.layoutOf(c)
  local layout = interfaces.placeOf(c)
  return layout and readLayout(c, "size", layout) and layout or nil
end

-- Lays c out as interfaces.layoutOf read it.
function interfaces.setLayout(c, layout)
  interfaces.setPlace(c, layout)
  c:SetSize(layout.width, layout.height, layout.widthParentPc, layout.heightParentPc)
end

local function results(ok, ...)
  if ok then
    return ...
  end
end

-- fn wrapped to return its results, or nothing when it raises, as a client call on a missing thing does.
function interfaces.guarded(fn)
  return function(...)
    return results(pcall(fn, ...))
  end
end

-- Runs each of steps, logging one that raises, so that the rest of a shutdown still puts the game's interfaces back.
function interfaces.runAll(steps)
  for _, step in ipairs(steps) do
    local ok, why = pcall(step)
    if not ok then
      log("cannot finish stopping:", why)
    end
  end
end

-- What the eachChild under way was given, which visit reads, so that no call builds a closure.
local walk = {}
local function visit(child)
  if not walk.opaque or interfaces.read(child, "alpha") ~= 0 then
    local category, dynamic = interfaces.read(child, "categoryID"), interfaces.read(child, "dynamicID")
    walk.fn(walk.prefix .. ":" .. tostring(category) .. ":" .. tostring(dynamic), child, category, dynamic, walk.arg)
  end
  return false
end

-- Calls fn(key, child, categoryID, dynamicID, arg) for each dynamic child of c, with key
-- prefix .. ":category:dynamic", or with opaque only for those not at alpha 0. An id that cannot be read reads nil. arg
-- passes through, so a caller needs no closure of its own. fn walks no children itself.
function interfaces.eachChild(c, prefix, fn, arg, opaque)
  local iterate = interfaces.read(c, "IterateDynamicComponents")
  if iterate ~= nil then
    walk.prefix, walk.fn, walk.arg, walk.opaque = prefix, fn, arg, opaque
    pcall(iterate, c, visit)
  end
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

-- As component, for a combined id, an interface's id over its component's static id.
function interfaces.combined(combinedID, categoryID, dynamicID)
  return interfaces.component(combinedID >> 16, combinedID & 0xFFFF, categoryID, dynamicID)
end

-- Counts a window's tab among the children of a frame's tabs component, for tabCount.
local tabs = 0
local function countTab(child)
  if interfaces.TAB_SPRITES[interfaces.read(child, "spriteID")] then
    tabs = tabs + 1
  end
  return false
end

-- How many windows share a frame, by c, the component that draws its tabs, or nil when that cannot be read. A window on
-- its own has one tab, its own, which the game does not show.
function interfaces.tabCount(c)
  local iterate = c and interfaces.read(c, "IterateDynamicComponents")
  tabs = 0
  return iterate and pcall(iterate, c, countTab) and tabs or nil
end

-- Text of a label component, or nil when it is missing or empty.
function interfaces.label(interfaceID, staticID, categoryID, dynamicID)
  local c = interfaces.component(interfaceID, staticID, categoryID, dynamicID)
  local text = c and interfaces.read(c, "content")
  if type(text) == "string" and text ~= "" then
    return text
  end
end

-- Whether the game has the interface that c is on open, as it always has the top level. The client goes on giving the
-- parts of one it has closed, which read as visible with the text they start out with, but no `parent` leads out of the
-- interface from them.
function interfaces.isOpen(c)
  local home = interfaces.read(c, "interfaceID")
  while c ~= nil and home ~= interfaces.WINDOWS and interfaces.read(c, "interfaceID") == home do
    c = interfaces.read(c, "parent")
  end
  return c ~= nil
end

-- The static of interface interfaceID while the game shows it, or nil.
function interfaces.shown(interfaceID, staticID)
  local c = interfaces.component(interfaceID, staticID)
  return c ~= nil and interfaces.read(c, "visibleGlobal") == true and interfaces.isOpen(c) and c or nil
end

-- The text of a label the game shows, on one line and without tags, and the label, or nil. staticID can be nil.
function interfaces.shownText(interfaceID, staticID)
  local c = staticID and interfaces.shown(interfaceID, staticID)
  local text = c and interfaces.read(c, "content")
  text = type(text) == "string" and util.plain(text:gsub("<br>", " ")):gsub("%s+", " "):match("^ ?(.-) ?$") or ""
  if text ~= "" then
    return text, c
  end
end

return interfaces
