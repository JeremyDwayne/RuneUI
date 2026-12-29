-- Components of the game's own windows for a fake client, which report what hides them as the real ones do: what the
-- game hides reads `hidden` false, as that tells only what a plugin hid, and `visibleGlobal` false.
local gamepart = { writes = 0 }

-- A component with fields under parent, nil for none, at x, y and a share of the parent's width across. byGame(hide)
-- hides or shows it as the game does. A field written or a move adds to gamepart.writes.
function gamepart.create(fields, parent, x, y, share)
  local gone = false
  fields.hidden = false
  fields.position = { x = x or 0, y = y or 0, xParentPc = share or 0, yParentPc = 0, xSelfPc = 0, ySelfPc = 0 }
  function fields.SetPos(_, ...)
    gamepart.writes = gamepart.writes + 1
    for i, field in ipairs({ "x", "y", "xParentPc", "yParentPc", "xSelfPc", "ySelfPc" }) do
      fields.position[field] = select(i, ...) or 0
    end
  end
  function fields.byGame(hide)
    gone = hide
  end
  return setmetatable({}, {
    __index = function(_, key)
      if key == "visibleGlobal" then
        return not gone and not fields.hidden and (parent == nil or parent.visibleGlobal)
      end
      return fields[key]
    end,
    __newindex = function(_, key, value)
      gamepart.writes = gamepart.writes + 1
      fields[key] = value
    end,
  })
end

return gamepart
