-- value as the store keeps it, a copy a later change to value does not reach.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = copy(v)
  end
  return out
end

-- An in-memory stand-in for src/game/adapter's PersistentDB store that counts writes. fakeStore(data) starts from
-- data, { [key] = saved table }, and exposes it as store.data.
return function(data)
  local store = { data = data or {}, writes = 0 }
  function store.get(key)
    return store.data[key]
  end
  function store.set(key, value)
    store.writes = store.writes + 1
    store.data[key] = copy(value)
  end
  function store.delete(key)
    store.data[key] = nil
  end
  return store
end
