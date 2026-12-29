require("spec/support/fake_ui")
local util = require("src/lib/util")

describe("util.flat", function()
  it("opens out the lists in a list, and loses nothing after a nil, a false or an empty one", function()
    local function row(name)
      return { name = name }
    end
    local hidden = nil
    local flat = util.flat({ row("a"), hidden, { row("b"), false, { hidden, row("c") } }, {}, false, row("d") })
    local names = {}
    for i, each in ipairs(flat) do
      names[i] = each.name
    end
    assert.are.same({ "a", "b", "c", "d" }, names)
  end)
end)

describe("util.hash", function()
  it("gives a name the number that saved settings hold for it", function()
    assert.are.equal(11042676, util.hash("MAGIC_ICE_RUSH"))
  end)
end)
