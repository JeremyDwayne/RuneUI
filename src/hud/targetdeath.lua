-- Takes the name off the player's target as it dies, while its body still falls. The game says of no NPC whether it is
-- alive, and gives the lifepoints of the target alone, so this goes by the target having none left.
local adapter = require("src/game/adapter")

local targetdeath = {}

-- names is src/hud/nameplates, and inCombat() is whether the player is in a fight, nil while unread. Returns a function
-- to run with src/track/frames' target model on each server tick's redraw.
function targetdeath.create(names, inCombat)
  -- The id of the target on the last tick, while it had lifepoints. One at 0 when the player turned to it may live.
  local alive = nil

  -- Whether a target that has just gone had died: the player stays in the fight for some ticks after a kill, and leaves
  -- it on the same tick on dropping a target.
  local function killed()
    return adapter.targetPercent() == 0 and inCombat() == true
  end

  return function(target)
    local before = alive
    if target.hidden then
      alive = nil
      if before ~= nil and killed() then
        names.setDying(true, adapter.bossName())
      end
    elseif target.lifepoints ~= nil then
      local dying = target.lifepoints == 0
      alive = not dying and target.id or nil
      if before == target.id then
        names.setDying(dying, dying and adapter.bossName() or nil)
      end
    end
  end
end

return targetdeath
