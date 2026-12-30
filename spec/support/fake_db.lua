-- value as the client's save gives it back: each number a float of 32 bits, so a whole one past 2^24 loses its last
-- digits.
local function kept(value)
  if type(value) == "number" then
    return (string.unpack("f", string.pack("f", value)))
  elseif type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = kept(v)
  end
  return out
end

-- Returns a stand-in for the client's PersistentDB, for specs of what src/game/savedata saves through it.
return function()
  local saved = {}
  local db = {}
  function db.SetStructuredData(_, key, value)
    saved[key] = kept(value)
    return true
  end
  function db.GetStructuredData(_, key)
    return kept(saved[key])
  end
  function db.Delete(_, key)
    saved[key] = nil
  end
  return db
end
