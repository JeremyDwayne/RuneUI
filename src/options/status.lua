-- Whether the part of the HUD a page shows is on the screen now, and why not, for the corner of its preview. A part
-- says so by enable, its own tick, waits(state), why it does not show in a src/options/context state or nil, and fades,
-- true when it follows the Out of combat setting, or the function in place of src/settings/autohide's state. Pure.
local autohide = require("src/settings/autohide")

local status = {}

-- Whether part, a part of page, is turned off, or its whole page is.
function status.off(page, part)
  return page.switch ~= nil and not page.switch.get() or part.enable ~= nil and not part.enable.get()
end

-- The words for part, or for its icon called icon when given. ctx is a src/options/context. A part that says nothing
-- about when it shows has none.
function status.of(ctx, page, part, icon)
  if part.waits == nil then
    return ""
  elseif page.switch ~= nil and not page.switch.get() then
    return "Hidden: " .. page.label .. " is off"
  elseif status.off(page, part) then
    return "Hidden: turned off"
  end
  local state = ctx.state()
  local reason = part.waits(state) or icon ~= nil and part.icons.waits(icon, state)
  if reason then
    return "Hidden: " .. reason
  end
  if part.fades then
    local fade = part.fades == true and autohide.state or part.fades
    local hidden, level = fade(ctx.saved.appearance(), state.inCombat and 1 or 0, state.hasTarget, false)
    if hidden then
      return "Hidden: out of combat"
    elseif level < 1 then
      return "Faded: out of combat"
    end
  end
  return "Showing"
end

return status
