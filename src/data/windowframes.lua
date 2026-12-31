-- The window frames RuneUI recolours, one line each, their components named without their interface's prefix and
-- resolved to combined ids at load. name keys saved settings, and label is what the options call it. window is a layer
-- visible while the window is open, and background, border and tabs the components whose dynamic children draw the
-- frame. tabs is the strip behind a window's tabs, and tabRow, added at load, the component that draws the tabs
-- themselves. of names the interface they are in for a window that draws its own frame, and the rest are in the game's top
-- level interface.
--
-- fades marks an action bar's or the ribbon's, which src/game/actionbars and src/game/gameribbon can fade as a whole.
-- held marks one whose alpha RuneUI holds elsewhere, which takes no opacity and no style of its own. covered marks one
-- whose own solid rows hide its background but for gaps, which keeps the game's background colour. menu marks one with
-- tabs that the player opens for a moment, over the others.
local id = require("src/data/gameids")

-- stylua: ignore
local frames = {
  { name = "BUTTONS_WINDOW", label = "Ribbon", window = "BUTTONS_WINDOW", background = "BUTTONS_WINDOW_BACKGROUND", border = "BUTTONS_WINDOW_BORDER", fades = true },
  { name = "ACTION_WINDOW", label = "Main bar", window = "ACTION_WINDOW", background = "ACTION_WINDOW_BACKGROUND", border = "ACTION_WINDOW_BORDER", fades = true },
  { name = "ACTION_WINDOW_2", label = "Action bar 2", window = "ACTION_WINDOW_2", background = "ACTION_WINDOW_BACKGROUND_2", border = "ACTION_WINDOW_BORDER_2", fades = true },
  { name = "ACTION_WINDOW_3", label = "Action bar 3", window = "ACTION_WINDOW_3", background = "ACTION_WINDOW_BACKGROUND_3", border = "ACTION_WINDOW_BORDER_3", fades = true },
  { name = "ACTION_WINDOW_4", label = "Action bar 4", window = "ACTION_WINDOW_4", background = "ACTION_WINDOW_BACKGROUND_4", border = "ACTION_WINDOW_BORDER_4", fades = true },
  { name = "ACTION_WINDOW_5", label = "Action bar 5", window = "ACTION_WINDOW_5", background = "ACTION_WINDOW_BACKGROUND_5", border = "ACTION_WINDOW_BORDER_5", fades = true },
  { name = "MINIMAP_WINDOW", label = "Minimap", window = "MINIMAP_WINDOW", background = "MINIMAP_WINDOW_BACKGROUND", border = "MINIMAP_WINDOW_BORDER" },
  { name = "INVENTORY_WINDOW", label = "Backpack", window = "INVENTORY_WINDOW", background = "INVENTORY_WINDOW_BACKGROUND", border = "INVENTORY_WINDOW_BORDER", tabs = "INVENTORY_WINDOW_TAB_BACKGROUND" },
  { name = "WORN_WINDOW", label = "Worn equipment", window = "WORN_WINDOW", background = "WORN_WINDOW_BACKGROUND", border = "WORN_WINDOW_BORDER", tabs = "WORN_WINDOW_TAB_BACKGROUND" },
  { name = "LORE_WINDOW", label = "Familiar", window = "LORE_WINDOW", background = "LORE_WINDOW_BACKGROUND", border = "LORE_WINDOW_BORDER", tabs = "LORE_WINDOW_TAB_BACKGROUND" },
  { name = "PRAYER_WINDOW", label = "Prayer", window = "PRAYER_WINDOW", background = "PRAYER_WINDOW_BACKGROUND", border = "PRAYER_WINDOW_BORDER", tabs = "PRAYER_WINDOW_TAB_BACKGROUND" },
  { name = "ABILITY_WINDOW_MELEE", label = "Melee abilities", window = "ABILITY_WINDOW_MELEE", background = "ABILITY_WINDOW_BACKGROUND_MELEE", border = "ABILITY_WINDOW_BORDER_MELEE", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MELEE" },
  { name = "ABILITY_WINDOW_RANGED", label = "Ranged abilities", window = "ABILITY_WINDOW_RANGED", background = "ABILITY_WINDOW_BACKGROUND_RANGED", border = "ABILITY_WINDOW_BORDER_RANGED", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_RANGED" },
  { name = "ABILITY_WINDOW_MAGIC", label = "Magic", window = "ABILITY_WINDOW_MAGIC", background = "ABILITY_WINDOW_BACKGROUND_MAGIC", border = "ABILITY_WINDOW_BORDER_MAGIC", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MAGIC" },
  { name = "ABILITY_WINDOW_MAGIC_ABILITY", label = "Magic abilities", window = "ABILITY_WINDOW_MAGIC_ABILITY", background = "ABILITY_WINDOW_BACKGROUND_MAGIC_ABILITY", border = "ABILITY_WINDOW_BORDER_MAGIC_ABILITY", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MAGIC_ABILITY" },
  { name = "ABILITY_WINDOW_MAGIC_COMBAT", label = "Combat spells", window = "ABILITY_WINDOW_MAGIC_COMBAT", background = "ABILITY_WINDOW_BACKGROUND_MAGIC_COMBAT", border = "ABILITY_WINDOW_BORDER_MAGIC_COMBAT", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MAGIC_COMBAT" },
  { name = "ABILITY_WINDOW_MAGIC_TELEPORT", label = "Teleport spells", window = "ABILITY_WINDOW_MAGIC_TELEPORT", background = "ABILITY_WINDOW_BACKGROUND_MAGIC_TELEPORT", border = "ABILITY_WINDOW_BORDER_MAGIC_TELEPORT", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MAGIC_TELEPORT" },
  { name = "ABILITY_WINDOW_MAGIC_SKILLING", label = "Skilling spells", window = "ABILITY_WINDOW_MAGIC_SKILLING", background = "ABILITY_WINDOW_BACKGROUND_MAGIC_SKILLING", border = "ABILITY_WINDOW_BORDER_MAGIC_SKILLING", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_MAGIC_SKILLING" },
  { name = "ABILITY_WINDOW_NECROMANCY", label = "Necromancy", window = "ABILITY_WINDOW_NECROMANCY", background = "ABILITY_WINDOW_BACKGROUND_NECROMANCY", border = "ABILITY_WINDOW_BORDER_NECROMANCY", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_NECROMANCY" },
  { name = "ABILITY_WINDOW_NECROMANCY_ABILITIES", label = "Necromancy abilities", window = "ABILITY_WINDOW_NECROMANCY_ABILITIES", background = "ABILITY_WINDOW_BACKGROUND_NECROMANCY_ABILITIES", border = "ABILITY_WINDOW_BORDER_NECROMANCY_ABILITIES", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_NECROMANCY_ABILITIES" },
  { name = "ABILITY_WINDOW_NECROMANCY_SPELLS", label = "Necromancy spells", window = "ABILITY_WINDOW_NECROMANCY_SPELLS", background = "ABILITY_WINDOW_BACKGROUND_NECROMANCY_SPELLS", border = "ABILITY_WINDOW_BORDER_NECROMANCY_SPELLS", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_NECROMANCY_SPELLS" },
  { name = "ABILITY_WINDOW_DEFCON", label = "Defensive abilities", window = "ABILITY_WINDOW_DEFCON", background = "ABILITY_WINDOW_BACKGROUND_DEFCON", border = "ABILITY_WINDOW_BORDER_DEFCON", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_DEFCON" },
  { name = "ABILITY_WINDOW_DEFENCE", label = "Defence abilities", window = "ABILITY_WINDOW_DEFENCE", background = "ABILITY_WINDOW_BACKGROUND_DEFENCE", border = "ABILITY_WINDOW_BORDER_DEFENCE", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_DEFENCE" },
  { name = "ABILITY_WINDOW_CONSTITUTION", label = "Constitution abilities", window = "ABILITY_WINDOW_CONSTITUTION", background = "ABILITY_WINDOW_BACKGROUND_CONSTITUTION", border = "ABILITY_WINDOW_BORDER_CONSTITUTION", tabs = "ABILITY_WINDOW_TAB_BACKGROUND_CONSTITUTION" },
  { name = "MINIGAME_WINDOW", label = "Minigame", window = "MINIGAME_WINDOW", background = "MINIGAME_WINDOW_BACKGROUND", border = "MINIGAME_WINDOW_BORDER", tabs = "MINIGAME_WINDOW_TAB_BACKGROUND" },
  { name = "STATS_WINDOW", label = "Skills", window = "STATS_WINDOW", background = "STATS_WINDOW_BACKGROUND", border = "STATS_WINDOW_BORDER", tabs = "STATS_WINDOW_TAB_BACKGROUND" },
  { name = "MUSIC_WINDOW", label = "Music", window = "MUSIC_WINDOW", background = "MUSIC_WINDOW_BACKGROUND", border = "MUSIC_WINDOW_BORDER", tabs = "MUSIC_WINDOW_TAB_BACKGROUND" },
  { name = "TELEMETRY_WINDOW", label = "Metrics", window = "TELEMETRY_WINDOW", background = "TELEMETRY_WINDOW_BACKGROUND", border = "TELEMETRY_WINDOW_BORDER", tabs = "TELEMETRY_WINDOW_TAB_BACKGROUND", covered = true },
  { name = "DROPLOG_WINDOW", label = "Drop log", window = "DROPLOG_WINDOW", background = "DROPLOG_WINDOW_BACKGROUND", border = "DROPLOG_WINDOW_BORDER", tabs = "DROPLOG_WINDOW_TAB_BACKGROUND" },
  { name = "GRAPH_WINDOW", label = "Metrics graph", window = "GRAPH_WINDOW", background = "GRAPH_WINDOW_BACKGROUND", border = "GRAPH_WINDOW_BORDER", tabs = "GRAPH_WINDOW_TAB_BACKGROUND" },
  { name = "QUESTLIST_WINDOW", label = "Quests", window = "QUESTLIST_WINDOW", background = "QUESTLIST_WINDOW_BACKGROUND", border = "QUESTLIST_WINDOW_BORDER", tabs = "QUESTLIST_WINDOW_TAB_BACKGROUND" },
  { name = "CHEEVO_TRACKER_WINDOW", label = "Achievement tracker", window = "CHEEVO_TRACKER_WINDOW", background = "CHEEVO_TRACKER_WINDOW_BACKGROUND", border = "CHEEVO_TRACKER_WINDOW_BORDER", tabs = "CHEEVO_TRACKER_WINDOW_TAB_BACKGROUND" },
  { name = "CHEEVO_PATHS_WINDOW", label = "Achievement paths", window = "CHEEVO_PATHS_WINDOW", background = "CHEEVO_PATHS_WINDOW_BACKGROUND", border = "CHEEVO_PATHS_WINDOW_BORDER", tabs = "CHEEVO_PATHS_WINDOW_TAB_BACKGROUND" },
  { name = "EMOTES_WINDOW", label = "Emotes", window = "EMOTES_WINDOW", background = "EMOTES_WINDOW_BACKGROUND", border = "EMOTES_WINDOW_BORDER", tabs = "EMOTES_WINDOW_TAB_BACKGROUND" },
  { name = "CHAT_WINDOW", label = "Public chat", window = "CHAT_WINDOW", background = "CHAT_WINDOW_BACKGROUND", border = "CHAT_WINDOW_BORDER", tabs = "CHAT_WINDOW_TAB_BACKGROUND" },
  { name = "CHAT_WINDOW_2", label = "Private chat", window = "CHAT_WINDOW_2", background = "CHAT_WINDOW_BACKGROUND_2", border = "CHAT_WINDOW_BORDER_2", tabs = "CHAT_WINDOW_TAB_BACKGROUND_2" },
  { name = "CHAT_WINDOW_3", label = "Friends chat", window = "CHAT_WINDOW_3", background = "CHAT_WINDOW_BACKGROUND_3", border = "CHAT_WINDOW_BORDER_3", tabs = "CHAT_WINDOW_TAB_BACKGROUND_3" },
  { name = "CHAT_WINDOW_4", label = "Clan chat", window = "CHAT_WINDOW_4", background = "CHAT_WINDOW_BACKGROUND_4", border = "CHAT_WINDOW_BORDER_4", tabs = "CHAT_WINDOW_TAB_BACKGROUND_4" },
  { name = "CHAT_WINDOW_5", label = "Guest clan chat", window = "CHAT_WINDOW_5", background = "CHAT_WINDOW_BACKGROUND_5", border = "CHAT_WINDOW_BORDER_5", tabs = "CHAT_WINDOW_TAB_BACKGROUND_5" },
  { name = "CHAT_WINDOW_6", label = "Trade and assistance chat", window = "CHAT_WINDOW_6", background = "CHAT_WINDOW_BACKGROUND_6", border = "CHAT_WINDOW_BORDER_6", tabs = "CHAT_WINDOW_TAB_BACKGROUND_6" },
  { name = "CHAT_WINDOW_8", label = "Group chat", window = "CHAT_WINDOW_8", background = "CHAT_WINDOW_BACKGROUND_8", border = "CHAT_WINDOW_BORDER_8", tabs = "CHAT_WINDOW_TAB_BACKGROUND_8" },
  { name = "CHAT_WINDOW_GROUP_IRONMAN", label = "Group ironman chat", window = "CHAT_WINDOW_GROUP_IRONMAN", background = "CHAT_WINDOW_BACKGROUND_GROUP_IRONMAN", border = "CHAT_WINDOW_BORDER_GROUP_IRONMAN", tabs = "CHAT_WINDOW_TAB_BACKGROUND_GROUP_IRONMAN" },
  { name = "FRIENDS_LIST_WINDOW", label = "Friends list", window = "FRIENDS_LIST_WINDOW", background = "FRIENDS_LIST_WINDOW_BACKGROUND", border = "FRIENDS_LIST_WINDOW_BORDER", tabs = "FRIENDS_LIST_WINDOW_TAB_BACKGROUND" },
  { name = "CLAN_LIST_WINDOW", label = "Clan chat list", window = "CLAN_LIST_WINDOW", background = "CLAN_LIST_WINDOW_BACKGROUND", border = "CLAN_LIST_WINDOW_BORDER", tabs = "CLAN_LIST_WINDOW_TAB_BACKGROUND" },
  { name = "GROUP_LIST_WINDOW", label = "Group list", window = "GROUP_LIST_WINDOW", background = "GROUP_LIST_WINDOW_BACKGROUND", border = "GROUP_LIST_WINDOW_BORDER", tabs = "GROUP_LIST_WINDOW_TAB_BACKGROUND", held = true },
  { name = "GROUP_IRONMAN_LIST_WINDOW", label = "Group ironman list", window = "GROUP_IRONMAN_LIST_WINDOW", background = "GROUP_IRONMAN_LIST_WINDOW_BACKGROUND", border = "GROUP_IRONMAN_LIST_WINDOW_BORDER", tabs = "GROUP_IRONMAN_LIST_WINDOW_TAB_BACKGROUND" },
  { name = "NOTES_WINDOW", label = "Notes", window = "NOTES_WINDOW", background = "NOTES_WINDOW_BACKGROUND", border = "NOTES_WINDOW_BORDER", tabs = "NOTES_WINDOW_TAB_BACKGROUND" },
  { name = "COMBAT_MODE_WINDOW", label = "Combat options", window = "COMBAT_MODE_WINDOW", background = "COMBAT_MODE_WINDOW_BACKGROUND", border = "COMBAT_MODE_WINDOW_BORDER", tabs = "COMBAT_MODE_WINDOW_TAB_BACKGROUND" },
  { name = "ACCOUNT_SUMMARY_WINDOW", label = "Account summary", window = "ACCOUNT_SUMMARY_WINDOW", background = "ACCOUNT_SUMMARY_WINDOW_BACKGROUND", border = "ACCOUNT_SUMMARY_WINDOW_BORDER", tabs = "ACCOUNT_SUMMARY_WINDOW_TAB_BACKGROUND" },
  { name = "FRIENDSCHAT_WINDOW", label = "Friends chat list", window = "FRIENDSCHAT_WINDOW", background = "FRIENDSCHAT_WINDOW_BACKGROUND", border = "FRIENDSCHAT_WINDOW_BORDER", tabs = "FRIENDSCHAT_WINDOW_TAB_BACKGROUND" },
  { name = "PLUGIN_CONTENT_WINDOW", label = "Plugin content", window = "PLUGIN_CONTENT_WINDOW", background = "PLUGIN_CONTENT_WINDOW_BACKGROUND", border = "PLUGIN_CONTENT_WINDOW_BORDER", tabs = "PLUGIN_CONTENT_WINDOW_TAB_BACKGROUND" },
  { name = "COMBAT_MODE_ICON_WINDOW", label = "Combat mode icon", window = "COMBAT_MODE_ICON_WINDOW", background = "COMBAT_MODE_ICON_WINDOW_BACKGROUND", border = "COMBAT_MODE_ICON_WINDOW_BORDER" },
  { name = "INV_DRAG_OPTIONS_WINDOW", label = "Backpack drag options", window = "INV_DRAG_OPTIONS_WINDOW", background = "INV_DRAG_OPTIONS_WINDOW_BACKGROUND", border = "INV_DRAG_OPTIONS_WINDOW_BORDER" },
  { name = "EXTRA_ACTION_BUTTON_WINDOW", label = "Extra action button", window = "EXTRA_ACTION_BUTTON_WINDOW", background = "EXTRA_ACTION_BUTTON_WINDOW_BACKGROUND", border = "EXTRA_ACTION_BUTTON_WINDOW_BORDER" },
  { name = "DG_MAP_WINDOW", label = "Dungeoneering map", window = "DG_MAP_WINDOW", background = "DG_MAP_WINDOW_BACKGROUND", border = "DG_MAP_WINDOW_BORDER" },
  { name = "COM_TARGET_WINDOW", label = "Target", window = "COM_TARGET_WINDOW", background = "COM_TARGET_WINDOW_BACKGROUND", border = "COM_TARGET_WINDOW_BORDER" },
  { name = "XP_TRACKER_WINDOW", label = "XP tracker", window = "XP_TRACKER_WINDOW", background = "XP_TRACKER_WINDOW_BACKGROUND", border = "XP_TRACKER_WINDOW_BORDER" },
  { name = "LOOT_WINDOW", label = "Loot", window = "LOOT_WINDOW", background = "LOOT_WINDOW_BACKGROUND", border = "LOOT_WINDOW_BORDER" },
  { name = "DEBUFFS_WINDOW", label = "Debuffs", window = "DEBUFFS_WINDOW", background = "DEBUFFS_WINDOW_BACKGROUND", border = "DEBUFFS_WINDOW_BORDER" },
  { name = "COMBAT_STATUS_WINDOW", label = "Combat status", window = "COMBAT_STATUS_WINDOW", background = "COMBAT_STATUS_WINDOW_BACKGROUND", border = "COMBAT_STATUS_WINDOW_BORDER" },
  { name = "GRAVE_STATUS_WINDOW", label = "Grave status", of = "GRAVESTONE_TIMER", window = "BESPOKE_WINDOW", background = "BESPOKE_WINDOW_BACKGROUND", border = "BESPOKE_WINDOW_BORDER" },
  { name = "MAKEX_PROGRESS_WINDOW", label = "Crafting progress", window = "MAKEX_PROGRESS_WINDOW", background = "MAKEX_PROGRESS_WINDOW_BACKGROUND", border = "MAKEX_PROGRESS_WINDOW_BORDER" },
  { name = "TASK_COMPLETE_WINDOW", label = "Task complete", window = "TASK_COMPLETE_WINDOW", background = "TASK_COMPLETE_WINDOW_BACKGROUND", border = "TASK_COMPLETE_WINDOW_BORDER" },
  { name = "STATUSICONS_WINDOW", label = "Status icons", window = "STATUSICONS_WINDOW", background = "STATUSICONS_WINDOW_BACKGROUND", border = "STATUSICONS_WINDOW_BORDER" },
  { name = "HUD_WINDOW", label = "HUD", window = "HUD_WINDOW", background = "HUD_WINDOW_BACKGROUND", border = "HUD_WINDOW_BORDER" },
  { name = "SPLITPM_WINDOW", label = "Private messages", window = "SPLITPM_WINDOW", background = "SPLITPM_WINDOW_BACKGROUND", border = "SPLITPM_WINDOW_BORDER" },
  { name = "INSTANCE_TIMER_WINDOW", label = "Instance timer", of = "INSTANCE_TIMER", window = "CONTAINER_LAYER", background = "BESPOKE_WINDOW_BACKGROUND", border = "BESPOKE_WINDOW_BORDER" },
  { name = "BOSS_TIMER_WINDOW", label = "Boss timer", of = "TIMED_KILL", window = "CONTAINER_LAYER", background = "BESPOKE_WINDOW_BACKGROUND", border = "BESPOKE_WINDOW_BORDER" },
  { name = "CALENDAR_WINDOW", label = "Calendar", window = "CALENDAR_WINDOW", background = "CALENDAR_WINDOW_BACKGROUND", border = "CALENDAR_WINDOW_BORDER" },
  { name = "CLOCK_WINDOW", label = "Clock", window = "CLOCK_WINDOW", background = "CLOCK_WINDOW_BACKGROUND", border = "CLOCK_WINDOW_BORDER" },
  { name = "XP_POPUP_WINDOW", label = "XP popup", window = "XP_POPUP_WINDOW", background = "XP_POPUP_WINDOW_BACKGROUND", border = "XP_POPUP_WINDOW_BORDER" },
  { name = "SLAYER_COUNTER_WINDOW", label = "Slayer counter", of = "SLAYER_COUNT", window = "SLAYER_WINDOW", background = "SLAYER_WINDOW_BACKGROUND", border = "SLAYER_WINDOW_BORDER" },
  { name = "INFOBOX_PLAYER", label = "Player info", window = "INFOBOX_PLAYER", background = "INFOBOX_PLAYER_BACKGROUND", border = "INFOBOX_PLAYER_BORDER" },
  { name = "CHANNEL_BAR_WINDOW", label = "Channel bar", window = "CHANNEL_BAR_WINDOW", background = "CHANNEL_BAR_WINDOW_BACKGROUND", border = "CHANNEL_BAR_WINDOW_BORDER" },
  { name = "ACTIVITY_PROGRESS_BAR_WINDOW", label = "Activity progress bar", window = "ACTIVITY_PROGRESS_BAR", background = "ACTIVITY_PROGRESS_BAR_WINDOW_BACKGROUND", border = "ACTIVITY_PROGRESS_BAR_WINDOW_BORDER" },
  { name = "PLAYER_INSPECT_WINDOW", label = "Player inspect", window = "PLAYER_INSPECT_WINDOW", background = "PLAYER_INSPECT_WINDOW_BACKGROUND", border = "PLAYER_INSPECT_WINDOW_BORDER" },
  { name = "LOOT_INVENTORY_WINDOW", label = "Loot inventory", window = "LOOT_INVENTORY_WINDOW", background = "LOOT_INVENTORY_WINDOW_BACKGROUND", border = "LOOT_INVENTORY_WINDOW_BORDER" },
  { name = "PARENT_WINDOW", label = "Settings and menus", window = "PARENT_WINDOW_LAYER", background = "PARENT_WINDOW_BACKGROUND", border = "PARENT_WINDOW_BORDER", tabs = "PARENT_WINDOW_TAB_BACKGROUND", menu = true },
  { name = "PARENT_RESIZEABLE_WINDOW", label = "Resizable menus", window = "PARENT_RESIZEABLE_WINDOW_LAYER", background = "PARENT_RESIZEABLE_WINDOW_BACKGROUND", border = "PARENT_RESIZEABLE_WINDOW_BORDER", tabs = "PARENT_RESIZEABLE_WINDOW_TAB_BACKGROUND", menu = true },
  { name = "GROUP_INVITE_WINDOW", label = "Group invite", of = "GROUP_INVITE", window = "BESPOKE_WINDOW", background = "BESPOKE_WINDOW_BACKGROUND", border = "BESPOKE_WINDOW_BORDER" },
  { name = "FULLMODAL_WINDOW", label = "Full modal", window = "FULLMODAL_WINDOW", background = "FULLMODAL_WINDOW_BACKGROUND", border = "FULLMODAL_WINDOW_BORDER" },
  { name = "MOVEABLE_MODAL_OVERLAY", label = "Movable modal", window = "MOVEABLE_MODAL_OVERLAY", background = "MOVEABLE_MODAL_OVERLAY_BACKGROUND", border = "MOVEABLE_MODAL_OVERLAY_BORDER" },
  { name = "MODAL_WINDOW", label = "Modal", window = "MODAL_WINDOW", background = "MODAL_WINDOW_BACKGROUND", border = "MODAL_WINDOW_BORDER" },
  { name = "SIDE_MODAL_WINDOW", label = "Side modal", window = "SIDE_MODAL_WINDOW", background = "SIDE_MODAL_WINDOW_BACKGROUND", border = "SIDE_MODAL_WINDOW_BORDER" },
  { name = "MES_WINDOW", label = "Messages", window = "MES_WINDOW", background = "MES_WINDOW_BACKGROUND", border = "MES_WINDOW_BORDER" },
  { name = "ESCAPE_MENU", label = "Escape menu", of = "ESCAPE_MENU", window = "ROOT", background = "BACKGROUND_LAYER", border = "BORDER_LAYER" },
}

local PARTS = { "window", "background", "border", "tabs", "tabRow" }

-- Each frame with its parts as combined ids, without a frame whose part the client lacks.
local resolved = {}
for _, frame in ipairs(frames) do
  local complete = true
  frame.tabRow = frame.tabs and frame.tabs:gsub("_TAB_BACKGROUND", "_TABS") or nil
  for _, part in ipairs(PARTS) do
    if frame[part] ~= nil then
      frame[part] = id.Component[(frame.of or "TOPLEVEL_V2") .. "__" .. frame[part]]
      complete = complete and frame[part] ~= nil
    end
  end
  if complete then
    resolved[#resolved + 1] = frame
  end
end
return resolved
