-- Out of combat hiding: how the HUD, and the damage meter by its own setting, show from Global settings' Out of
-- combat settings, whether the player is in combat or has a target, and whether the options window or edit mode
-- is open. main.lua asks on each server tick and applies the result through draw.hideHud and draw.fade. Pure.
local autohide = {}

-- The HUD out of combat: at full, faded to the saved opacity, or hidden.
autohide.MODES = {
  { id = "show", label = "Show" },
  { id = "fade", label = "Fade" },
  { id = "hide", label = "Hide" },
}

-- Whether being in combat matters for appearance, so main.lua reads it only then.
function autohide.reads(appearance)
  return appearance.outOfCombat ~= "show"
end

-- Returns whether the HUD hides and the opacity it draws at, from 0 to 1. inCombat is nil when unread, which counts
-- as in combat. With showWithTarget on, having a target shows it at full, and the options
-- window or edit mode, configuring, always does.
function autohide.state(appearance, inCombat, hasTarget, configuring)
  local mode = appearance.outOfCombat
  if mode == "show" or configuring or inCombat ~= false or (hasTarget and appearance.showWithTarget) then
    return false, 1
  end
  if mode == "hide" then
    return true, 1
  end
  return false, appearance.outOfCombatOpacity / 100
end

-- The same for the damage meter, which takes its own meterOutOfCombat and meterOpacity whenever autohide.state
-- hides or fades the HUD, and shows at full otherwise.
function autohide.meter(appearance, inCombat, hasTarget, configuring)
  local hidden, level = autohide.state(appearance, inCombat, hasTarget, configuring)
  local mode = appearance.meterOutOfCombat
  if mode == "show" or not (hidden or level < 1) then
    return false, 1
  end
  if mode == "hide" then
    return true, 1
  end
  return false, appearance.meterOpacity / 100
end

return autohide
