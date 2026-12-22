local interfaces = require("src/game/interfaces")
local metricsrows = require("src/game/metricsrows")

-- The Metrics window as the client builds it, with the combat row under its draw layer: a strip across the row, an
-- icon, a label and a strip the game draws see-through itself. rebuild() replaces them with new ones. Counts lookups
-- and writes.
local function loadMetrics()
  local stub = { lookups = 0, writes = 0, content = { visibleGlobal = true } }
  local function child(dynamic, fields)
    fields.categoryID, fields.dynamicID = 0, dynamic
    return setmetatable({}, {
      __index = fields,
      __newindex = function(_, key, value)
        stub.writes = stub.writes + 1
        fields[key] = value
      end,
    })
  end
  function stub.rebuild()
    stub.children = {
      child(0, { width = 200, alpha = 1 }),
      child(1, { width = 24, alpha = 1, spriteID = 5 }),
      child(2, { width = 80, alpha = 1, content = "Damage" }),
      child(3, { width = 200, alpha = 0.7 }),
    }
  end
  stub.rebuild()
  local layer = {
    IterateDynamicComponents = function(_, fn)
      for _, c in ipairs(stub.children) do
        fn(c)
      end
    end,
  }
  _G.ui = {
    Interfaces = {
      GetComponent = function(_, interfaceID, staticID, category, dynamic)
        stub.lookups = stub.lookups + 1
        assert(interfaceID == interfaces.METRICS)
        if staticID == interfaces.METRICS_CONTENT then
          return stub.content
        elseif staticID == interfaces.METRICS_COMBAT then
          return category and stub.children[dynamic + 1] or layer
        end
      end,
    },
  }
  function stub.alphas()
    local out = {}
    for i, c in ipairs(stub.children) do
      out[i] = c.alpha
    end
    return out
  end
  return stub
end

describe("metricsrows", function()
  it("fades the opaque strips alone, follows a new alpha and puts them back at 1, then reads nothing", function()
    local stub = loadMetrics()
    metricsrows.apply(0.4)
    assert.are.same({ 0.4, 1, 1, 0.7 }, stub.alphas())
    metricsrows.apply(0.2)
    assert.are.same({ 0.2, 1, 1, 0.7 }, stub.alphas())
    -- At 0 a strip still reads otherwise than one the game hides itself.
    stub.children[4].alpha = 0
    metricsrows.apply(0)
    assert.are.same({ 0.01, 1, 1, 0 }, stub.alphas())
    metricsrows.apply(1)
    assert.are.same({ 1, 1, 1, 0 }, stub.alphas())
    stub.lookups, stub.writes = 0, 0
    metricsrows.apply(1)
    assert.are.same({ 0, 0 }, { stub.lookups, stub.writes })
  end)

  it("fades strips the game rebuilt on the next tick, and on a tick without any writes nothing", function()
    local stub = loadMetrics()
    metricsrows.apply(0.4)
    stub.writes, stub.lookups = 0, 0
    metricsrows.apply(0.4)
    assert.are.same({ 0, 2 }, { stub.writes, stub.lookups })
    stub.rebuild()
    metricsrows.apply(0.4)
    assert.are.same({ 0.4, 1, 1, 0.7 }, stub.alphas())
    metricsrows.apply(1)
  end)

  it("finds strips the game adds later while the window is open", function()
    local stub = loadMetrics()
    local rows = stub.children
    stub.children = {}
    metricsrows.apply(0.4)
    stub.children = rows
    for _ = 1, 8 do
      metricsrows.apply(0.4)
    end
    assert.are.equal(0.4, rows[1].alpha)
    metricsrows.apply(1)
  end)
end)
