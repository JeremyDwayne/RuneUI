local grows = require("src/lib/grows")

describe("lib grows", function()
  it("offers a line its two ways to stack, after Off", function()
    local function ids(line)
      local out = {}
      for i, choice in ipairs(grows.wraps(line)) do
        out[i] = choice.id
      end
      return table.concat(out, " ")
    end
    assert.are.same({ "off down up", "off right left" }, { ids("right"), ids("middle") })
  end)

  it("keeps how lines stack as they turn, or takes the first way the new ones can", function()
    assert.are.same(
      { "left", "leftup", "downright", "middleleft" },
      { grows.with("left", "off"), grows.with("left", "up"), grows.with("down", "up"), grows.with("middle", "left") }
    )
    for _, way in ipairs(grows.ALL) do
      assert.are.equal(way.id, grows.with(way.line, way.wrap))
    end
  end)
end)
