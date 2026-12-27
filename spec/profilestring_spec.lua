local profilestring = require("src/settings/profilestring")

describe("profilestring", function()
  it("round-trips a profile's name and nested tables of strings, numbers and booleans", function()
    local data = {
      layout = { player = { x = -427, y = 10, anchorX = 0.5 } },
      cooldownGroups = { groups = { rotation = { keys = { "A", "B" }, shared = true } } },
      trackedTarget = { ["21239"] = "seen" },
      appearance = { font = 'say "hi" \\ <col=ff0000> ~~ ~AAA', nameplates = false },
    }
    local text = profilestring.write("Bossing", data)
    assert.are.equal("RuneUI:2:", text:sub(1, 9))
    local name, read = profilestring.read("  " .. text .. "\n")
    assert.are.equal("Bossing", name)
    assert.are.same(data, read)
  end)

  it("packs a profile's repeated text into a string a fraction of its length", function()
    local anchors = {}
    for i = 1, 60 do
      anchors["custom" .. i] = { align = "center", gap = 6, offset = 0, side = "bottom", target = "custom" .. i - 1 }
    end
    local text = profilestring.write("P", { anchors = anchors })
    assert.is_true(#text < 1500, #text)
    assert.are.same(anchors, select(2, profilestring.read(text)).anchors)
  end)

  it("packs letters of several bytes whole, so the string stays text wherever it is sent", function()
    local data = { a = "Boss été", b = "Boss étè", c = "Boss ète", d = "Boss 時間", e = "Boss 晩間" }
    local text = profilestring.write("Été", data)
    assert.is_truthy(utf8.len(text))
    assert.is_truthy(text:find("~", 1, true))
    assert.are.same({ "Été", data }, { profilestring.read(text) })
  end)

  it("reads a string an earlier version wrote as plain text", function()
    local name, read = profilestring.read('RuneUI:1:{"data":{"layout":{"x":-4,"on":t}},"name":"Old"}')
    assert.are.equal("Old", name)
    assert.are.same({ layout = { x = -4, on = true } }, read)
  end)

  it("writes whole floats as integers", function()
    local _, read = profilestring.read(profilestring.write("P", { layout = { x = 34171.0 } }))
    assert.are.equal("integer", math.type(read.layout.x))
  end)

  it("rejects a wrong tag, a cut string, a newer format, deep nesting, huge numbers and an oversize string", function()
    local text = profilestring.write("P", { layout = { x = 1 } })
    assert.are.same({ nil, "unreadable" }, { profilestring.read("hello") })
    assert.are.same({ nil, "unreadable" }, { profilestring.read(text:sub(1, -3)) })
    assert.are.same({ nil, "newer" }, { profilestring.read("RuneUI:3:{}") })
    -- A repeat of text before the start, and one cut short.
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:2:{"name"~//A') })
    assert.are.same({ nil, "unreadable" }, { profilestring.read('RuneUI:2:{"name"~A') })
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
