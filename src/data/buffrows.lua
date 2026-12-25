-- The built-in rows of buffs and debuffs, which the options call bars, one entry each, from the back of the HUD to the
-- front. Pure data.
--
-- - name is the row's element and src/data/modules switch, which also keys its saved place, icon size and labels, and
--   label what the settings and edit mode call it.
-- - tracks is whose list fills it, "buffs", "player" or "target", and kind what a tooltip calls its icons.
-- - align is the end the icons gather at, icon their size to start with and timeRole the text role of a timer bar's
--   time.
-- - debuff marks a row of debuffs, whose icons start in an orange border. kept marks the buffs to keep up, whose icons
--   say when one is missing or running out.
-- stylua: ignore
return {
  { name = "targetDebuffs", label = "Target debuffs", tracks = "target",
    kind = "Debuff on target", align = "right", icon = 30, timeRole = "small", debuff = true },
  { name = "playerDebuffs", label = "Player debuffs", tracks = "player",
    kind = "Debuff on you", align = "left", icon = 30, timeRole = "small", debuff = true },
  { name = "upkeepBuffs", label = "Upkeep buffs", tracks = "buffs",
    kind = "Buff", align = "left", icon = 30, timeRole = "small", kept = true },
  { name = "combatBuffs", label = "Combat buffs", tracks = "buffs",
    kind = "Buff", align = "centre", icon = 40, timeRole = "body" },
}
