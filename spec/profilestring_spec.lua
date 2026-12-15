local profilestring = require("src/profilestring")

describe("profilestring", function()
  it("round-trips a profile's name and nested tables of strings, numbers and booleans", function()
    local data = {
      layout = { player = { x = -427, y = 10, anchorX = 0.5 } },
      cooldownGroups = { groups = { rotation = { keys = { "A", "B" }, shared = true } } },
      trackedTarget = { ["21239"] = "seen" },
      appearance = { font = 'say "hi" \\ <col=ff0000>', nameplates = false },
    }
    local text = profilestring.write("Bossing", data)
    assert.are.equal("RuneUI:1:", text:sub(1, 9))
    local name, read = profilestring.read("  " .. text .. "\n")
    assert.are.equal("Bossing", name)
    assert.are.same(data, read)
  end)

  it("writes whole floats as integers", function()
    local _, read = profilestring.read(profilestring.write("P", { layout = { x = 34171.0 } }))
    assert.are.equal("integer", math.type(read.layout.x))
  end)

  it("rejects a wrong tag, a cut string, a newer format, deep nesting, huge numbers and an oversize string", function()
    local text = profilestring.write("P", { layout = { x = 1 } })
    assert.are.same({ nil, "unreadable" }, { profilestring.read("hello") })
    assert.are.same({ nil, "unreadable" }, { profilestring.read(text:sub(1, -3)) })
    assert.are.same({ nil, "newer" }, { profilestring.read("RuneUI:2:{}") })
    local deep = string.rep("{", 40) .. string.rep("}", 40)
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:1:{"name":"P","data":' .. deep .. "}") })
    for _, number in ipairs({ "1e999", "-1e999", "1e300" }) do
      local huge = 'RuneUI:1:{"name":"P","data":{"layout":{"x":' .. number .. "}}}"
      assert.are.same({ nil, "unreadable" }, { profilestring.read(huge) })
    end
    local long = 'RuneUI:1:{"name":"' .. string.rep("a", profilestring.MAX) .. '","data":{}}'
    assert.are.same({ nil, "unreadable" }, { profilestring.read(long) })
  end)
end)
