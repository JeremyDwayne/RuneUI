-- The abilities whose running buff shows on the game's buff bar under a sprite other than the ability's own icon, by
-- cooldown key. Every other ability's buff is found under its icon. Pure data.
local buffmatch = {}

local BY_KEY = {
  -- Sunshine's buff shows as Solar Charge, as confirmed in the game.
  MAGIC_SUNSHINE = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE,
  -- The Bow of the Last Guardian's special, whose tile shows the bow.
  WEAPON_BALANCE_BY_FORCE = id.Sprite.BUFF_ICON_BALANCE_BY_FORCE,
}

-- The buff bar sprite the ability with cooldown key and icon shows its running buff under, or nil.
function buffmatch.sprite(key, icon)
  return BY_KEY[key] or icon
end

return buffmatch
