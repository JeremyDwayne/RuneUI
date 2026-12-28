-- The client's id tables, read as id.Sprite.<NAME>, id.Component.<NAME> and so on. The client gives -1 for a name it
-- lacks, such as after a game update renames one, which would pass for an id. Here such a name reads nil, as it does on
-- the config and var tables. Every module takes id from here.

-- The client's table of one kind of id.
local function kindOf(kind)
  return setmetatable({}, {
    __index = function(_, name)
      local value = id[kind][name]
      if value ~= -1 then
        return value
      end
    end,
  })
end

return setmetatable({}, {
  __index = function(gameids, kind)
    gameids[kind] = kindOf(kind)
    return gameids[kind]
  end,
})
