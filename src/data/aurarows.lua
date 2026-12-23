-- The rows of buffs and debuffs on the HUD, one entry each, from the back of the HUD to the front. Pure data.
--
-- - name is the row's element, which keys its saved place, icon size and labels, and label what edit mode calls it.
-- - module is the src/data/modules module it shows under, tracks whose list fills it, "buffs", "player" or "target",
--   and kind what a tooltip calls its icons.
-- - align is the end the icons gather at, icon their size to start with and timeRole the text role of a timer bar's
--   time.
-- - debuff marks a row of debuffs, whose icons start in an orange border. kept marks the buffs to keep up, whose icons
--   say when one is missing or running out.
-- stylua: ignore
return {
  { name = "targetDebuffs", label = "Target debuffs", module = "targetDebuffs", tracks = "target",
    kind = "Debuff on target", align = "right", icon = 30, timeRole = "small", debuff = true },
  { name = "playerDebuffs", label = "Player debuffs", module = "playerDebuffs", tracks = "player",
    kind = "Debuff on you", align = "left", icon = 30, timeRole = "small", debuff = true },
  { name = "upkeepBuffs", label = "Upkeep buffs", module = "buffRows", tracks = "buffs",
    kind = "Buff", align = "left", icon = 30, timeRole = "small", kept = true },
  { name = "combatBuffs", label = "Combat buffs", module = "buffRows", tracks = "buffs",
    kind = "Buff", align = "centre", icon = 40, timeRole = "body" },
}
