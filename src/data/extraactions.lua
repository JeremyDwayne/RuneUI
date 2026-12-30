-- What the game's extra action button does in the fights whose button cools down or gives a buff. Pure.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

local extraactions = {}

-- The cooldown in server ticks of each button, by the pictures the game draws it with: at rest, and under the cursor.
-- Inanna's Howl is left out, as it has a different cooldown in each of its two fights and one picture for both.
extraactions.COOLDOWNS = {}

for _, button in ipairs({
  -- Vorkath's ballista and the Gate of Elidinis's have one picture for both.
  { 50, id.Sprite.QUEST_FORT_ZEMO_COMPANION_POWERUP_ASTER_WILDFIRE },
  { 100, id.Sprite.EXTRA_ACTION_BUTTON_ELIDINIS },
  { 50, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_JAS_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_JAS_HOVER },
  { 200, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_NEX_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_NEX_HOVER },
  { 100, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_ZILYANA_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_ZILYANA_HOVER },
  { 100, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_KREE_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_KREE_HOVER },
  { 250, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_KRIL_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_KRIL_HOVER },
  { 300, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_HELWYR_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_HELWYR_HOVER },
  { 200, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_GORVEK_ACTIVE, id.Sprite.ELDER_DUNGEON_BUTTON_ACTION_GORVEK_HOVER },
}) do
  for _, sprite in ipairs(ids.list(button[2], button[3])) do
    extraactions.COOLDOWNS[sprite] = button[1]
  end
end

-- The buffs that using a button gives, by their icons: Warp Time at Kerapac, Light of Saradomin and Swiftness of the
-- Aviansie.
extraactions.BUFFS = ids.list(
  id.Sprite.ELDER_DUNGEON_ICON_BUFF_ACTION_JAS,
  id.Sprite.ELDER_DUNGEON_ICON_BUFF_ACTION_ZILYANA,
  id.Sprite.ELDER_DUNGEON_ICON_BUFF_ACTION_KREE
)

return extraactions
