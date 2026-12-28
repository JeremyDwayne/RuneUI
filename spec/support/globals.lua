-- Client globals every module may use at load, set before each spec file: clamp, which returns a float as the
-- client's does, lerp, and id and var holding the names in spec/support/names.lua, which tools/names.lua generates.
-- Its id tables give -1 for a name they lack, as the client's do.
local names = require("spec/support/names")

_G.clamp = function(value, low, high)
  return math.max(low, math.min(high, value)) + 0.0
end

_G.lerp = function(from, to, share)
  return from + (to - from) * share
end

local lacks = {
  __index = function()
    return -1
  end,
}
_G.id = {}
for kind, ids in pairs(names.id) do
  setmetatable(ids, lacks)
  _G.id[kind] = setmetatable({}, { __index = ids })
end

_G.var = { VarPlayer = {} }
for name, varbit in pairs(names.varbits) do
  _G.var.VarPlayer[name] = { configName = name, baseVar = { configName = varbit.base }, varBitMask = varbit.mask }
end
