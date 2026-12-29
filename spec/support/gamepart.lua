-- Components of the game's own windows for a fake client, which report what hides them as the real ones do: what the
-- game hides reads `hidden` false, as that tells only what a plugin hid, and `visibleGlobal` false. What it closes goes
-- on reading as shown, with no `parent`.
local gamepart = { writes = 0 }

-- What holds the game's open interfaces.
local FRAME = { interfaceID = id.Interface.TOPLEVEL_V2 }

-- A component with fields under parent, nil for the topmost of its interface, at x, y and a share of the parent's width
-- across. byGame(hide) hides or shows it as the game does, and close() closes the interface it is the topmost of. A
-- field written or a move adds to gamepart.writes.
function gamepart.create(fields, parent, x, y, share)
  local gone, holder = false, parent or FRAME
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
  function fields.close()
    holder = nil
  end
  return setmetatable({}, {
    __index = function(_, key)
      if key == "visibleGlobal" then
        return not gone and not fields.hidden and (parent == nil or parent.visibleGlobal)
      elseif key == "parent" then
        return holder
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
