-- The four necromancy spirits, each with its conjure's and command's cooldown keys and its buff's icon, and the icon
-- of the ability that conjures them all, which RuneUI's one tracker for the four shows under. Pure data.
local id = require("src/data/gameids")

local spirits = {
  ARMY = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_CONJURE_GROUP,
  LIST = {
    {
      conjure = "NECROMANCY_CONJURE_SKELETON_WARRIOR",
      command = "NECROMANCY_COMMAND_SKELETON_WARRIOR",
      buff = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_SKELETON_WARRIOR,
    },
    {
      conjure = "NECROMANCY_CONJURE_PUTRID_ZOMBIE",
      command = "NECROMANCY_COMMAND_PUTRID_ZOMBIE",
      buff = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_PUTRID_ZOMBIE,
    },
    {
      conjure = "NECROMANCY_CONJURE_VENGEFUL_GHOST",
      command = "NECROMANCY_COMMAND_VENGEFUL_GHOST",
      buff = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_VENGEFUL_GHOST,
    },
    {
      conjure = "NECROMANCY_CONJURE_PHANTOM_GUARDIAN",
      command = "NECROMANCY_COMMAND_PHANTOM_GUARDIAN",
      buff = id.Sprite.BUFF_ICON_NECROMANCY_SPIRIT_PHANTOM_GUARDIAN,
    },
  },
  -- Whether an icon is a spirit's buff's.
  IS_BUFF = {},
}
for _, spirit in ipairs(spirits.LIST) do
  -- The client may lack a sprite's name.
  if spirit.buff ~= nil then
    spirits.IS_BUFF[spirit.buff] = true
  end
end

return spirits
