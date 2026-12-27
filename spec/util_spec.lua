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

describe("util.title", function()
  it("cuts a name between letters, never inside one of several bytes", function()
    assert.are.same(
      { "ét", "été", "été" },
      { util.title("été", 4), util.title("été", 5), util.title("été ok", 6) }
    )
    assert.is_nil(util.title("é", 1))
    -- Bytes that are no text at all.
    assert.is_nil(util.title(("\x80"):rep(40), 24))
  end)
end)
